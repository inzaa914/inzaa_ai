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
  static const _pixabayKey = String.fromEnvironment('INZAA_PIXABAY_KEY');
  static const _ua = 'INZAA-AI/1.0 (Android)';
  static const _coverrKey = String.fromEnvironment('INZAA_COVERR_KEY');
  Future<List<StockMediaAsset>> _coverr(String q, String orient, Set<String> used) async {
    final out = <StockMediaAsset>[];
    if (_coverrKey.isEmpty) return out;
    try {
      final qp = {'query': q, 'page_size': '8', 'urls': 'true', 'api_key': _coverrKey};
          if (orient == 'portrait') { if (isVert) { out.insert(0, item); } else { out.add(item); } } else { if (((v?['width'] as num?) ?? 0) > ((v?['height'] as num?) ?? 0)) { out.insert(0, item); } else { out.add(item); } }
      final r = await _client.get(Uri.https('api.coverr.co', '/videos', qp)).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return out;
      for (final raw in ((jsonDecode(r.body) as Map)['videos'] as List? ?? const [])) {
        final h = raw as Map; final urls = h['urls'] as Map?;
        final u = (urls?['mp4_preview'] as String?) ?? (urls?['mp4'] as String?);
        if (u != null && !used.contains(u)) out.add(StockMediaAsset(provider: 'Coverr', mediaType: StockMediaType.video, downloadUrl: u, license: 'Coverr Free', attribution: '${h['title'] ?? 'Coverr'} (Coverr)'));
      }
    } catch (_) {}
    return out;
  }

  Future<StockMediaAsset> resolveAndDownload({
    required List<String> visualKeywords,
    required VideoFormat format,
    required Set<String> usedUrls,
    required String targetDir,
    required int sceneIndex,
  }) async {
    final orient = format == VideoFormat.shortVertical ? 'portrait' : 'landscape';
    final candidates = <StockMediaAsset>[];
    for (final q in [...visualKeywords, 'space galaxy', 'night sky', 'nature', 'earth', 'ocean'].take(6)) {
      candidates.addAll(await _pexels(q, orient, usedUrls));
      candidates.addAll(await _pixabay(q, orient, usedUrls)); if (candidates.isNotEmpty) break; candidates.addAll(await _coverr(q, orient, usedUrls)); if (candidates.isNotEmpty) break;
      candidates.addAll(await _nasa(q, usedUrls));
      candidates.addAll(await _openverse(q, usedUrls));
      candidates.addAll(await _wikimedia(q, usedUrls));
      if (candidates.length >= 6) break;
    }
    for (final c in candidates) {
      if (usedUrls.contains(c.downloadUrl)) continue;
      final ext = c.mediaType == StockMediaType.video ? '.mp4' : '.jpg';
      final file = File(p.join(targetDir, 'scene_${sceneIndex}_media$ext'));
      try {
        final r = await _client.get(Uri.parse(c.downloadUrl), headers: const {'User-Agent': _ua}).timeout(const Duration(seconds: 25));
        if (r.statusCode == 200 && r.bodyBytes.length > 4096) {
          await file.writeAsBytes(r.bodyBytes, flush: true);
          usedUrls.add(c.downloadUrl);
          return c.copyWith(localPath: file.path);
        }
      } catch (_) {}
    }
    throw StateError('No free media downloaded for scene ${sceneIndex + 1}.');
  }

  Future<List<StockMediaAsset>> _pexels(String q, String orient, Set<String> used) async {
    final out = <StockMediaAsset>[];
    if (_pexelsProxy.isEmpty) return out;
    try {
      final uri = Uri.parse(_pexelsProxy).replace(queryParameters: {'q': q, 'type': 'video', 'orientation': orient});
      final r = await _client.get(uri, headers: const {'User-Agent': _ua}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return out;
      for (final raw in ((jsonDecode(r.body) as Map)['items'] as List? ?? const [])) {
        final u = (raw as Map)['url'] as String?;
        if (u != null && !used.contains(u)) {
          out.add(StockMediaAsset(provider: 'Pexels', mediaType: StockMediaType.video, downloadUrl: u, license: 'Pexels Free', attribution: '${raw['attribution'] ?? 'Pexels'}'));
        }
      }
    } catch (_) {}
    return out;
  }

  Future<List<StockMediaAsset>> _pixabay(String q, String orient, Set<String> used) async {
    final out = <StockMediaAsset>[];
    if (_pixabayKey.isEmpty) return out;
    try {
      final uri = Uri.https('pixabay.com', '/api/videos/', {'key': _pixabayKey, 'q': q, 'per_page': '20'});
      final r = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return out;
      for (final raw in ((jsonDecode(r.body) as Map)['hits'] as List? ?? const [])) {
        final h = raw as Map;
        final vids = h['videos'] as Map?;
        final v = (vids?['medium'] as Map?) ?? (vids?['small'] as Map?);
        final u = v?['url'] as String?;
        if (u != null && !used.contains(u)) {
          final item = StockMediaAsset(provider: 'Pixabay', mediaType: StockMediaType.video, downloadUrl: u, license: 'Pixabay Free', attribution: '${h['user'] ?? 'Pixabay'} (Pixabay)');
          final isVert = ((v?['height'] as num?) ?? 0) > ((v?['width'] as num?) ?? 0);
          if (orient == 'portrait') { if (isVert) { out.insert(0, item); } else { out.add(item); } } else { if (((v?['width'] as num?) ?? 0) > ((v?['height'] as num?) ?? 0)) { out.insert(0, item); } else { out.add(item); } }
        }
      }
    } catch (_) {}
    return out;
  }

  Future<List<StockMediaAsset>> _nasa(String q, Set<String> used) async {
    final out = <StockMediaAsset>[];
    try {
      final r = await _client.get(Uri.https('images-api.nasa.gov', '/search', {'q': q, 'media_type': 'video', 'page_size': '3'}), headers: const {'User-Agent': _ua}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return out;
      final items = (((jsonDecode(r.body) as Map)['collection'] as Map?)?['items'] as List?) ?? const [];
      for (final raw in items.take(2)) {
        final href = (raw as Map)['href'] as String?;
        if (href == null) continue;
        final m = await _client.get(Uri.parse(href), headers: const {'User-Agent': _ua}).timeout(const Duration(seconds: 8));
        if (m.statusCode != 200) continue;
        final mp4 = List<String>.from(jsonDecode(m.body) as List).firstWhere((u) => u.endsWith('~medium.mp4') || u.endsWith('~mobile.mp4'), orElse: () => '');
        if (mp4.isNotEmpty && !used.contains(mp4)) {
          out.add(StockMediaAsset(provider: 'NASA', mediaType: StockMediaType.video, downloadUrl: mp4, license: 'Public Domain', attribution: 'NASA'));
        }
      }
    } catch (_) {}
    return out;
  }

  Future<List<StockMediaAsset>> _openverse(String q, Set<String> used) async {
    final out = <StockMediaAsset>[];
    try {
      final r = await _client.get(Uri.https('api.openverse.org', '/v1/images/', {'q': q, 'license_type': 'commercial', 'size': 'large', 'page_size': '6'}), headers: const {'User-Agent': _ua}).timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return out;
      for (final raw in ((jsonDecode(r.body) as Map)['results'] as List? ?? const [])) {
        final m = raw as Map;
        final u = m['url'] as String?;
        if (u != null && !used.contains(u) && ((m['width'] as int?) ?? 0) >= 1000) {
          out.add(StockMediaAsset(provider: 'Openverse', mediaType: StockMediaType.image, downloadUrl: u, license: '${m['license'] ?? 'CC'}', attribution: '${m['title'] ?? 'Openverse'}'));
        }
      }
    } catch (_) {}
    return out;
  }

  Future<List<StockMediaAsset>> _wikimedia(String q, Set<String> used) async {
    final out = <StockMediaAsset>[];
    try {
      final r = await _client.get(Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query', 'format': 'json', 'generator': 'search', 'gsrnamespace': '6',
        'gsrlimit': '8', 'gsrsearch': '$q filetype:bitmap', 'prop': 'imageinfo',
        'iiprop': 'url|mime|dimensions', 'iiurlwidth': '1600',
      }), headers: const {'User-Agent': _ua}).timeout(const Duration(seconds: 9));
      if (r.statusCode != 200) return out;
      final pages = (((jsonDecode(r.body) as Map)['query'] as Map?)?['pages'] as Map?) ?? const {};
      const bad = ['map', 'chart', 'diagram', 'logo', 'flag', 'book', 'poster', 'night', 'dark', 'black', 'eclipse'];
      for (final pRaw in pages.values) {
        final pm = pRaw as Map;
        final title = '${pm['title'] ?? ''}';
        if (bad.any(title.toLowerCase().contains)) continue;
        final info = ((pm['imageinfo'] as List?) ?? const []).cast().firstOrNull;
        if (info == null) continue;
        final u = (info['thumburl'] as String?) ?? (info['url'] as String?);
        final mime = '${info['mime'] ?? ''}'.toLowerCase();
        if (u != null && !used.contains(u) && mime.contains('jpeg') && ((info['width'] as int?) ?? 0) >= 1200) {
          out.add(StockMediaAsset(provider: 'Wikimedia', mediaType: StockMediaType.image, downloadUrl: u, license: 'CC / PD', attribution: title));
        }
      }
    } catch (_) {}
    return out;
  }
}
