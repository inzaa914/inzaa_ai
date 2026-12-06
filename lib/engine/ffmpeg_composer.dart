import '../models/scene_plan.dart';
import '../models/video_format.dart';

class FfmpegCommandBuilder {
  /// Builds an aspect-preserving clip normalization command (no stretching).
  List<String> buildSceneClipArgs({
    required ScenePlan scene,
    required VideoFormat format,
    required String outputPath,
  }) {
    final asset = scene.mediaAsset;
    if (asset == null || asset.localPath == null) {
      throw StateError('Scene ${scene.index} has no downloaded visual asset.');
    }

    final durationSec = (scene.effectiveDurationMs / 1000.0).toStringAsFixed(3);
    final w = format.width;
    final h = format.height;

    if (asset.mediaType == StockMediaType.image) {
      final totalFrames = ((scene.effectiveDurationMs / 1000.0) * format.fps)
          .round()
          .clamp(30, 1800);
      return [
        '-y',
        '-loop',
        '1',
        '-i',
        asset.localPath!,
        '-vf',
        format == VideoFormat.shortVertical ? 'split[bg][fg];[bg]scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h,boxblur=22:2[b];[fg]scale=$w:-2[f];[b][f]overlay=(W-w)/2:(H-h)/2,' : 'scale=$w:$h:force_original_aspect_ratio=increase,'
            format == VideoFormat.shortVertical ? '' : 'crop=$w:$h,'
            "zoompan=z='min(zoom+0.0008,1.08)':d=$totalFrames:s=${w}x$h:fps=${format.fps},"
            'format=yuv420p',
        '-t',
        durationSec,
        '-an',
        '-c:v',
        'libx264',
        '-preset',
        'ultrafast', '-threads', '0',
        '-crf',
        '23',
        outputPath,
      ];
    }

    return [
      '-y',
      '-stream_loop',
      '-1',
      '-i',
      asset.localPath!,
      '-t',
      durationSec,
      '-vf',
      format == VideoFormat.shortVertical ? 'split[bg][fg];[bg]scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h,boxblur=22:2[b];[fg]scale=$w:-2[f];[b][f]overlay=(W-w)/2:(H-h)/2,' : 'scale=$w:$h:force_original_aspect_ratio=increase,'
          format == VideoFormat.shortVertical ? '' : 'crop=$w:$h,'
          'fps=${format.fps},'
          'format=yuv420p',
      '-an',
      '-c:v',
      'libx264',
      '-preset',
      'ultrafast', '-threads', '0',
      '-crf',
      '23',
      outputPath,
    ];
  }

  /// Mixes narration with optional background music and optional SFX.
  /// When [includeBackgroundMusic] is false, both music and SFX are excluded.
  List<String> buildAudioMixArgs({
    required String narrationConcatPath,
    required bool includeBackgroundMusic,
    required String? backgroundMusicPath,
    required List<({String path, int offsetMs})> sfxEvents,
    required double totalDurationSec,
    required String outputAudioPath,
  }) {
    final fadeOutStart = (totalDurationSec - 1.2).clamp(0.0, totalDurationSec);

    if (!includeBackgroundMusic) {
      return [
        '-y',
        '-i',
        narrationConcatPath,
        '-af',
        'afade=t=in:st=0:d=0.15,afade=t=out:st=${fadeOutStart.toStringAsFixed(2)}:d=0.4',
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        outputAudioPath,
      ];
    }

    final args = <String>['-y', '-i', narrationConcatPath];
    final filters = <String>[];
    final mixLabels = <String>['[0:a]'];
    var inputIdx = 1;

    if (backgroundMusicPath != null) {
      args.addAll(['-stream_loop', '-1', '-i', backgroundMusicPath]);
      filters.add(
        '[$inputIdx:a]volume=0.05,lowpass=f=3200,'
        'afade=t=in:st=0:d=0.8,'
        'afade=t=out:st=${fadeOutStart.toStringAsFixed(2)}:d=1.2[bgm]',
      );
      mixLabels.add('[bgm]');
      inputIdx++;
    }

    for (final sfx in sfxEvents) {
      args.addAll(['-i', sfx.path]);
      final tag = 'sfx$inputIdx';
      filters.add(
        '[$inputIdx:a]adelay=${sfx.offsetMs}|${sfx.offsetMs},volume=0.10[$tag]',
      );
      mixLabels.add('[$tag]');
      inputIdx++;
    }

    if (mixLabels.length == 1) {
      return [
        '-y',
        '-i',
        narrationConcatPath,
        '-c:a',
        'aac',
        '-b:a',
        '192k',
        outputAudioPath,
      ];
    }

    filters.add(
      '${mixLabels.join()}amix=inputs=${mixLabels.length}:duration=first:dropout_transition=2[aout]',
    );

    args.addAll([
      '-filter_complex',
      filters.join(';'),
      '-map',
      '[aout]',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      outputAudioPath,
    ]);
    return args;
  }

  List<String> buildFinalRenderArgs({
    required String videoConcatListPath,
    required String mixedAudioPath,
    required bool captionsEnabled,
    required String assSubtitlePath,
    required String fontsDir,
    required String finalMp4Path,
  }) {
    final args = <String>[
      '-y',
      '-f',
      'concat',
      '-safe',
      '0',
      '-i',
      videoConcatListPath,
      '-i',
      mixedAudioPath,
    ];

    if (captionsEnabled) {
      final safeAss = assSubtitlePath.replaceAll("'", r"\'");
      final safeFonts = fontsDir.replaceAll("'", r"\'");
      args.addAll([
        '-vf',
        "subtitles=$assPath:fontsdir=$fontsDir",
        '-c:v',
        'libx264',
        '-preset',
        'ultrafast', '-threads', '0',
        '-crf',
        '22',
      ]);
    } else {
      args.addAll(['-c:v', 'copy']);
    }

    args.addAll([
      '-c:a',
      'copy',
      '-movflags',
      '+faststart',
      '-shortest',
      finalMp4Path,
    ]);
    return args;
  }
}
