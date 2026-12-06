import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/scene_plan.dart';
import '../models/video_format.dart';

/// Developer-managed stock resolver. Zero stock API keys are exposed to users.
/// Pexels and Pixabay are reached only via optional developer-operated free
/// proxy endpoints supplied at build time (`--dart-define`). Wikimedia Commons
/// and Internet Archive work directly with no user key.
class StockMediaService {
  StockMediaService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _pexelsProxy = String.fromEnvironment('INZAA_PEXELS_PROXY_URL');
  static const _pixabayProxy = String.fromEnvironment('INZAA_PIXABAY_PROXY_URL');
  static const _userAgent = 'INZAA-AI/1.0 (Android; zero-cost-media-client)';

  Future<StockMediaAsset> findBestAsset({
    required List<String> visualKeywords,
    required VideoFormat format,
    required Set<String> usedUrls,
  }) async {
    final orientation =
        format == VideoFormat.shortVertical ? 'portrait' : 'landscape';

    for (final keyword in visualKeywords) {
      final proxyVideo = await _searchDeveloperProxies(
        keyword: keyword,
        orientation: orientation,
        preferVideo: true,
        usedUrls: usedUrls,
      );
      if (proxyVideo != null) return proxyVideo;

      final iaVideo = await _searchInternetArchiveVideo(keyword, usedUrls);
      if (iaVideo != null) return iaVideo;

      final commonsVideo = await _searchWikimedia(
        keyword: keyword,
        preferVideo: true,
        usedUrls: usedUrls,
      );
      if (commonsVideo != null) return commonsVideo;
    }

    // Video exhausted: fall back to free licensed photographs.
    for (final keyword in visualKeywords) {
      final proxyPhoto = await _searchDeveloperProxies(
        keyword: keyword,
        orientation: orientation,
        preferVideo: false,
        usedUrls: usedUrls,
      );
      if (proxyPhoto != null) return proxyPhoto;

      final commonsPhoto = await _searchWikimedia(
        keyword: keyword,
        preferVideo: false,
        usedUrls: usedUrls,
      );
      if (commonsPhoto != null) return commonsPhoto;
    }

    throw StateError(
      'No free-tier stock media available right now for "${visualKeywords.first}". '
      'Generation paused without switching to paid services; resume when limits reset.',
    );
  }

  Future<StockMediaAsset> downloadAsset({
    required StockMediaAsset asset,
    required String targetDir,
    required int sceneIndex,
  }) async {
    final ext = asset.mediaType == StockMediaType.video ? '.mp4' : '.jpg';
    final localPath = p.join(targetDir, 'scene_${sceneIndex}_media$ext');
    final file = File(localPath);
    if (await file.exists() && await file.length() > 1024) {
      return asset.copyWith(localPath: localPath);
    }

    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final response = await _client
            .get(
              Uri.parse(asset.downloadUrl),
              headers: const {'User-Agent': _userAgent},
            )
            .timeout(const Duration(seconds: 40));

        if (response.statusCode == 200 && response.bodyBytes.length > 1024) {
          await file.writeAsBytes(response.bodyBytes, flush: true);
          return asset.copyWith(localPath: localPath);
        }
        if (response.statusCode == 429) {
          await Future<void>.delayed(Duration(seconds: 2 * (attempt + 1)));
          continue;
        }
      } catch (_) {
        await Future<void>.delayed(Duration(seconds: attempt + 1));
      }
    }

    throw StateError('Failed to download stock asset from ${asset.provider}.');
  }

  Future<StockMediaAsset?> _searchDeveloperProxies({
    required String keyword,
    required String orientation,
    required bool preferVideo,
    required Set<String> usedUrls,
  }) async {
    final endpoints = [
      if (_pexelsProxy.isNotEmpty) ('Pexels', _pexelsProxy),
      if (_pixabayProxy.isNotEmpty) ('Pixabay', _pixabayProxy),
    ];

    for (final (provider, baseUrl) in endpoints) {
      try {
        final uri = Uri.parse(baseUrl).replace(
          queryParameters: {
            'q': keyword,
            'type': preferVideo ? 'video' : 'image',
            'orientation': orientation,
          },
        );
        final res = await _client
            .get(uri, headers: const {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 12));
        if (res.statusCode != 200) continue;

        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final items = json['items'] as List? ?? const [];
        for (final raw in items) {
          final item = raw as Map<String, dynamic>;
          final url = item['url'] as String?;
          if (url == null || usedUrls.contains(url)) continue;
          return StockMediaAsset(
            provider: provider,
            mediaType:
                preferVideo ? StockMediaType.video : StockMediaType.image,
            downloadUrl: url,
            license: (item['license'] as String?) ?? '$provider Free License',
            attribution: (item['attribution'] as String?) ?? provider,
          );
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<StockMediaAsset?> _searchInternetArchiveVideo(
    String keyword,
    Set<String> usedUrls,
  ) async {
    try {
      final safeQuery = keyword.replaceAll('"', '');
      final uri = Uri.https('archive.org', '/advancedsearch.php', {
        'q': '($safeQuery) AND mediatype:movies AND '
            '(licenseurl:*publicdomain* OR licenseurl:*creativecommons*)',
        'fl[]': 'identifier,title,licenseurl',
        'rows': '5',
        'output': 'json',
      });
      final res = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final docs =
          ((decoded['response'] as Map<String, dynamic>?)?['docs'] as List?) ??
              const [];

      for (final raw in docs) {
        final doc = raw as Map<String, dynamic>;
        final id = doc['identifier'] as String?;
        if (id == null) continue;
        final metaRes = await _client
            .get(
              Uri.https('archive.org', '/metadata/$id/files'),
              headers: const {'User-Agent': _userAgent},
            )
            .timeout(const Duration(seconds: 12));
        if (metaRes.statusCode != 200) continue;

        final filesJson = jsonDecode(metaRes.body) as Map<String, dynamic>;
        final files = filesJson['result'] as List? ?? const [];
        for (final fRaw in files) {
          final f = fRaw as Map<String, dynamic>;
          final name = f['name'] as String? ?? '';
          final size = int.tryParse('${f['size'] ?? 0}') ?? 0;
          if (!name.toLowerCase().endsWith('.mp4') ||
              size == 0 ||
              size > 25 * 1024 * 1024) {
            continue;
          }
          final url = 'https://archive.org/download/$id/${Uri.encodeComponent(name)}';
          if (usedUrls.contains(url)) continue;
          return StockMediaAsset(
            provider: 'Internet Archive',
            mediaType: StockMediaType.video,
            downloadUrl: url,
            license: '${doc['licenseurl'] ?? 'Public Domain / CC'}',
            attribution: '${doc['title'] ?? id} (Internet Archive)',
          );
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<StockMediaAsset?> _searchWikimedia({
    required String keyword,
    required bool preferVideo,
    required Set<String> usedUrls,
  }) async {
    try {
      final filetype = preferVideo ? 'filetype:video' : 'filetype:bitmap';
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrlimit': '6',
        'gsrsearch': '$keyword $filetype',
        'prop': 'imageinfo',
        'iiprop': 'url|mime|size|extmetadata',
      });

      final res = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages =
          (decoded['query'] as Map<String, dynamic>?)?['pages']
              as Map<String, dynamic>?;
      if (pages == null) return null;

      for (final page in pages.values) {
        final pageMap = page as Map<String, dynamic>;
        final infoList = pageMap['imageinfo'] as List?;
        if (infoList == null || infoList.isEmpty) continue;
        final info = infoList.first as Map<String, dynamic>;
        final url = info['url'] as String?;
        final mime = (info['mime'] as String? ?? '').toLowerCase();
        final size = (info['size'] as int?) ?? 0;

        if (url == null || usedUrls.contains(url) || size > 25 * 1024 * 1024) {
          continue;
        }
        if (preferVideo && !mime.contains('mp4')) continue;
        if (!preferVideo && !(mime.contains('jpeg') || mime.contains('png'))) {
          continue;
        }

        final meta = info['extmetadata'] as Map<String, dynamic>?;
        final license =
            ((meta?['LicenseShortName'] as Map<String, dynamic>?)?['value']
                    as String?) ??
                'Wikimedia Commons License';

        return StockMediaAsset(
          provider: 'Wikimedia Commons',
          mediaType: preferVideo ? StockMediaType.video : StockMediaType.image,
          downloadUrl: url,
          license: license,
          attribution: '${pageMap['title'] ?? 'Media'} (Wikimedia Commons)',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
