import '../models/caption_style.dart';
import '../models/scene_plan.dart';
import '../models/video_format.dart';

class CaptionGenerator {
  String generateAss({
    required List<ScenePlan> scenes,
    required CaptionConfig config,
    required VideoFormat format,
  }) {
    final preset = config.preset;
    final alignment = switch (config.effectivePosition) {
      CaptionPosition.bottom => 2,
      CaptionPosition.center => 5,
      CaptionPosition.top => 8,
    };

    final marginV = format == VideoFormat.shortVertical ? 340 : 80;
    final primaryAss = _hexToAss(config.effectivePrimaryHex);
    final highlightAss = _hexToAss(config.effectiveHighlightHex);
    final outlineAss = _hexToAss(preset.outlineHex);
    final backAss = 'final backAss = _hexToAss(preset.backHex);HFF000000';

    final buf = StringBuffer()
      ..writeln('[Script Info]')
      ..writeln('Title: INZAA AI Captions')
      ..writeln('ScriptType: v4.00+')
      ..writeln('PlayResX: ${format.width}')
      ..writeln('PlayResY: ${format.height}')
      ..writeln('WrapStyle: 2')
      ..writeln('ScaledBorderAndShadow: yes')
      ..writeln()
      ..writeln('[V4+ Styles]')
      ..writeln(
        'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
        'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, '
        'ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
        'Alignment, MarginL, MarginR, MarginV, Encoding',
      )
      ..writeln(
        'Style: Default,${config.fontFamily},${preset.fontSize},'
        '$primaryAss,$highlightAss,$outlineAss,$backAss,'
        '${preset.bold ? -1 : 0},0,0,0,100,100,0,0,'
        '1,${preset.outlineWidth},${preset.shadowDepth},'
        '$alignment,64,64,$marginV,1',
      )
      ..writeln()
      ..writeln('[Events]')
      ..writeln(
        'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text',
      );

    var sceneOffsetMs = 0;
    final wordsPerCue = format == VideoFormat.shortVertical ? 4 : 7;

    for (final scene in scenes) {
      final words = scene.wordTimestamps;
      if (words.isEmpty) {
        sceneOffsetMs += scene.effectiveDurationMs;
        continue;
      }

      if (preset.animation == CaptionAnimation.wordByWord) {
        for (final w in words) {
          final start = _fmtTime(sceneOffsetMs + w.startMs);
          final end = _fmtTime(sceneOffsetMs + w.endMs);
          final escaped = _escapeAss(w.word);
          buf.writeln(
            'Dialogue: 0,$start,$end,Default,,0,0,0,,'
            r'{\fscx112\fscy112\t(0,90,\fscx100\fscy100)}'
            '$escaped',
          );
        }
      } else {
        for (var i = 0; i < words.length; i += wordsPerCue) {
          final chunk = words.sublist(
            i,
            (i + wordsPerCue) > words.length ? words.length : i + wordsPerCue,
          );
          final startMs = sceneOffsetMs + chunk.first.startMs;
          final endMs = sceneOffsetMs + chunk.last.endMs;
          final line = _formatAnimatedChunk(
            chunk: chunk,
            animation: preset.animation,
            highlightAss: highlightAss,
            primaryAss: primaryAss,
          );
          buf.writeln(
            'Dialogue: 0,${_fmtTime(startMs)},${_fmtTime(endMs)},Default,,0,0,0,,$line',
          );
        }
      }

      sceneOffsetMs += scene.effectiveDurationMs;
    }

    return buf.toString();
  }

  String _formatAnimatedChunk({
    required List<WordTimestamp> chunk,
    required CaptionAnimation animation,
    required String highlightAss,
    required String primaryAss,
  }) {
    if (animation == CaptionAnimation.karaoke ||
        animation == CaptionAnimation.typewriter) {
      final parts = <String>[];
      for (final w in chunk) {
        final cs = ((w.endMs - w.startMs) / 10).round().clamp(4, 500);
        parts.add('{\\kf$cs}${_escapeAss(w.word)}');
      }
      return parts.join(' ');
    }

    if (animation == CaptionAnimation.pop) {
      final text = chunk.map((w) => _escapeAss(w.word)).join(' ');
      return '{\\c$highlightAss\\fscx108\\fscy108\\t(0,110,\\fscx100\\fscy100\\c$primaryAss)}$text';
    }

    if (animation == CaptionAnimation.slideUp) {
      final text = chunk.map((w) => _escapeAss(w.word)).join(' ');
      return '{\\fad(90,60)}$text';
    }

    return chunk.map((w) => _escapeAss(w.word)).join(' ');
  }

  String _escapeAss(String input) =>
      input
          .replaceAll(r'\', r'\\')
          .replaceAll('{', r'\{')
          .replaceAll('}', r'\}')
          .replaceAllMapped(RegExp(r'((?:[\u0915-\u0939\u0958-\u095F]\u093C?\u094D)*[\u0915-\u0939\u0958-\u095F]\u093C?)\u093F'), (m) => '\u093F${m[1]}');

  String _fmtTime(int totalMs) {
    final safe = totalMs < 0 ? 0 : totalMs;
    final hours = safe ~/ 3600000;
    final mins = (safe % 3600000) ~/ 60000;
    final secs = (safe % 60000) ~/ 1000;
    final centis = (safe % 1000) ~/ 10;
    return '$hours:${mins.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}.${centis.toString().padLeft(2, '0')}';
  }

  /// Converts `#RRGGBB` or `#AARRGGBB` into ASS `&HAABBGGRR`.
  String _hexToAss(String hex) {
    final clean = hex.replaceFirst('#', '').toUpperCase();
    String aa = '00';
    String rr = 'FF';
    String gg = 'FF';
    String bb = 'FF';

    if (clean.length == 6) {
      rr = clean.substring(0, 2);
      gg = clean.substring(2, 4);
      bb = clean.substring(4, 6);
    } else if (clean.length == 8) {
      final opacity = int.parse(clean.substring(0, 2), radix: 16);
      final assAlpha = 255 - opacity;
      aa = assAlpha.toRadixString(16).padLeft(2, '0').toUpperCase();
      rr = clean.substring(2, 4);
      gg = clean.substring(4, 6);
      bb = clean.substring(6, 8);
    }
    return '&H$aa$bb$gg$rr';
  }
}
