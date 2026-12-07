import 'package:flutter_test/flutter_test.dart';
import 'package:inzaa_ai/engine/caption_generator.dart';
import 'package:inzaa_ai/engine/ffmpeg_composer.dart';
import 'package:inzaa_ai/engine/script_intelligence_engine.dart';
import 'package:inzaa_ai/models/caption_style.dart';
import 'package:inzaa_ai/models/scene_plan.dart';
import 'package:inzaa_ai/models/video_format.dart';

void main() {
  test('analyzes Hindi script and extracts visual keywords + SFX', () {
    final engine = ScriptIntelligenceEngine();
    final result = engine.analyze(
      rawScript:
          'सुबह बारिश में शहर की सड़क शांत थी। मेहनत और हिम्मत से नया सपना बनता है।',
      format: VideoFormat.shortVertical,
    );

    expect(result.dominantLanguage, 'hi');
    expect(result.scenes, isNotEmpty);
    expect(result.scenes.first.sfxCue, 'rain');
    expect(result.scenes.first.visualKeywords, isNotEmpty);
  });

  test('chunks 6,000-word long scripts cleanly for 16:9', () {
    final engine = ScriptIntelligenceEngine();
    final longScript = List.generate(
      600,
      (i) => 'सुबह पहाड़ पर नई उम्मीद के साथ कदम आगे बढ़ते हैं।',
    ).join(' ');

    final result = engine.analyze(
      rawScript: longScript,
      format: VideoFormat.longHorizontal,
    );

    expect(result.wordCount, ScriptIntelligenceEngine.maxWords);
    expect(result.chunkCount, greaterThan(10));
    expect(result.scenes.length, greaterThan(50));
  });

  test('generates ASS subtitles for all 24 styles with Hindi text', () {
    final generator = CaptionGenerator();
    expect(CaptionStylePreset.all.length, 24);

    const scene = ScenePlan(
      index: 0,
      narrationText: 'हर सुबह नई शुरुआत',
      languageCode: 'hi',
      emotion: SceneEmotion.inspiring,
      locations: [],
      objects: [],
      actions: [],
      visualKeywords: ['mountain sunrise'],
      sfxCue: null,
      estimatedDurationMs: 3000,
      actualDurationMs: 2400,
      wordTimestamps: [
        WordTimestamp(word: 'हर', startMs: 0, endMs: 500),
        WordTimestamp(word: 'सुबह', startMs: 500, endMs: 1100),
        WordTimestamp(word: 'नई', startMs: 1100, endMs: 1700),
        WordTimestamp(word: 'शुरुआत', startMs: 1700, endMs: 2400),
      ],
    );

    for (final preset in CaptionStylePreset.all) {
      final ass = generator.generateAss(
        scenes: const [scene],
        config: CaptionConfig(styleId: preset.id),
        format: VideoFormat.shortVertical,
      );
      expect(ass, contains('PlayResX: 1080'));
      expect(ass, contains('PlayResY: 1920'));
      expect(ass, contains('शुरुआत'));
    }
  });

  test('omits music and SFX when Background Music is OFF', () {
    final builder = FfmpegCommandBuilder();
    final args = builder.buildAudioMixArgs(
      narrationConcatPath: '/tmp/narration.wav',
      includeBackgroundMusic: false,
      backgroundMusicPath: '/tmp/bgm.ogg',
      sfxEvents: const [(path: '/tmp/rain.ogg', offsetMs: 500)],
      totalDurationSec: 12.0,
      outputAudioPath: '/tmp/out.m4a',
    );

    expect(args.contains('/tmp/bgm.ogg'), isFalse);
    expect(args.contains('/tmp/rain.ogg'), isFalse);
  });
}
