import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/scene_plan.dart';

/// Fetches copyright-safe CC0 / public-domain music and SFX on demand so no
/// bulky media bloats the APK.
class AudioLibraryService {
  AudioLibraryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _userAgent = 'INZAA-AI/1.0 (Android; cc0-audio-client)';

  Future<String?> fetchBackgroundMusic({
    required SceneEmotion emotion,
    required String cacheDir,
  }) async {
    final query = switch (emotion) {
      SceneEmotion.inspiring => 'ambient uplifting instrumental',
      SceneEmotion.tense => 'dark suspense drone',
      SceneEmotion.sad => 'soft piano melancholy',
      SceneEmotion.joyful => 'acoustic happy instrumental',
      SceneEmotion.urgent => 'electronic pulse minimal',
      SceneEmotion.historical => 'orchestral strings ambient',
      SceneEmotion.calm => 'calm ambient acoustic',
    };

    return _fetchWikimediaAudio(
      query: query,
      outPath: p.join(cacheDir, 'bgm_${emotion.name}.ogg'),
    );
  }

  Future<String?> fetchSfx({
    required String sfxCue,
    required String cacheDir,
  }) async {
    return _fetchWikimediaAudio(
      query: '$sfxCue sound effect',
      outPath: p.join(cacheDir, 'sfx_$sfxCue.ogg'),
    );
  }

  Future<String?> _fetchWikimediaAudio({
    required String query,
    required String outPath,
  }) async {
    final cached = File(outPath);
    if (await cached.exists() && await cached.length() > 1024) {
      return outPath;
    }

    try {
      final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'format': 'json',
        'generator': 'search',
        'gsrnamespace': '6',
        'gsrlimit': '5',
        'gsrsearch': '$query filetype:audio',
        'prop': 'imageinfo',
        'iiprop': 'url|mime|size',
      });

      final res = await _client
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final pages =
          (decoded['query'] as Map<String, dynamic>?)?['pages']
              as Map<String, dynamic>?;
      if (pages == null) return null;

      for (final page in pages.values) {
        final infoList = (page as Map<String, dynamic>)['imageinfo'] as List?;
        if (infoList == null || infoList.isEmpty) continue;
        final info = infoList.first as Map<String, dynamic>;
        final url = info['url'] as String?;
        final size = (info['size'] as int?) ?? 0;
        if (url == null || size == 0 || size > 12 * 1024 * 1024) continue;

        final dl = await _client
            .get(Uri.parse(url), headers: const {'User-Agent': _userAgent})
            .timeout(const Duration(seconds: 25));
        if (dl.statusCode == 200 && dl.bodyBytes.length > 1024) {
          await cached.writeAsBytes(dl.bodyBytes, flush: true);
          return outPath;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}
