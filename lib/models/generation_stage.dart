enum GenerationStage {
  scriptAnalysis('Script Analysis'),
  sceneCreation('Scene Creation'),
  visualSearch('Visual Search'),
  videoDownloads('Video Downloads'),
  voiceGeneration('Voice Generation'),
  captionGeneration('Caption Generation'),
  audioMixing('Audio Mixing'),
  automaticEditing('Automatic Editing'),
  finalRendering('Final Rendering'),
  galleryExport('Gallery Export');

  const GenerationStage(this.label);
  final String label;
}

class GenerationProgress {
  const GenerationProgress({
    required this.stage,
    required this.completedUnits,
    required this.totalUnits,
    required this.detail,
  });

  final GenerationStage stage;
  final int completedUnits;
  final int totalUnits;
  final String detail;

  double get stageFraction =>
      totalUnits <= 0 ? 0.0 : (completedUnits / totalUnits).clamp(0.0, 1.0);

  double get overallFraction {
    final stageIndex = GenerationStage.values.indexOf(stage);
    final totalStages = GenerationStage.values.length;
    return ((stageIndex + stageFraction) / totalStages).clamp(0.0, 1.0);
  }
}
