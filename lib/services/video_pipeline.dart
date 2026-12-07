import 'dart:typed_data';
import 'dart:io';
import 'dart:math';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../engine/caption_generator.dart';
import '../engine/ffmpeg_composer.dart';
import '../engine/script_intelligence_engine.dart';
import '../models/caption_style.dart';
import '../models/generation_stage.dart';
import '../models/scene_plan.dart';
import '../models/video_format.dart';
import 'audio_library_service.dart';
import 'platform_bridge.dart';
import 'project_checkpoint_store.dart';
import 'stock_media_service.dart';
import 'voice_service.dart';
import 'voice_settings_store.dart';

class PipelineResult {
  const PipelineResult({
    required this.localMp4Path,
    required this.galleryUri,
    required this.attributions,
  });

  final String localMp4Path;
  final String galleryUri;
  final List<String> attributions;
}

class VideoPipeline {
  final _intelligence = ScriptIntelligenceEngine();
  final _stockMedia = StockMediaService();
  final _voice = VoiceService();
  final _voiceSettings = VoiceSettingsStore();
  final _captions = CaptionGenerator();
  final _audioLibrary = AudioLibraryService();
  final _ffmpeg = FfmpegCommandBuilder();
  final _checkpoints = ProjectCheckpointStore();
  final _platform = PlatformBridge();

  Future<PipelineResult> run({
    required String script,
    required VideoFormat format,
    required bool captionsEnabled,
    required CaptionConfig captionConfig,
    required bool backgroundMusicEnabled,
    VoiceOption? selectedVoice,
    required void Function(GenerationProgress progress) onProgress,
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final root = p.join(appDir.path, 'inzaa_projects');
    final projectId = _checkpoints.computeProjectId('$script::${selectedVoice?.provider}:${selectedVoice?.voiceId}', format);
    final workDir = p.join(root, projectId);
    final mediaDir = p.join(workDir, 'media');
    final audioDir = p.join(workDir, 'audio');
    final clipsDir = p.join(workDir, 'clips');
    final fontsDir = p.join(appDir.path, 'inzaa_fonts');

    await Directory(mediaDir).create(recursive: true);
    await Directory(audioDir).create(recursive: true);
    await Directory(clipsDir).create(recursive: true);
    await _materializeFonts(fontsDir);
    await FFmpegKitConfig.setFontDirectoryList([fontsDir, '/system/fonts']);

    await _platform.setWakeLock(true);
    try {
      final saved = await _checkpoints.load(root, projectId);
      List<ScenePlan> scenes;
      if (saved != null && saved.scenes.isNotEmpty) {
        scenes = saved.scenes;
      } else {
        final res = _intelligence.analyze(
          rawScript: script,
          format: format,
          onChunkProgress: (d, t) => onProgress(GenerationProgress(
            stage: GenerationStage.scriptAnalysis,
            completedUnits: d,
            totalUnits: t,
            detail: 'Chunk $d/$t',
          )),
        );
        scenes = res.scenes;
        await _checkpoints.save(root, ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes));
      }
      onProgress(GenerationProgress(
        stage: GenerationStage.sceneCreation,
        completedUnits: scenes.length,
        totalUnits: scenes.length,
        detail: '${scenes.length} scenes',
      ));

      final voiceSettings = await _voiceSettings.load();
      for (var i = 0; i < scenes.length; i++) {
        final s = scenes[i];
        if (s.audioPath == null || !await File(s.audioPath!).exists() || s.wordTimestamps.isEmpty) {
          final speech = await _voice.synthesizeScene(
            text: s.narrationText,
            languageCode: s.languageCode,
            settings: voiceSettings,
            outputWavPath: p.join(audioDir, 'scene_$i.wav'),
            selectedVoice: selectedVoice,
          );
          scenes[i] = s.copyWith(
            audioPath: speech.audioPath,
            actualDurationMs: speech.durationMs,
            wordTimestamps: speech.wordTimestamps,
          );
          await _checkpoints.save(root, ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes));
        }
        onProgress(GenerationProgress(
          stage: GenerationStage.voiceGeneration,
          completedUnits: i + 1,
          totalUnits: scenes.length,
          detail: 'Voice ${i + 1}/${scenes.length}',
        ));
      }

      final assPath = p.join(workDir, 'captions.ass');
      if (captionsEnabled) {
        await File(assPath).writeAsString(
          _captions.generateAss(scenes: scenes, config: captionConfig, format: format),
          flush: true,
        );
      }
      onProgress(GenerationProgress(
        stage: GenerationStage.captionGeneration,
        completedUnits: 1,
        totalUnits: 1,
        detail: captionsEnabled ? captionConfig.preset.name : 'OFF',
      ));

      final usedUrls = scenes.map((s) => s.mediaAsset?.downloadUrl).whereType<String>().toSet();
      var done = 0;
      for (var start = 0; start < scenes.length; start += 3) {
        final end = min(scenes.length, start + 3);
        final batch = <Future<void>>[];
        for (var i = start; i < end; i++) {
          final m = scenes[i].mediaAsset;
          if (m != null && m.localPath != null && await File(m.localPath!).exists()) {
            done++;
            continue;
          }
          batch.add(() async {
            final asset = await _stockMedia.resolveAndDownload(
              visualKeywords: scenes[i].visualKeywords,
              format: format,
              usedUrls: usedUrls,
              targetDir: mediaDir,
              sceneIndex: i,
            );
            scenes[i] = scenes[i].copyWith(mediaAsset: asset);
            done++;
            onProgress(GenerationProgress(
              stage: GenerationStage.videoDownloads,
              completedUnits: done,
              totalUnits: scenes.length,
              detail: '${asset.provider} ($done/${scenes.length})',
            ));
          }());
        }
        await Future.wait(batch);
        await _checkpoints.save(root, ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes));
      }

      final narrList = p.join(audioDir, 'narration.txt');
      await File(narrList).writeAsString(scenes.map((s) => "file '${s.audioPath!}'").join('\n'), flush: true);
      final narrFull = p.join(audioDir, 'narration_full.wav');
      await _runFfmpeg(['-y', '-f', 'concat', '-safe', '0', '-i', narrList, '-ar', '44100', '-ac', '2', narrFull]);

      String? bgm;
      final sfx = <({String path, int offsetMs})>[];
      if (backgroundMusicEnabled) {
        final cache = p.join(appDir.path, 'inzaa_audio_cache');
        await Directory(cache).create(recursive: true);
        bgm = await _audioLibrary.fetchBackgroundMusic(emotion: _dominantEmotion(scenes), cacheDir: cache);
        var ms = 0;
        final gPath = p.join(cache, 'glitch_cut.wav');
        const n = 6720;
        final b = Uint8List(44 + n * 2);
        final d = ByteData.sublistView(b);
        b.setAll(0, [82, 73, 70, 70, 0, 0, 0, 0, 87, 65, 86, 69, 102, 109, 116, 32, 16, 0, 0, 0, 1, 0, 1, 0, 192, 93, 0, 0, 128, 187, 0, 0, 2, 0, 16, 0, 100, 97, 116, 97, 0, 0, 0, 0]);
        d.setUint32(4, 36 + n * 2, Endian.little); d.setUint32(40, n * 2, Endian.little);
        var s0 = 1337;
        for (var i = 0; i < n; i++) {
          s0 = (s0 * 1103515245 + 12345) & 0x7fffffff;
          final gate = (i > 1800 && i < 2350) ? 0 : 1;
          final v = ((s0 >> 16) - 16384) * gate;
          d.setInt16(44 + i * 2, (v * (n - i) ~/ n).clamp(-26000, 26000), Endian.little);
        }
        await File(gPath).writeAsBytes(b, flush: true);
        for (final s in scenes) {
          var cue = s.sfxCue; if (cue == null) { if (s.index > 0) { if (s.index % 4 == 0) cue = 'whoosh'; if (s.index % 4 == 3) cue = 'whoosh'; } } if (cue != null) {
            final hit = await _audioLibrary.fetchSfx(sfxCue: cue, cacheDir: cache);
            if (hit != null) sfx.add((path: hit, offsetMs: ms));
          }
          if (s.index > 0) { if (s.index % 3 == 0) sfx.add((path: gPath, offsetMs: ms)); } ms += s.effectiveDurationMs;
        }
      }

      final totalSec = scenes.fold<int>(0, (sum, s) => sum + s.effectiveDurationMs) / 1000.0;
      final mixed = p.join(workDir, 'mixed_audio.m4a');
      await _runFfmpeg(_ffmpeg.buildAudioMixArgs(
        narrationConcatPath: narrFull,
        includeBackgroundMusic: backgroundMusicEnabled,
        backgroundMusicPath: bgm,
        sfxEvents: sfx,
        totalDurationSec: totalSec,
        outputAudioPath: mixed,
      ));
      onProgress(const GenerationProgress(stage: GenerationStage.audioMixing, completedUnits: 1, totalUnits: 1, detail: 'Done'));

      final clips = <String>[];
      for (var i = 0; i < scenes.length; i++) {
        final out = p.join(clipsDir, 'clip_$i.mp4');
        await _runFfmpeg(_ffmpeg.buildSceneClipArgs(scene: scenes[i], format: format, outputPath: out));
        clips.add(out);
        onProgress(GenerationProgress(stage: GenerationStage.automaticEditing, completedUnits: i + 1, totalUnits: scenes.length, detail: 'Clip ${i + 1}/${scenes.length}'));
      }

      final clipList = p.join(clipsDir, 'clips.txt');
      await File(clipList).writeAsString(clips.map((c) => "file '$c'").join('\n'), flush: true);
      final mp4 = p.join(workDir, 'inzaa_${format.name}.mp4');
      await _runFfmpeg(_ffmpeg.buildFinalRenderArgs(
        videoConcatListPath: clipList,
        mixedAudioPath: mixed,
        captionsEnabled: captionsEnabled,
        assSubtitlePath: assPath,
        fontsDir: fontsDir,
        finalMp4Path: mp4,
      ));
      onProgress(const GenerationProgress(stage: GenerationStage.finalRendering, completedUnits: 1, totalUnits: 1, detail: 'Preview ready'));

      return PipelineResult(
        localMp4Path: mp4,
        galleryUri: '',
        attributions: scenes
            .map((s) => s.mediaAsset)
            .whereType<StockMediaAsset>()
            .map((a) => '${a.attribution} — ${a.license}')
            .toSet()
            .toList(),
      );
    } finally {
      await _platform.setWakeLock(false);
    }
  }

  Future<void> _runFfmpeg(List<String> args) async {
    final session = await FFmpegKit.executeWithArguments(args);
    if (!ReturnCode.isSuccess(await session.getReturnCode())) {
      throw StateError('FFmpeg failed: ${await session.getOutput() ?? 'error'}');
    }
  }

  Future<void> _materializeFonts(String dir) async {
    await Directory(dir).create(recursive: true);
    for (final path in const [
      'assets/fonts/NotoSansDevanagari-Regular.ttf',
      'assets/fonts/NotoSansDevanagari-Bold.ttf',
    ]) {
      final f = File(p.join(dir, p.basename(path)));
      if (await f.exists()) continue;
      try {
        final data = await rootBundle.load(path);
        await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      } catch (_) {}
    }
  }
  SceneEmotion _dominantEmotion(List<ScenePlan> scenes) { final counts = <SceneEmotion, int>{}; for (final s in scenes) { counts[s.emotion] = (counts[s.emotion] ?? 0) + 1; } return counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key; }
}
