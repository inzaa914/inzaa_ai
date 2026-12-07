import '../models/scene_plan.dart';
import '../models/video_format.dart';

class ScriptAnalysisResult {
  const ScriptAnalysisResult({
    required this.wordCount,
    required this.chunkCount,
    required this.dominantLanguage,
    required this.scenes,
  });

  final int wordCount;
  final int chunkCount;
  final String dominantLanguage;
  final List<ScenePlan> scenes;
}

class ScriptIntelligenceEngine {
  static const int maxWords = 6000;
  static const int chunkWordTarget = 450;

  static int countWords(String script) {
    final trimmed = script.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  }

  static String detectLanguage(String text) {
    var devanagari = 0;
    var latin = 0;
    for (final rune in text.runes) {
      if (rune >= 0x0900 && rune <= 0x097F) {
        devanagari++;
      } else if ((rune >= 0x41 && rune <= 0x5A) || (rune >= 0x61 && rune <= 0x7A)) {
        latin++;
      }
    }
    if (devanagari > 0 && devanagari >= latin ~/ 3) {
      return 'hi';
    }
    final lower = text.toLowerCase();
    const hinglishMarkers = {
      'hai',
      'hain',
      'nahi',
      'kaise',
      'kyunki',
      'lekin',
      'aur',
      'mein',
      'samay',
      'kahani',
      'zindagi',
      'duniya',
    };
    final tokens = lower.split(RegExp(r'[^a-z]+'));
    var hits = 0;
    for (final token in tokens) {
      if (hinglishMarkers.contains(token)) hits++;
    }
    return hits >= 3 ? 'hi' : 'en';
  }

  ScriptAnalysisResult analyze({
    required String rawScript,
    required VideoFormat format,
    void Function(int completedChunks, int totalChunks)? onChunkProgress,
  }) {
    final words = rawScript
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    if (words.isEmpty) {
      throw ArgumentError('Script cannot be empty.');
    }

    final cappedWords =
        words.length > maxWords ? words.sublist(0, maxWords) : words;
    final normalized = cappedWords.join(' ');
    final dominantLanguage = detectLanguage(normalized);

    final chunks = _splitIntoChunks(normalized, chunkWordTarget);
    final scenes = <ScenePlan>[];

    var carryLocations = <String>[];
    var carryObjects = <String>[];
    var carryEmotion = SceneEmotion.calm;

    final targetWordsPerScene =
        format == VideoFormat.shortVertical ? 11 : 12;

    for (var chunkIdx = 0; chunkIdx < chunks.length; chunkIdx++) {
      final sentences = _splitSentences(chunks[chunkIdx]);
      final groupedUnits = _groupSentences(sentences, targetWordsPerScene);

      for (final unit in groupedUnits) {
        final lang = detectLanguage(unit);
        final emotion = _detectEmotion(unit, fallback: carryEmotion);
        final locations = _extractLexicon(unit, _locationLexicon);
        final objects = _extractLexicon(unit, _objectLexicon);
        final actions = _extractLexicon(unit, _actionLexicon);

        final effectiveLocations =
            locations.isNotEmpty ? locations : carryLocations.take(1).toList();
        final effectiveObjects =
            objects.isNotEmpty ? objects : carryObjects.take(1).toList();

        final visualKeywords = _buildVisualKeywords(
          locations: effectiveLocations,
          objects: effectiveObjects,
          actions: actions,
          emotion: emotion,
          rawText: unit,
        );

        const angles = ['aerial view', 'wide shot', 'close up', 'cinematic']; visualKeywords.insert(0, '${visualKeywords.first} ${angles[scenes.length % angles.length]}'); final sfxCue = _detectSfx(unit);
        final unitWords = countWords(unit);
        final wordsPerSecond = lang == 'hi' ? 2.3 : 2.5;
        final estimatedMs =
            ((unitWords / wordsPerSecond) * 1000).round().clamp(2500, 22000);

        scenes.add(
          ScenePlan(
            index: scenes.length,
            narrationText: unit,
            languageCode: lang,
            emotion: emotion,
            locations: effectiveLocations,
            objects: effectiveObjects,
            actions: actions,
            visualKeywords: visualKeywords,
            sfxCue: sfxCue,
            estimatedDurationMs: estimatedMs,
          ),
        );

        if (locations.isNotEmpty) carryLocations = locations;
        if (objects.isNotEmpty) carryObjects = objects;
        carryEmotion = emotion;
      }

      onChunkProgress?.call(chunkIdx + 1, chunks.length);
    }

    return ScriptAnalysisResult(
      wordCount: cappedWords.length,
      chunkCount: chunks.length,
      dominantLanguage: dominantLanguage,
      scenes: scenes,
    );
  }

  List<String> _splitIntoChunks(String text, int wordsPerChunk) {
    final sentences = _splitSentences(text);
    final chunks = <String>[];
    final buffer = <String>[];
    var runningWords = 0;

    for (final sentence in sentences) {
      final w = countWords(sentence);
      if (buffer.isNotEmpty && runningWords + w > wordsPerChunk) {
        chunks.add(buffer.join(' '));
        buffer.clear();
        runningWords = 0;
      }
      buffer.add(sentence);
      runningWords += w;
    }
    if (buffer.isNotEmpty) {
      chunks.add(buffer.join(' '));
    }
    return chunks;
  }

  List<String> _splitSentences(String text) {
    return text
        .split(RegExp(r'(?<=[.!?।,])\s+|\n+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  List<String> _groupSentences(List<String> sentences, int targetWords) {
    final result = <String>[];
    final current = <String>[];
    var words = 0;

    for (final sentence in sentences) {
      final count = countWords(sentence);
      if (current.isNotEmpty && words + count > targetWords) {
        result.add(current.join(' '));
        current.clear();
        words = 0;
      }
      current.add(sentence);
      words += count;
      if (words >= targetWords) {
        result.add(current.join(' '));
        current.clear();
        words = 0;
      }
    }
    if (current.isNotEmpty) {
      result.add(current.join(' '));
    }
    return result;
  }

  SceneEmotion _detectEmotion(String text, {required SceneEmotion fallback}) {
    final lower = text.toLowerCase();
    for (final entry in _emotionLexicon.entries) {
      for (final term in entry.value) {
        if (lower.contains(term)) return entry.key;
      }
    }
    return fallback;
  }

  List<String> _extractLexicon(String text, Map<String, String> lexicon) {
    final lower = text.toLowerCase();
    final matched = <String>{};
    for (final entry in lexicon.entries) {
      if (lower.contains(entry.key)) {
        matched.add(entry.value);
      }
    }
    return matched.toList();
  }

  String? _detectSfx(String text) {
    final lower = text.toLowerCase();
    for (final entry in _sfxLexicon.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return null;
  }

  List<String> _buildVisualKeywords({
    required List<String> locations,
    required List<String> objects,
    required List<String> actions,
    required SceneEmotion emotion,
    required String rawText,
  }) {
    final keywords = <String>[];
    if (locations.isNotEmpty && actions.isNotEmpty) {
      keywords.add('${locations.first} ${actions.first}');
    }
    if (locations.isNotEmpty) {
      keywords.add(locations.first);
    }
    if (objects.isNotEmpty) {
      keywords.add(objects.first);
    }
    if (actions.isNotEmpty) {
      keywords.add(actions.first);
    }

    final latinFallback = rawText
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 4 && !_englishStopwords.contains(w))
        .take(2)
        .join(' ');
    if (latinFallback.isNotEmpty) {
      keywords.add(latinFallback);
    }

    keywords.add(_emotionVisualFallback[emotion]!);
    return keywords.toSet().toList();
  }

  static const Map<SceneEmotion, List<String>> _emotionLexicon = {
    SceneEmotion.urgent: ['तुरंत', 'खतरा', 'चेतावनी', 'urgent', 'warning', 'crisis', 'now'],
    SceneEmotion.tense: ['डर', 'अंधेरा', 'तनाव', 'रहस्य', 'fear', 'dark', 'mystery', 'shadow'],
    SceneEmotion.sad: ['आंसू', 'अकेला', 'दर्द', 'हार', 'tears', 'alone', 'loss', 'grief'],
    SceneEmotion.joyful: ['खुशी', 'जश्न', 'मुस्कान', 'जीत', 'happy', 'celebrate', 'smile', 'victory'],
    SceneEmotion.inspiring: ['सपना', 'मेहनत', 'सफलता', 'हिम्मत', 'dream', 'rise', 'focus', 'build'],
    SceneEmotion.historical: ['इतिहास', 'सदी', 'साम्राज्य', 'प्राचीन', 'history', 'ancient', 'century', 'empire'],
    SceneEmotion.calm: ['शांति', 'सुबह', 'सुकून', 'प्रकृति', 'calm', 'morning', 'peace', 'quiet'],
  };

  static const Map<String, String> _locationLexicon = {
    'शहर': 'city skyline',
    'गांव': 'rural village',
    'जंगल': 'forest trees',
    'पहाड़': 'mountain landscape',
    'समुद्र': 'underwater ocean','अंडरवॉटर': 'underwater ocean','धारा': 'ocean current','वैज्ञानिक': 'science laboratory','दुनिया': 'deep sea mystery','गहराई': 'deep ocean water','खारा': 'ocean current','खाड़ी': 'ocean coastline','नज़ारा': 'coral reef','सोचो': 'ocean horizon',
    'नदी': 'flowing river',
    'मंदिर': 'indian temple',
    'बाजार': 'street market',
    'ऑफिस': 'modern office',
    'अंतरिक्ष': 'outer space',
    'बारिश': 'rainy street',
    'city': 'city skyline',
    'village': 'rural village',
    'forest': 'forest trees',
    'mountain': 'mountain landscape',
    'ocean': 'ocean waves',
    'river': 'flowing river',
    'office': 'modern office',
    'space': 'outer space',
    'street': 'urban street',
  };

  static const Map<String, String> _objectLexicon = {
    'वक़्त': 'clock timelapse', 'कर्ज़': 'bills calculator', 'कमाई': 'counting cash',
    'बचत': 'coins jar', 'तनाव': 'rain window night', 'थकान': 'tired person desk',
    'नींद': 'bedroom night lamp', 'आदत': 'morning routine coffee', 'लक्ष्य': 'mountain sunrise',
    'मेहनत': 'working late laptop', 'धोखा': 'shadow silhouette', 'भीड़': 'crowded street',
    'अकेला': 'lone person walking', 'फैसला': 'crossroads road', 'नौकरी': 'office desk',
    'व्यापार': 'business handshake', 'मोबाइल': 'scrolling smartphone', 'इंटरनेट': 'data network',
    'आसमान': 'night sky stars', 'सितारे': 'starry night sky', 'तारे': 'starry night sky',
    'आकाशगंगा': 'milky way galaxy', 'ब्रह्मांड': 'deep space nebula', 'ग्रह': 'planet space',
    'पृथ्वी': 'planet earth space', 'अंतरिक्ष': 'outer space stars', 'सूरज': 'sunlight sky',
    'चांद': 'full moon night', 'बादल': 'clouds sky', 'पहाड़': 'mountain peak',
    'आग': 'fire flames', 'समुद्र': 'ocean waves', 'नदी': 'flowing river',
    'जंगल': 'dense forest', 'पेड़': 'green trees', 'बारिश': 'rain drops',
    'तूफान': 'lightning storm', 'बर्फ': 'snow winter', 'रेगिस्तान': 'sand desert',
    'ज्वालामुखी': 'volcano lava', 'झरना': 'waterfall nature', 'जानवर': 'wildlife animals',
    'पक्षी': 'birds flying', 'मछली': 'underwater fish', 'शेर': 'lion wildlife',
    'सांप': 'snake closeup', 'इंसान': 'person silhouette', 'दिमाग': 'brain neural',
    'दिल': 'heartbeat pulse', 'आंख': 'human eye', 'भीड़': 'city crowd',
    'शहर': 'city skyline', 'सड़क': 'highway road', 'इमारत': 'tall skyscraper',
    'मंदिर': 'ancient temple', 'महल': 'historic palace', 'युद्ध': 'ancient battle',
    'जहाज': 'ocean ship', 'हवाई': 'airplane sky', 'रोबोट': 'futuristic robot',
    'सोना': 'gold bars', 'दुनिया': 'earth globe', 'इतिहास': 'ancient ruins',
    'फोन': 'smartphone',
    'मोबाइल': 'smartphone',
    'लैपटॉप': 'laptop computer',
    'किताब': 'open book',
    'ट्रेन': 'moving train',
    'कार': 'car driving',
    'घड़ी': 'clock time',
    'पैसा': 'currency notes',
    'phone': 'smartphone',
    'laptop': 'laptop computer',
    'book': 'open book',
    'train': 'moving train',
    'clock': 'clock time',
    'rocket': 'rocket launch',
  };

  static const Map<String, String> _actionLexicon = {
    'दौड़': 'running',
    'चल': 'walking',
    'लिख': 'writing',
    'काम': 'working',
    'सोच': 'thinking',
    'उड़': 'flying',
    'पढ़': 'reading',
    'running': 'running',
    'walking': 'walking',
    'typing': 'typing keyboard',
    'working': 'working',
    'flying': 'flying',
    'reading': 'reading',
  };

  static const Map<String, String> _sfxLexicon = {
    'बारिश': 'rain',
    'rain': 'rain',
    'भीड़': 'crowd',
    'बाजार': 'crowd',
    'crowd': 'crowd',
    'हवा': 'wind',
    'तूफान': 'wind',
    'wind': 'wind',
    'समुद्र': 'waves',
    'लहर': 'waves',
    'waves': 'waves',
    'कदम': 'footsteps',
    'footsteps': 'footsteps',
    'टाइप': 'typing',
    'typing': 'typing',
    'दिल': 'heartbeat',
    'heartbeat': 'heartbeat',
    'घंटी': 'bell',
    'bell': 'bell',
  };

  static const Map<SceneEmotion, String> _emotionVisualFallback = {
    SceneEmotion.calm: 'sunrise nature',
    SceneEmotion.inspiring: 'mountain sunrise',
    SceneEmotion.tense: 'night city fog',
    SceneEmotion.joyful: 'golden hour celebration',
    SceneEmotion.sad: 'rain window',
    SceneEmotion.urgent: 'fast city traffic',
    SceneEmotion.historical: 'ancient architecture',
  };

  static const Set<String> _englishStopwords = {
    'this',
    'that',
    'with',
    'from',
    'into',
    'your',
    'about',
    'when',
    'they',
    'them',
    'have',
    'will',
    'would',
    'there',
    'their',
    'what',
    'which',
  };
}
