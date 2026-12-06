import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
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
  VideoPipeline({
    ScriptIntelligenceEngine? intelligence,
    StockMediaService? stockMedia,
    VoiceService? voice,
    VoiceSettingsStore? voiceSettings,
    CaptionGenerator? captions,
    AudioLibraryService? audioLibrary,
    FfmpegCommandBuilder? ffmpegBuilder,
    ProjectCheckpointStore? checkpoints,
    PlatformBridge? platform,
  })  : _intelligence = intelligence ?? ScriptIntelligenceEngine(),
        _stockMedia = stockMedia ?? StockMediaService(),
        _voice = voice ?? VoiceService(),
        _voiceSettings = voiceSettings ?? VoiceSettingsStore(),
        _captions = captions ?? CaptionGenerator(),
        _audioLibrary = audioLibrary ?? AudioLibraryService(),
        _ffmpegBuilder = ffmpegBuilder ?? FfmpegCommandBuilder(),
        _checkpoints = checkpoints ?? ProjectCheckpointStore(),
        _platform = platform ?? PlatformBridge();

  final ScriptIntelligenceEngine _intelligence;
  final StockMediaService _stockMedia;
  final VoiceService _voice;
  final VoiceSettingsStore _voiceSettings;
  final CaptionGenerator _captions;
  final AudioLibraryService _audioLibrary;
  final FfmpegCommandBuilder _ffmpegBuilder;
  final ProjectCheckpointStore _checkpoints;
  final PlatformBridge _platform;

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
    final projectsRoot = p.join(appDir.path, 'inzaa_projects');
    final projectId = _checkpoints.computeProjectId(script, format);
    final workDir = p.join(projectsRoot, projectId);
    final mediaDir = p.join(workDir, 'media');
    final audioDir = p.join(workDir, 'audio');
    final clipsDir = p.join(workDir, 'clips');
    final fontsDir = p.join(appDir.path, 'inzaa_fonts');

    await Directory(mediaDir).create(recursive: true);
    await Directory(audioDir).create(recursive: true);
    await Directory(clipsDir).create(recursive: true);
    await _materializeFonts(fontsDir);

    await _platform.setWakeLock(true);
    try {
      // 1 & 2. Script Analysis + Scene Creation (resumes from checkpoint if present)
      var checkpoint = await _checkpoints.load(projectsRoot, projectId);
      List<ScenePlan> scenes;

      if (checkpoint != null && checkpoint.scenes.isNotEmpty) {
        scenes = checkpoint.scenes;
        onProgress(
          GenerationProgress(
            stage: GenerationStage.scriptAnalysis,
            completedUnits: 1,
            totalUnits: 1,
            detail: 'Resumed saved analysis (${scenes.length} scenes)',
          ),
        );
        onProgress(
          GenerationProgress(
            stage: GenerationStage.sceneCreation,
            completedUnits: scenes.length,
            totalUnits: scenes.length,
            detail: 'Loaded ${scenes.length} scenes from checkpoint',
          ),
        );
      } else {
        final analysis = _intelligence.analyze(
          rawScript: script,
          format: format,
          onChunkProgress: (done, total) {
            onProgress(
              GenerationProgress(
                stage: GenerationStage.scriptAnalysis,
                completedUnits: done,
                totalUnits: total,
                detail: 'Analyzed chunk $done of $total',
              ),
            );
          },
        );
        scenes = analysis.scenes;
        await _checkpoints.save(
          projectsRoot,
          ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes),
        );
        onProgress(
          GenerationProgress(
            stage: GenerationStage.sceneCreation,
            completedUnits: scenes.length,
            totalUnits: scenes.length,
            detail: 'Built ${scenes.length} scenes (${analysis.dominantLanguage.toUpperCase()})',
          ),
        );
      }

      // 3. Visual Search
      final usedUrls = scenes
          .map((s) => s.mediaAsset?.downloadUrl)
          .whereType<String>()
          .toSet();

      for (var i = 0; i < scenes.length; i++) {
        if (scenes[i].mediaAsset == null) {
          final found = await _stockMedia.findBestAsset(
            visualKeywords: scenes[i].visualKeywords,
            format: format,
            usedUrls: usedUrls,
          );
          usedUrls.add(found.downloadUrl);
          scenes[i] = scenes[i].copyWith(mediaAsset: found);
          await _checkpoints.save(
            projectsRoot,
            ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes),
          );
        }
        onProgress(
          GenerationProgress(
            stage: GenerationStage.visualSearch,
            completedUnits: i + 1,
            totalUnits: scenes.length,
            detail: 'Matched scene ${i + 1}/${scenes.length} (${scenes[i].mediaAsset!.provider})',
          ),
        );
      }

      // 4. Video Downloads
      for (var i = 0; i < scenes.length; i++) {
        final asset = scenes[i].mediaAsset!;
        if (asset.localPath == null || !await File(asset.localPath!).exists()) {
          final downloaded = await _stockMedia.downloadAsset(
            asset: asset,
            targetDir: mediaDir,
            sceneIndex: i,
          );
          scenes[i] = scenes[i].copyWith(mediaAsset: downloaded);
          await _checkpoints.save(
            projectsRoot,
            ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes),
          );
        }
        onProgress(
          GenerationProgress(
            stage: GenerationStage.videoDownloads,
            completedUnits: i + 1,
            totalUnits: scenes.length,
            detail: 'Downloaded visual ${i + 1}/${scenes.length}',
          ),
        );
      }

      // 5. Voice Generation
      final voiceSettings = await _voiceSettings.load();
      for (var i = 0; i < scenes.length; i++) {
        final scene = scenes[i];
        final existingAudio = scene.audioPath;
        if (existingAudio == null ||
            !await File(existingAudio).exists() ||
            scene.wordTimestamps.isEmpty) {
          final wavOut = p.join(audioDir, 'scene_$i.wav');
          final speech = await _voice.synthesizeScene(
            text: scene.narrationText,
            languageCode: scene.languageCode,
            settings: voiceSettings,
            outputWavPath: wavOut,
            selectedVoice: selectedVoice,
          );
          scenes[i] = scene.copyWith(
            audioPath: speech.audioPath,
            actualDurationMs: speech.durationMs,
            wordTimestamps: speech.wordTimestamps,
          );
          await _checkpoints.save(
            projectsRoot,
            ProjectCheckpoint(projectId: projectId, format: format, scenes: scenes),
          );
        }
        onProgress(
          GenerationProgress(
            stage: GenerationStage.voiceGeneration,
            completedUnits: i + 1,
            totalUnits: scenes.length,
            detail: 'Voiced scene ${i + 1}/${scenes.length}',
          ),
        );
      }

      // 6. Caption Generation
      final assPath = p.join(workDir, 'captions.ass');
      if (captionsEnabled) {
        final assContent = _captions.generateAss(
          scenes: scenes,
          config: captionConfig,
          format: format,
        );
        await File(assPath).writeAsString(assContent, flush: true);
      }
      onProgress(
        GenerationProgress(
          stage: GenerationStage.captionGeneration,
          completedUnits: 1,
          totalUnits: 1,
          detail: captionsEnabled
              ? 'Aligned ${captionConfig.preset.name} captions'
              : 'Captions turned OFF',
        ),
      );

      // 7. Audio Mixing (strictly skips both BGM and SFX when toggle is OFF)
      final narrationListPath = p.join(audioDir, 'narration.txt');
      await File(narrationListPath).writeAsString(
        scenes.map((s) => "file '${s.audioPath!}'").join('\n'),
        flush: true,
      );
      final narrationConcatPath = p.join(audioDir, 'narration_full.wav');
      await _runFfmpeg([
        '-y',
        '-f',
        'concat',
        '-safe',
        '0',
        '-i',
        narrationListPath,
        '-ar',
        '44100',
        '-ac',
        '2',
        narrationConcatPath,
      ]);

      String? bgmPath;
      final sfxEvents = <({String path, int offsetMs})>[];
      if (backgroundMusicEnabled) {
        final cacheDir = p.join(appDir.path, 'inzaa_audio_cache');
        await Directory(cacheDir).create(recursive: true);
        bgmPath = await _audioLibrary.fetchBackgroundMusic(
          emotion: scenes.first.emotion,
          cacheDir: cacheDir,
        );
        var offsetMs = 0;
        for (final scene in scenes) {
          if (scene.sfxCue != null) {
            final sfxPath = await _audioLibrary.fetchSfx(
              sfxCue: scene.sfxCue!,
              cacheDir: cacheDir,
            );
            if (sfxPath != null) {
              sfxEvents.add((path: sfxPath, offsetMs: offsetMs));
            }
          }
          offsetMs += scene.effectiveDurationMs;
        }
      }

      final totalDurationSec =
          scenes.fold<int>(0, (sum, s) => sum + s.effectiveDurationMs) / 1000.0;
      final mixedAudioPath = p.join(workDir, 'mixed_audio.m4a');
      await _runFfmpeg(
        _ffmpegBuilder.buildAudioMixArgs(
          narrationConcatPath: narrationConcatPath,
          includeBackgroundMusic: backgroundMusicEnabled,
          backgroundMusicPath: bgmPath,
          sfxEvents: sfxEvents,
          totalDurationSec: totalDurationSec,
          outputAudioPath: mixedAudioPath,
        ),
      );
      onProgress(
        GenerationProgress(
          stage: GenerationStage.audioMixing,
          completedUnits: 1,
          totalUnits: 1,
          detail: backgroundMusicEnabled
              ? 'Mixed narration, music & ${sfxEvents.length} SFX'
              : 'Narration-only mix (Music OFF)',
        ),
      );

      // 8. Automatic Editing (aspect-safe scene clips)
      final clipPaths = <String>[];
      for (var i = 0; i < scenes.length; i++) {
        final clipOut = p.join(clipsDir, 'clip_$i.mp4');
        await _runFfmpeg(
          _ffmpegBuilder.buildSceneClipArgs(
            scene: scenes[i],
            format: format,
            outputPath: clipOut,
          ),
        );
        clipPaths.add(clipOut);
        onProgress(
          GenerationProgress(
            stage: GenerationStage.automaticEditing,
            completedUnits: i + 1,
            totalUnits: scenes.length,
            detail: 'Edited clip ${i + 1}/${scenes.length} (${format.aspectLabel})',
          ),
        );
      }

      // 9. Final Rendering
      final videoConcatPath = p.join(clipsDir, 'clips.txt');
      await File(videoConcatPath).writeAsString(
        clipPaths.map((c) => "file '$c'").join('\n'),
        flush: true,
      );
      final finalMp4Path = p.join(workDir, 'inzaa_${format.name}.mp4');
      await _runFfmpeg(
        _ffmpegBuilder.buildFinalRenderArgs(
          videoConcatListPath: videoConcatPath,
          mixedAudioPath: mixedAudioPath,
          captionsEnabled: captionsEnabled,
          assSubtitlePath: assPath,
          fontsDir: fontsDir,
          finalMp4Path: finalMp4Path,
        ),
      );
      onProgress(
        const GenerationProgress(
          stage: GenerationStage.finalRendering,
          completedUnits: 1,
          totalUnits: 1,
          detail: 'Encoded final MP4',
        ),
      );

      // 10. Gallery Export via Android MediaStore
      final displayName =
          'INZAA_${format.aspectLabel.replaceAll(':', 'x')}_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final galleryUri = await _platform.saveVideoToGallery(
        localPath: finalMp4Path,
        displayName: displayName,
      );
      await _platform.showCompletionNotification(
        title: 'INZAA AI video ready',
        body: 'Saved $displayName to Movies/INZAA_AI',
      );
      onProgress(
        const GenerationProgress(
          stage: GenerationStage.galleryExport,
          completedUnits: 1,
          totalUnits: 1,
          detail: 'Saved to Gallery (Movies/INZAA_AI)',
        ),
      );

      final attributions = scenes
          .map((s) => s.mediaAsset)
          .whereType<StockMediaAsset>()
          .map((a) => '${a.attribution} — ${a.license}')
          .toSet()
          .toList();

      return PipelineResult(
        localMp4Path: finalMp4Path,
        galleryUri: galleryUri,
        attributions: attributions,
      );
    } finally {
      await _platform.setWakeLock(false);
    }
  }

  Future<void> _runFfmpeg(List<String> args) async {
    final session = await FFmpegKit.executeWithArguments(args);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code)) {
      final logs = await session.getOutput();
      throw StateError('FFmpeg step failed: ${logs ?? 'unknown error'}');
    }
  }

  Future<void> _materializeFonts(String fontsDir) async {
    await Directory(fontsDir).create(recursive: true);
    const bundledFonts = [
      'assets/fonts/NotoSansDevanagari-Regular.ttf',
      'assets/fonts/NotoSansDevanagari-Bold.ttf',
    ];
    for (final assetPath in bundledFonts) {
      final outFile = File(p.join(fontsDir, p.basename(assetPath)));
      if (await outFile.exists()) continue;
      try {
        final data = await rootBundle.load(assetPath);
        await outFile.writeAsBytes(data.buffer.asUint8List(), flush: true);
      } catch (_) {
        // Falls back to system Noto Devanagari if font assets were not added yet.
      }
    }
  }
}
