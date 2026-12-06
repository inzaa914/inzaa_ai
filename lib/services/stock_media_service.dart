import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/scene_plan.dart';
import '../models/video_format.dart';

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

      final nasaVideo = await _searchNasaVideo(keyword, usedUrls);
      if (nasaVideo != null) return nasaVideo;

      final commonsVideo = await _searchWikimediaHdVideo(keyword, usedUrls);
      if (commonsVideo != null) return commonsVideo;
    }

    for (final keyword in visualKeywords) {
      final proxyPhoto = await _searchDeveloperProxies(
        keyword: keyword,
        orientation: orientation,
        preferVideo: false,
        usedUrls: usedUrls,
      );
      if (proxyPhoto != null) return proxyPhoto;

      final hdPhoto = await _searchWikimediaHdPhoto(keyword, usedUrls);
      if (hdPhoto != null) return hdPhoto;
    }

    throw StateError(
      'No free-tier HD media found for "${visualKeywords.first}". '
      'Paused without switching to paid services.',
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

  Future<StockMediaAsset?> _searchNasaVideo(
    String keyword,
    Set<String> usedUrls,
  ) async {
    try {
      final uri = Uri.https('images-api.nasa.gov', '/search', {
        'q': keyword,
        'media_type': 'video',
        'page_size': '6',
      });
      final res = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final items =
          ((decoded['collection'] as Map<String, dynamic>?)?['items']
                  as List?) ??
              const [];

      for (final raw in items) {
        final item = raw as Map<String, dynamic>;
        final href = item['href'] as String?;
        final dataList = item['data'] as List?;
        final title = dataList != null && dataList.isNotEmpty
            ? '${(dataList.first as Map)['title'] ?? 'NASA Video'}'
            : 'NASA Video';
        if (href == null) continue;

        final manifestRes = await _client
            .get(Uri.parse(href), headers: const {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 10));
        if (manifestRes.statusCode != 200) continue;

        final assets = List<String>.from(jsonDecode(manifestRes.body) as List);
        final mp4 = assets.firstWhere(
          (u) =>
              u.toLowerCase().endsWith('~medium.mp4') ||
              u.toLowerCase().endsWith('~mobile.mp4'),
          orElse: () => '',
        );
        if (mp4.isEmpty || usedUrls.contains(mp4)) continue;

        return StockMediaAsset(
          provider: 'NASA Media Library',
          mediaType: StockMediaType.video,
          downloadUrl: mp4,
          license: 'Public Domain (NASA)',
          attribution: '$title (NASA)',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<StockMediaAsset?> _searchWikimediaHdVideo(
    String keyword,
    Set<String> usedUrls,
  ) async {
    try {
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrlimit': '10',
        'gsrsearch': '$keyword filetype:video',
        'prop': 'imageinfo',
        'iiprop': 'url|mime|size|dimensions|extmetadata',
      });

      final res = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 14));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages =
          (decoded['query'] as Map<String, dynamic>?)?['pages']
              as Map<String, dynamic>?;
      if (pages == null) return null;

      const blocked = [
        'spectrogram',
        'arrangement',
        'newsreel',
        'archive',
        'interview',
        'lecture',
        'pronunciation',
      ];

      for (final page in pages.values) {
        final pageMap = page as Map<String, dynamic>;
        final title = '${pageMap['title'] ?? ''}';
        if (blocked.any(title.toLowerCase().contains)) continue;

        final infoList = pageMap['imageinfo'] as List?;
        if (infoList == null || infoList.isEmpty) continue;
        final info = infoList.first as Map<String, dynamic>;
        final url = info['url'] as String?;
        final mime = (info['mime'] as String? ?? '').toLowerCase();
        final width = (info['width'] as int?) ?? 0;
        final size = (info['size'] as int?) ?? 0;

        if (url == null ||
            usedUrls.contains(url) ||
            !mime.contains('mp4') ||
            width < 720 ||
            size == 0 ||
            size > 22 * 1024 * 1024) {
          continue;
        }

        final meta = info['extmetadata'] as Map<String, dynamic>?;
        final license =
            ((meta?['LicenseShortName'] as Map<String, dynamic>?)?['value']
                    as String?) ??
                'Wikimedia Commons License';

        return StockMediaAsset(
          provider: 'Wikimedia Commons',
          mediaType: StockMediaType.video,
          downloadUrl: url,
          license: license,
          attribution: '$title (Wikimedia Commons)',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<StockMediaAsset?> _searchWikimediaHdPhoto(
    String keyword,
    Set<String> usedUrls,
  ) async {
    try {
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrlimit': '12',
        'gsrsearch': '$keyword filetype:bitmap',
        'prop': 'imageinfo',
        'iiprop': 'url|mime|size|dimensions|extmetadata',
        'iiurlwidth': '1600',
      });

      final res = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 14));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages =
          (decoded['query'] as Map<String, dynamic>?)?['pages']
              as Map<String, dynamic>?;
      if (pages == null) return null;

      const blocked = [
        'map',
        'chart',
        'diagram',
        'logo',
        'flag',
        'coat of arms',
        'stamp',
        'book',
        'page',
        'poster',
        'newspaper',
        'painting',
      ];

      for (final page in pages.values) {
        final pageMap = page as Map<String, dynamic>;
        final title = '${pageMap['title'] ?? ''}';
        if (blocked.any(title.toLowerCase().contains)) continue;

        final infoList = pageMap['imageinfo'] as List?;
        if (infoList == null || infoList.isEmpty) continue;
        final info = infoList.first as Map<String, dynamic>;
        final mime = (info['mime'] as String? ?? '').toLowerCase();
        final width = (info['width'] as int?) ?? 0;
        final height = (info['height'] as int?) ?? 0;
        final url = (info['thumburl'] as String?) ?? (info['url'] as String?);

        if (url == null ||
            usedUrls.contains(url) ||
            !mime.contains('jpeg') ||
            width < 1200 ||
            height < 700) {
          continue;
        }

        final meta = info['extmetadata'] as Map<String, dynamic>?;
        final license =
            ((meta?['LicenseShortName'] as Map<String, dynamic>?)?['value']
                    as String?) ??
                'Wikimedia Commons License';

        return StockMediaAsset(
          provider: 'Wikimedia Commons',
          mediaType: StockMediaType.image,
          downloadUrl: url,
          license: license,
          attribution: '$title (Wikimedia Commons)',
        );
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
