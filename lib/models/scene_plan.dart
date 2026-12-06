enum SceneEmotion {
  calm,
  inspiring,
  tense,
  joyful,
  sad,
  urgent,
  historical,
}

enum StockMediaType {
  video,
  image,
}

class WordTimestamp {
  const WordTimestamp({
    required this.word,
    required this.startMs,
    required this.endMs,
  });

  final String word;
  final int startMs;
  final int endMs;

  Map<String, dynamic> toJson() => {
        'word': word,
        'startMs': startMs,
        'endMs': endMs,
      };

  factory WordTimestamp.fromJson(Map<String, dynamic> json) => WordTimestamp(
        word: json['word'] as String,
        startMs: json['startMs'] as int,
        endMs: json['endMs'] as int,
      );
}

class StockMediaAsset {
  const StockMediaAsset({
    required this.provider,
    required this.mediaType,
    required this.downloadUrl,
    required this.license,
    required this.attribution,
    this.localPath,
  });

  final String provider;
  final StockMediaType mediaType;
  final String downloadUrl;
  final String license;
  final String attribution;
  final String? localPath;

  StockMediaAsset copyWith({String? localPath}) => StockMediaAsset(
        provider: provider,
        mediaType: mediaType,
        downloadUrl: downloadUrl,
        license: license,
        attribution: attribution,
        localPath: localPath ?? this.localPath,
      );

  Map<String, dynamic> toJson() => {
        'provider': provider,
        'mediaType': mediaType.name,
        'downloadUrl': downloadUrl,
        'license': license,
        'attribution': attribution,
        'localPath': localPath,
      };

  factory StockMediaAsset.fromJson(Map<String, dynamic> json) => StockMediaAsset(
        provider: json['provider'] as String,
        mediaType: StockMediaType.values.firstWhere(
          (e) => e.name == json['mediaType'],
          orElse: () => StockMediaType.image,
        ),
        downloadUrl: json['downloadUrl'] as String,
        license: json['license'] as String,
        attribution: json['attribution'] as String,
        localPath: json['localPath'] as String?,
      );
}

class ScenePlan {
  const ScenePlan({
    required this.index,
    required this.narrationText,
    required this.languageCode,
    required this.emotion,
    required this.locations,
    required this.objects,
    required this.actions,
    required this.visualKeywords,
    required this.sfxCue,
    required this.estimatedDurationMs,
    this.mediaAsset,
    this.audioPath,
    this.actualDurationMs,
    this.wordTimestamps = const [],
  });

  final int index;
  final String narrationText;
  final String languageCode; // 'hi' or 'en'
  final SceneEmotion emotion;
  final List<String> locations;
  final List<String> objects;
  final List<String> actions;
  final List<String> visualKeywords;
  final String? sfxCue;
  final int estimatedDurationMs;
  final StockMediaAsset? mediaAsset;
  final String? audioPath;
  final int? actualDurationMs;
  final List<WordTimestamp> wordTimestamps;

  int get effectiveDurationMs => actualDurationMs ?? estimatedDurationMs;

  ScenePlan copyWith({
    StockMediaAsset? mediaAsset,
    String? audioPath,
    int? actualDurationMs,
    List<WordTimestamp>? wordTimestamps,
  }) {
    return ScenePlan(
      index: index,
      narrationText: narrationText,
      languageCode: languageCode,
      emotion: emotion,
      locations: locations,
      objects: objects,
      actions: actions,
      visualKeywords: visualKeywords,
      sfxCue: sfxCue,
      estimatedDurationMs: estimatedDurationMs,
      mediaAsset: mediaAsset ?? this.mediaAsset,
      audioPath: audioPath ?? this.audioPath,
      actualDurationMs: actualDurationMs ?? this.actualDurationMs,
      wordTimestamps: wordTimestamps ?? this.wordTimestamps,
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'narrationText': narrationText,
        'languageCode': languageCode,
        'emotion': emotion.name,
        'locations': locations,
        'objects': objects,
        'actions': actions,
        'visualKeywords': visualKeywords,
        'sfxCue': sfxCue,
        'estimatedDurationMs': estimatedDurationMs,
        'mediaAsset': mediaAsset?.toJson(),
        'audioPath': audioPath,
        'actualDurationMs': actualDurationMs,
        'wordTimestamps': wordTimestamps.map((w) => w.toJson()).toList(),
      };

  factory ScenePlan.fromJson(Map<String, dynamic> json) => ScenePlan(
        index: json['index'] as int,
        narrationText: json['narrationText'] as String,
        languageCode: json['languageCode'] as String,
        emotion: SceneEmotion.values.firstWhere(
          (e) => e.name == json['emotion'],
          orElse: () => SceneEmotion.calm,
        ),
        locations: List<String>.from(json['locations'] as List),
        objects: List<String>.from(json['objects'] as List),
        actions: List<String>.from(json['actions'] as List),
        visualKeywords: List<String>.from(json['visualKeywords'] as List),
        sfxCue: json['sfxCue'] as String?,
        estimatedDurationMs: json['estimatedDurationMs'] as int,
        mediaAsset: json['mediaAsset'] == null
            ? null
            : StockMediaAsset.fromJson(
                Map<String, dynamic>.from(json['mediaAsset'] as Map),
              ),
        audioPath: json['audioPath'] as String?,
        actualDurationMs: json['actualDurationMs'] as int?,
        wordTimestamps: (json['wordTimestamps'] as List? ?? const [])
            .map((e) => WordTimestamp.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
