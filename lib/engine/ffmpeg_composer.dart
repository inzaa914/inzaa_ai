import '../models/scene_plan.dart';
import '../models/video_format.dart';

class FfmpegCommandBuilder {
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

    final fit = format == VideoFormat.shortVertical
        ? 'scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h'
        : 'scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h';

    if (asset.mediaType == StockMediaType.image) {
      final frames = ((scene.effectiveDurationMs / 1000.0) * format.fps).round().clamp(30, 1800);
      return [
        '-y', '-loop', '1', '-i', asset.localPath!,
        '-vf', "$fit,zoompan=z='min(zoom+0.0005,1.05)':d=$frames:s=${w}x$h:fps=${format.fps},format=yuv420p",
        '-t', durationSec, '-an', '-c:v', 'libx264', '-preset', 'ultrafast', '-threads', '0', '-crf', '23',
        outputPath,
      ];
    }

    return [
      '-y', '-stream_loop', '-1', '-i', asset.localPath!,
      '-t', durationSec,
      '-vf', () {
        final beat = scene.index > 0 && scene.index % 3 == 0;
        final g = beat ? ",rgbashift=rh=-${(w * 0.04).round()}:bh=${(w * 0.04).round()}:enable='lt(t,0.28)',eq=brightness=0.16:contrast=1.35:enable='lt(t,0.12)'" : '';
        final z = scene.index % 3 == 1 ? ',scale=trunc($w*1.06/2)*2:trunc($h*1.06/2)*2,crop=$w:$h:0:0' : (scene.index % 3 == 2 ? ',scale=trunc($w*1.06/2)*2:trunc($h*1.06/2)*2,crop=$w:$h:trunc($w*0.04):0' : '');
        return '$fit$z$g,fps=${format.fps},format=yuv420p';
      }(),
      '-an', '-c:v', 'libx264', '-preset', 'ultrafast', '-threads', '0', '-crf', '23',
      outputPath,
    ];
  }

  List<String> buildAudioMixArgs({
    required String narrationConcatPath,
    required bool includeBackgroundMusic,
    required String? backgroundMusicPath,
    required List<({String path, int offsetMs})> sfxEvents,
    required double totalDurationSec,
    required String outputAudioPath,
  }) {
    final fadeOut = (totalDurationSec - 1.2).clamp(0.0, totalDurationSec);
    if (!includeBackgroundMusic) {
      return [
        '-y', '-i', narrationConcatPath,
        '-af', 'afade=t=in:st=0:d=0.15,afade=t=out:st=${fadeOut.toStringAsFixed(2)}:d=0.4',
        '-c:a', 'aac', '-b:a', '192k', outputAudioPath,
      ];
    }

    final args = <String>['-y', '-i', narrationConcatPath];
    final filters = <String>[];
    final labels = <String>['[0:a]'];
    var idx = 1;

    if (backgroundMusicPath != null) {
      args.addAll(['-stream_loop', '-1', '-i', backgroundMusicPath]);
      filters.add('[$idx:a]volume=0.05,lowpass=f=3200,afade=t=in:st=0:d=0.8,afade=t=out:st=${fadeOut.toStringAsFixed(2)}:d=1.2[bgm]');
      labels.add('[bgm]');
      idx++;
    }
    for (final sfx in sfxEvents) {
      args.addAll(['-i', sfx.path]);
      filters.add('[$idx:a]adelay=${sfx.offsetMs}|${sfx.offsetMs},volume=0.38[sfx$idx]');
      labels.add('[sfx$idx]');
      idx++;
    }
    if (labels.length == 1) {
      return ['-y', '-i', narrationConcatPath, '-c:a', 'aac', '-b:a', '192k', outputAudioPath];
    }
    filters.add('${labels.join()}amix=inputs=${labels.length}:duration=first:dropout_transition=2:normalize=0[aout]');
    args.addAll(['-filter_complex', filters.join(';'), '-map', '[aout]', '-c:a', 'aac', '-b:a', '192k', outputAudioPath]);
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
    final args = <String>['-y', '-f', 'concat', '-safe', '0', '-i', videoConcatListPath, '-i', mixedAudioPath];
    if (captionsEnabled) {
      args.addAll([
        '-vf', 'subtitles=$assSubtitlePath:fontsdir=$fontsDir',
        '-c:v', 'libx264', '-preset', 'ultrafast', '-threads', '0', '-crf', '22',
      ]);
    } else {
      args.addAll(['-c:v', 'copy']);
    }
    args.addAll(['-c:a', 'copy', '-movflags', '+faststart', '-shortest', finalMp4Path]);
    return args;
  }
}
