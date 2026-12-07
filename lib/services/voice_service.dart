import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../engine/word_aligner.dart';
import '../models/scene_plan.dart';
import 'voice_settings_store.dart';

class VoiceOption {
  const VoiceOption({
    required this.provider,
    required this.providerLabel,
    required this.voiceId,
    required this.name,
  });

  /// 'cartesia', 'elevenlabs', or 'default'
  final String provider;
  final String providerLabel;
  final String voiceId;
  final String name;
}

class SynthesizedSpeech {
  const SynthesizedSpeech({
    required this.audioPath,
    required this.durationMs,
    required this.wordTimestamps,
    required this.providerUsed,
  });

  final String audioPath;
  final int durationMs;
  final List<WordTimestamp> wordTimestamps;
  final String providerUsed;
}

class VoiceService {
  VoiceService({
    http.Client? client,
    WavEnergyWordAligner? aligner,
  })  : _client = client ?? http.Client(),
        _aligner = aligner ?? WavEnergyWordAligner();

  final http.Client _client;
  final WavEnergyWordAligner _aligner;

  static const _platform = MethodChannel('com.inzaa.ai/platform');
  static bool _isHiEn(dynamic raw) {
    if (raw is! Map) return true;
    final s = '${raw['language'] ?? (raw['labels'] is Map ? raw['labels']['language'] : null) ?? ''}'.toLowerCase().trim();
    return s.isEmpty || s.startsWith('hi') || s.startsWith('en') || s.contains('hindi') || s.contains('english');
  }
  static double _defaultPitch(String id) => switch (id) {
    'hi:f1' => 1.04, 'hi:f2' => 0.98, 'hi:f3' => 1.10,
    'hi:m1' => 0.84, 'hi:m2' => 0.90, 'hi:m3' => 0.95,
    _ => id.endsWith(':male') ? 0.86 : 1.04,
  };
  static const List<VoiceOption> fallbackDefaults = [
    VoiceOption(provider: 'default', providerLabel: 'Default (Free Local)', voiceId: 'hi:f1', name: 'Ananya (Warm)'),
    VoiceOption(provider: 'default', providerLabel: 'Default (Free Local)', voiceId: 'hi:f2', name: 'Meera (Calm)'),
    VoiceOption(provider: 'default', providerLabel: 'Default (Free Local)', voiceId: 'hi:f3', name: 'Kavya (Bright)'),
    VoiceOption(provider: 'default', providerLabel: 'Default (Free Local)', voiceId: 'hi:m1', name: 'Aarav (Deep)'),
    VoiceOption(provider: 'default', providerLabel: 'Default (Free Local)', voiceId: 'hi:m2', name: 'Kabir (Story)'),
    VoiceOption(provider: 'default', providerLabel: 'Default (Free Local)', voiceId: 'hi:m3', name: 'Rohan (Clear)'),
  ];
  static const _defaultElevenLabsVoiceId = 'EXAVITQu4vr4xnSDxMaL';
  static const _defaultCartesiaVoiceId = '694f9389-aac1-45b6-b726-9d9369183238';


  Future<List<VoiceOption>> fetchAvailableVoices(VoiceSettings settings) async {
    final futures = <Future<List<VoiceOption>>>[
      if (settings.cartesiaApiKey.isNotEmpty)
        _fetchCartesiaVoices(settings.cartesiaApiKey),
      if (settings.elevenLabsApiKey.isNotEmpty)
        _fetchElevenLabsVoices(settings.elevenLabsApiKey),
    ];

    final fetched = futures.isEmpty
        ? const <List<VoiceOption>>[]
        : await Future.wait(futures);

    return [
      for (final group in fetched) ...group,
      ...fallbackDefaults,
    ];
  }

  Future<List<VoiceOption>> _fetchCartesiaVoices(String apiKey) async {
    try {
      final res = await _client
          .get(
            Uri.https('api.cartesia.ai', '/voices', {'language': 'hi', 'limit': '20'}),
            headers: {
              'X-API-Key': apiKey,
              'Cartesia-Version': '2026-08-14',
            },
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return const [];

      final decoded = jsonDecode(res.body);
      final list = decoded is List
          ? decoded
          : (decoded is Map<String, dynamic>
              ? (decoded['data'] as List? ?? const [])
              : const []);

      return list
          .whereType().where(_isHiEn)
          .map((raw) {
            final id = '${raw['id'] ?? ''}';
            final name = '${raw['name'] ?? id}';
            return VoiceOption(
              provider: 'cartesia',
              providerLabel: 'Cartesia',
              voiceId: id,
              name: name,
            );
          })
          .where((v) => v.voiceId.isNotEmpty)
          .take(12)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<VoiceOption>> _fetchElevenLabsVoices(String apiKey) async {
    try {
      final res = await _client
          .get(
            Uri.parse('https://api.elevenlabs.io/v1/voices'),
            headers: {'xi-api-key': apiKey},
          )
          .timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return const [];

      final decoded = jsonDecode(res.body) as Map<String, dynamic>;
      final list = decoded['voices'] as List? ?? const [];

      return list
          .whereType().where(_isHiEn)
          .map((raw) {
            final id = '${raw['voice_id'] ?? ''}';
            final name = '${raw['name'] ?? id}';
            return VoiceOption(
              provider: 'elevenlabs',
              providerLabel: 'ElevenLabs',
              voiceId: id,
              name: name,
            );
          })
          .where((v) => v.voiceId.isNotEmpty)
          .take(30)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<SynthesizedSpeech> synthesizeScene({
    required String text,
    required String languageCode,
    required VoiceSettings settings,
    required String outputWavPath,
    VoiceOption? selectedVoice,
  }) async {
    if (selectedVoice != null) {
      if (selectedVoice.provider == 'cartesia' &&
          settings.cartesiaApiKey.isNotEmpty) {
        final hit = await _tryCartesia(
          text: text,
          languageCode: languageCode,
          apiKey: settings.cartesiaApiKey,
          voiceId: selectedVoice.voiceId,
          outputWavPath: outputWavPath,
        );
        return hit ?? (throw StateError('Selected voice API failed. Check key or quota.'));
      } else if (selectedVoice.provider == 'elevenlabs' &&
          settings.elevenLabsApiKey.isNotEmpty) {
        final hit = await _tryElevenLabs(
          text: text,
          apiKey: settings.elevenLabsApiKey,
          voiceId: selectedVoice.voiceId,
          outputWavPath: outputWavPath,
        );
        return hit ?? (throw StateError('Selected voice API failed. Check key or quota.'));
      } else if (selectedVoice.provider == 'default') {
        final isMale = selectedVoice.voiceId.endsWith(':male');
        return _synthesizeLocalTts(
          text: text,
          languageCode: languageCode,
          pitch: _defaultPitch(selectedVoice.voiceId),
          outputWavPath: outputWavPath,
        );
      }
    }

    final ordered = settings.preferredProvider == VoiceProvider.cartesia
        ? [VoiceProvider.cartesia, VoiceProvider.elevenLabs]
        : [VoiceProvider.elevenLabs, VoiceProvider.cartesia];

    for (final provider in ordered) {
      if (provider == VoiceProvider.cartesia &&
          settings.cartesiaApiKey.isNotEmpty) {
        final result = await _tryCartesia(
          text: text,
          languageCode: languageCode,
          apiKey: settings.cartesiaApiKey,
          voiceId: _defaultCartesiaVoiceId,
          outputWavPath: outputWavPath,
        );
        if (result != null) return result;
      }

      if (provider == VoiceProvider.elevenLabs &&
          settings.elevenLabsApiKey.isNotEmpty) {
        final result = await _tryElevenLabs(
          text: text,
          apiKey: settings.elevenLabsApiKey,
          voiceId: _defaultElevenLabsVoiceId,
          outputWavPath: outputWavPath,
        );
        if (result != null) return result;
      }
    }

    return _synthesizeLocalTts(
      text: text,
      languageCode: languageCode,
      pitch: 1.0,
      outputWavPath: outputWavPath,
    );
  }

  Future<SynthesizedSpeech?> _tryCartesia({
    required String text,
    required String languageCode,
    required String apiKey,
    required String voiceId,
    required String outputWavPath,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('https://api.cartesia.ai/tts/bytes'),
            headers: {
              'X-API-Key': apiKey,
              'Cartesia-Version': '2026-08-14',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model_id': 'sonic-3.6',
              'transcript': text,
              'voice': {'mode': 'id', 'id': voiceId},
              'language': languageCode == 'hi' ? 'hi' : 'en',
              'output_format': {
                'container': 'wav',
                'encoding': 'pcm_s16le',
                'sample_rate': 24000,
              },
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode != 200 || response.bodyBytes.length < 44) {
        return null;
      }

      await File(outputWavPath).writeAsBytes(response.bodyBytes, flush: true);
      final aligned = _aligner.alignPcmWavBytes(
        wavBytes: response.bodyBytes,
        text: text,
      );
      return SynthesizedSpeech(
        audioPath: outputWavPath,
        durationMs: aligned.durationMs,
        wordTimestamps: aligned.timestamps,
        providerUsed: 'Cartesia',
      );
    } catch (_) {
      return null;
    }
  }

  Future<SynthesizedSpeech?> _tryElevenLabs({
    required String text,
    required String apiKey,
    required String voiceId,
    required String outputWavPath,
  }) async {
    try {
      final uri = Uri.parse(
        'https://api.elevenlabs.io/v1/text-to-speech/$voiceId/with-timestamps'
        '?output_format=pcm_24000',
      );
      final response = await _client
          .post(
            uri,
            headers: {
              'xi-api-key': apiKey,
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'text': text,
              'model_id': 'eleven_multilingual_v2',
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) return null;

      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final pcmBytes = base64Decode(payload['audio_base64'] as String);
      final wavBytes = _wrapPcm16AsWav(pcmBytes, sampleRate: 24000, channels: 1);
      await File(outputWavPath).writeAsBytes(wavBytes, flush: true);

      final alignment = payload['alignment'] as Map<String, dynamic>?;
      final nativeWords = alignment == null
          ? const <WordTimestamp>[]
          : _foldCharactersToWords(alignment);

      final fallback = _aligner.alignPcmWavBytes(wavBytes: wavBytes, text: text);
      return SynthesizedSpeech(
        audioPath: outputWavPath,
        durationMs: fallback.durationMs,
        wordTimestamps:
            nativeWords.isNotEmpty ? nativeWords : fallback.timestamps,
        providerUsed: 'ElevenLabs',
      );
    } catch (_) {
      return null;
    }
  }

  Future<SynthesizedSpeech> _synthesizeLocalTts({
    required String text,
    required String languageCode,
    required double pitch,
    required String outputWavPath,
  }) async {
    await _platform.invokeMethod<bool>('synthesizeLocalTts', {
      'text': text,
      'languageCode': languageCode,
      'pitch': pitch,
      'outputPath': outputWavPath,
    });
    final outFile = File(outputWavPath);
    if (!await outFile.exists()) {
      throw StateError('Free local TTS fallback did not write audio.');
    }
    final aligned = await _aligner.alignWav(wavPath: outputWavPath, text: text);
    return SynthesizedSpeech(
      audioPath: outputWavPath,
      durationMs: aligned.durationMs,
      wordTimestamps: aligned.timestamps,
      providerUsed: 'Default (Free Local)',
    );
  }

  List<WordTimestamp> _foldCharactersToWords(Map<String, dynamic> alignment) {
    final chars = List<String>.from(alignment['characters'] as List? ?? const []);
    final starts = List<num>.from(
      alignment['character_start_times_seconds'] as List? ?? const [],
    );
    final ends = List<num>.from(
      alignment['character_end_times_seconds'] as List? ?? const [],
    );
    if (chars.isEmpty || chars.length != starts.length || chars.length != ends.length) {
      return const [];
    }

    final words = <WordTimestamp>[];
    final buf = StringBuffer();
    int? wordStartMs;
    int wordEndMs = 0;

    for (var i = 0; i < chars.length; i++) {
      final ch = chars[i];
      if (ch.trim().isEmpty) {
        if (buf.isNotEmpty && wordStartMs != null) {
          words.add(
            WordTimestamp(
              word: buf.toString(),
              startMs: wordStartMs,
              endMs: wordEndMs < wordStartMs + 40 ? wordStartMs + 40 : wordEndMs,
            ),
          );
          buf.clear();
          wordStartMs = null;
        }
        continue;
      }
      wordStartMs ??= (starts[i] * 1000).round();
      wordEndMs = (ends[i] * 1000).round();
      buf.write(ch);
    }

    if (buf.isNotEmpty && wordStartMs != null) {
      words.add(
        WordTimestamp(
          word: buf.toString(),
          startMs: wordStartMs,
          endMs: wordEndMs < wordStartMs + 40 ? wordStartMs + 40 : wordEndMs,
        ),
      );
    }
    return words;
  }

  Uint8List _wrapPcm16AsWav(
    List<int> pcmBytes, {
    required int sampleRate,
    required int channels,
  }) {
    final byteRate = sampleRate * channels * 2;
    final totalSize = 36 + pcmBytes.length;
    final header = <int>[
      ...ascii.encode('RIFF'),
      ..._u32le(totalSize),
      ...ascii.encode('WAVE'),
      ...ascii.encode('fmt '),
      ..._u32le(16),
      ..._u16le(1),
      ..._u16le(channels),
      ..._u32le(sampleRate),
      ..._u32le(byteRate),
      ..._u16le(channels * 2),
      ..._u16le(16),
      ...ascii.encode('data'),
      ..._u32le(pcmBytes.length),
    ];
    return Uint8List.fromList([...header, ...pcmBytes]);
  }

  List<int> _u16le(int v) => [v & 0xFF, (v >> 8) & 0xFF];
  List<int> _u32le(int v) => [
        v & 0xFF,
        (v >> 8) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 24) & 0xFF,
      ];
}
