import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;

import '../engine/word_aligner.dart';
import '../models/scene_plan.dart';
import 'voice_settings_store.dart';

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
    FlutterTts? localTts,
    WavEnergyWordAligner? aligner,
  })  : _client = client ?? http.Client(),
        _localTts = localTts ?? FlutterTts(),
        _aligner = aligner ?? WavEnergyWordAligner();

  final http.Client _client;
  final FlutterTts _localTts;
  final WavEnergyWordAligner _aligner;

  static const _defaultElevenLabsVoiceId = 'EXAVITQu4vr4xnSDxMaL';
  static const _defaultCartesiaVoiceId = '694f9389-aac1-45b6-b726-9d9369183238';

  Future<SynthesizedSpeech> synthesizeScene({
    required String text,
    required String languageCode,
    required VoiceSettings settings,
    required String outputWavPath,
  }) async {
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
          outputWavPath: outputWavPath,
        );
        if (result != null) return result;
      }

      if (provider == VoiceProvider.elevenLabs &&
          settings.elevenLabsApiKey.isNotEmpty) {
        final result = await _tryElevenLabs(
          text: text,
          apiKey: settings.elevenLabsApiKey,
          outputWavPath: outputWavPath,
        );
        if (result != null) return result;
      }
    }

    return _synthesizeLocalTts(
      text: text,
      languageCode: languageCode,
      outputWavPath: outputWavPath,
    );
  }

  Future<SynthesizedSpeech?> _tryCartesia({
    required String text,
    required String languageCode,
    required String apiKey,
    required String outputWavPath,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('https://api.cartesia.ai/tts/bytes'),
            headers: {
              'X-API-Key': apiKey,
              'Cartesia-Version': '2024-06-10',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model_id': 'sonic-multilingual',
              'transcript': text,
              'voice': {'mode': 'id', 'id': _defaultCartesiaVoiceId},
              'language': languageCode == 'hi' ? 'hi' : 'en',
              'output_format': {
                'container': 'wav',
                'encoding': 'pcm_s16le',
                'sample_rate': 24000,
              },
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (response.statusCode == 401 ||
          response.statusCode == 402 ||
          response.statusCode == 429 ||
          response.statusCode >= 500) {
        return null;
      }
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
    required String outputWavPath,
  }) async {
    try {
      final uri = Uri.parse(
        'https://api.elevenlabs.io/v1/text-to-speech/$_defaultElevenLabsVoiceId/with-timestamps'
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

      if (response.statusCode == 401 ||
          response.statusCode == 402 ||
          response.statusCode == 429 ||
          response.statusCode >= 500) {
        return null;
      }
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
    required String outputWavPath,
  }) async {
    await _localTts.awaitSpeakCompletion(true);
    await _localTts.awaitSynthCompletion(true);
    await _localTts.setLanguage(languageCode == 'hi' ? 'hi-IN' : 'en-IN');
    await _localTts.setSpeechRate(0.48);
    await _localTts.setPitch(1.0);

    final synthResult = await _localTts.synthesizeToFile(text, outputWavPath);
    final outFile = File(outputWavPath);
    if (synthResult != 1 || !await outFile.exists()) {
      throw StateError(
        'Free local TTS could not synthesize audio. Install Hindi/English '
        'voice data in Android Text-to-Speech settings and resume.',
      );
    }

    final aligned = await _aligner.alignWav(wavPath: outputWavPath, text: text);
    return SynthesizedSpeech(
      audioPath: outputWavPath,
      durationMs: aligned.durationMs,
      wordTimestamps: aligned.timestamps,
      providerUsed: 'Local Android TTS',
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
