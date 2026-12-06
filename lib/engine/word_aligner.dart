import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../models/scene_plan.dart';

/// Aligns spoken words against actual 16-bit PCM WAV speech energy windows.
/// Used whenever a voice provider does not return native timestamps.
class WavEnergyWordAligner {
  Future<({int durationMs, List<WordTimestamp> timestamps})> alignWav({
    required String wavPath,
    required String text,
  }) async {
    final bytes = await File(wavPath).readAsBytes();
    return alignPcmWavBytes(wavBytes: bytes, text: text);
  }

  ({int durationMs, List<WordTimestamp> timestamps}) alignPcmWavBytes({
    required Uint8List wavBytes,
    required String text,
  }) {
    final words = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    final parsed = _parsePcm16Wav(wavBytes);
    final durationMs = parsed.durationMs;
    if (words.isEmpty || durationMs <= 0) {
      return (durationMs: durationMs, timestamps: const []);
    }

    final activeSpans = _detectSpeechSpans(
      samples: parsed.samples,
      sampleRate: parsed.sampleRate,
      channels: parsed.channels,
    );

    final spans = activeSpans.isNotEmpty
        ? activeSpans
        : [(startMs: 0, endMs: durationMs)];

    final totalActiveMs = spans.fold<int>(
      0,
      (sum, span) => sum + max(1, span.endMs - span.startMs),
    );
    final weights = words
        .map((w) => max(1, w.replaceAll(RegExp(r'[,.!?।;:"\x27]'), '').runes.length))
        .toList();
    final totalWeight = weights.fold<int>(0, (a, b) => a + b);

    final timestamps = <WordTimestamp>[];
    var activeCursorMs = 0.0;

    for (var i = 0; i < words.length; i++) {
      final shareMs = (weights[i] / totalWeight) * totalActiveMs;
      final startMs = _mapActiveOffsetToWallMs(spans, activeCursorMs);
      activeCursorMs += shareMs;
      final endMs = _mapActiveOffsetToWallMs(spans, activeCursorMs)
          .clamp(startMs + 40, durationMs);

      timestamps.add(
        WordTimestamp(
          word: words[i],
          startMs: startMs,
          endMs: endMs,
        ),
      );
    }

    return (durationMs: durationMs, timestamps: timestamps);
  }

  int _mapActiveOffsetToWallMs(
    List<({int startMs, int endMs})> spans,
    double activeOffsetMs,
  ) {
    var remaining = activeOffsetMs;
    for (final span in spans) {
      final len = (span.endMs - span.startMs).toDouble();
      if (remaining <= len) {
        return (span.startMs + remaining).round();
      }
      remaining -= len;
    }
    return spans.last.endMs;
  }

  List<({int startMs, int endMs})> _detectSpeechSpans({
    required Int16List samples,
    required int sampleRate,
    required int channels,
  }) {
    if (samples.isEmpty || sampleRate <= 0 || channels <= 0) return const [];
    const windowMs = 20;
    final framesPerWindow = max(1, (sampleRate * windowMs) ~/ 1000);
    final totalFrames = samples.length ~/ channels;
    final energies = <double>[];

    for (var frame = 0; frame < totalFrames; frame += framesPerWindow) {
      final endFrame = min(totalFrames, frame + framesPerWindow);
      var sumSq = 0.0;
      var count = 0;
      for (var f = frame; f < endFrame; f++) {
        final s = samples[f * channels] / 32768.0;
        sumSq += s * s;
        count++;
      }
      energies.add(count == 0 ? 0.0 : sqrt(sumSq / count));
    }

    if (energies.isEmpty) return const [];
    final peak = energies.reduce(max);
    final threshold = max(0.012, peak * 0.12);

    final spans = <({int startMs, int endMs})>[];
    int? currentStart;

    for (var i = 0; i < energies.length; i++) {
      final voiced = energies[i] >= threshold;
      final tMs = i * windowMs;
      if (voiced && currentStart == null) {
        currentStart = tMs;
      } else if (!voiced && currentStart != null) {
        if (tMs - currentStart >= 60) {
          spans.add((startMs: currentStart, endMs: tMs));
        }
        currentStart = null;
      }
    }

    if (currentStart != null) {
      spans.add((startMs: currentStart, endMs: energies.length * windowMs));
    }
    return spans;
  }

  ({int sampleRate, int channels, int durationMs, Int16List samples})
      _parsePcm16Wav(Uint8List bytes) {
    if (bytes.length < 44) {
      return (sampleRate: 16000, channels: 1, durationMs: 0, samples: Int16List(0));
    }
    final data = ByteData.sublistView(bytes);
    final channels = data.getUint16(22, Endian.little);
    final sampleRate = data.getUint32(24, Endian.little);

    var offset = 12;
    var dataOffset = 44;
    var dataSize = bytes.length - 44;

    while (offset + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = data.getUint32(offset + 4, Endian.little);
      if (id == 'data') {
        dataOffset = offset + 8;
        dataSize = min(chunkSize, bytes.length - dataOffset);
        break;
      }
      offset += 8 + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    final sampleCount = max(0, dataSize ~/ 2);
    final samples = Int16List(sampleCount);
    for (var i = 0; i < sampleCount; i++) {
      samples[i] = data.getInt16(dataOffset + i * 2, Endian.little);
    }

    final bytesPerSec = max(1, sampleRate * channels * 2);
    final durationMs = ((dataSize / bytesPerSec) * 1000).round();
    return (
      sampleRate: sampleRate,
      channels: channels,
      durationMs: durationMs,
      samples: samples,
    );
  }
}
