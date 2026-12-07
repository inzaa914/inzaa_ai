enum CaptionStyleId {
  modernPodcast,
  hormozi,
  minimalWhite,
  cinematic,
  neonGlow,
  karaokeHighlight,
  wordByWord,
  highlightBox,
  typewriter,
  premiumDocumentary,
  viralShorts,
  glassmorphism,
  minimalShadow,
  dynamicPop,
  newsBroadcast, geistTech, royalGold, cyberCyan, crimsonHook, emeraldClean, violetPop, warmEditorial, arcticMedium, solarBold,
}

enum CaptionAnimation {
  none,
  pop,
  karaoke,
  typewriter,
  wordByWord,
  slideUp,
}

enum CaptionPosition {
  bottom,
  center,
  top,
}

class CaptionStylePreset {
  const CaptionStylePreset({
    required this.id,
    required this.name,
    required this.primaryHex,
    required this.highlightHex,
    required this.outlineHex,
    required this.backHex,
    required this.fontSize,
    required this.bold,
    required this.borderStyle,
    required this.outlineWidth,
    required this.shadowDepth,
    required this.animation,
    required this.defaultPosition,
  });

  final CaptionStyleId id;
  final String name;
  final String primaryHex;
  final String highlightHex;
  final String outlineHex;
  final String backHex;
  final int fontSize;
  final bool bold;
  final int borderStyle; // 1 = outline + shadow, 3 = opaque box
  final double outlineWidth;
  final double shadowDepth;
  final CaptionAnimation animation;
  final CaptionPosition defaultPosition;

  static const List<CaptionStylePreset> all = [
    CaptionStylePreset(
      id: CaptionStyleId.modernPodcast,
      name: 'Modern Podcast',
      primaryHex: '#FFFFFF',
      highlightHex: '#FFD54F',
      outlineHex: '#121212',
      backHex: '#99000000',
      fontSize: 60,
      bold: true,
      borderStyle: 1,
      outlineWidth: 3.0,
      shadowDepth: 2.0,
      animation: CaptionAnimation.karaoke,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.hormozi,
      name: 'Hormozi',
      primaryHex: '#FFFFFF',
      highlightHex: '#39FF14',
      outlineHex: '#000000',
      backHex: '#00000000',
      fontSize: 64,
      bold: true,
      borderStyle: 1,
      outlineWidth: 5.0,
      shadowDepth: 3.0,
      animation: CaptionAnimation.pop,
      defaultPosition: CaptionPosition.center,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.minimalWhite,
      name: 'Minimal White',
      primaryHex: '#F7F7F7',
      highlightHex: '#F7F7F7',
      outlineHex: '#202020',
      backHex: '#00000000',
      fontSize: 46,
      bold: false,
      borderStyle: 1,
      outlineWidth: 1.5,
      shadowDepth: 1.0,
      animation: CaptionAnimation.none,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.cinematic,
      name: 'Cinematic',
      primaryHex: '#F4EFE6',
      highlightHex: '#E6C27A',
      outlineHex: '#181818',
      backHex: '#00000000',
      fontSize: 48,
      bold: false,
      borderStyle: 1,
      outlineWidth: 2.0,
      shadowDepth: 2.5,
      animation: CaptionAnimation.slideUp,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.neonGlow,
      name: 'Neon Glow',
      primaryHex: '#E8FFFF',
      highlightHex: '#00F5FF',
      outlineHex: '#0088AA',
      backHex: '#00000000',
      fontSize: 56,
      bold: true,
      borderStyle: 1,
      outlineWidth: 4.0,
      shadowDepth: 0.0,
      animation: CaptionAnimation.pop,
      defaultPosition: CaptionPosition.center,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.karaokeHighlight,
      name: 'Karaoke Highlight',
      primaryHex: '#DCE3EA',
      highlightHex: '#FFCA28',
      outlineHex: '#111111',
      backHex: '#00000000',
      fontSize: 56,
      bold: true,
      borderStyle: 1,
      outlineWidth: 3.5,
      shadowDepth: 1.5,
      animation: CaptionAnimation.karaoke,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.wordByWord,
      name: 'Word-by-Word',
      primaryHex: '#FFFFFF',
      highlightHex: '#FF6E40',
      outlineHex: '#000000',
      backHex: '#00000000',
      fontSize: 66,
      bold: true,
      borderStyle: 1,
      outlineWidth: 4.5,
      shadowDepth: 2.0,
      animation: CaptionAnimation.wordByWord,
      defaultPosition: CaptionPosition.center,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.highlightBox,
      name: 'Highlight Box',
      primaryHex: '#111111',
      highlightHex: '#111111',
      outlineHex: '#FFE066',
      backHex: '#EEFFE066',
      fontSize: 52,
      bold: true,
      borderStyle: 3,
      outlineWidth: 8.0,
      shadowDepth: 0.0,
      animation: CaptionAnimation.none,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.typewriter,
      name: 'Typewriter',
      primaryHex: '#E6F4EA',
      highlightHex: '#81C995',
      outlineHex: '#102016',
      backHex: '#AA0D1510',
      fontSize: 48,
      bold: false,
      borderStyle: 3,
      outlineWidth: 6.0,
      shadowDepth: 0.0,
      animation: CaptionAnimation.typewriter,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.premiumDocumentary,
      name: 'Premium Documentary',
      primaryHex: '#F2F0EB',
      highlightHex: '#D8B46C',
      outlineHex: '#141414',
      backHex: '#88000000',
      fontSize: 48,
      bold: false,
      borderStyle: 1,
      outlineWidth: 2.2,
      shadowDepth: 2.0,
      animation: CaptionAnimation.none,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.viralShorts,
      name: 'Viral Shorts',
      primaryHex: '#FFFFFF',
      highlightHex: '#FF3B6B',
      outlineHex: '#000000',
      backHex: '#00000000',
      fontSize: 62,
      bold: true,
      borderStyle: 1,
      outlineWidth: 5.0,
      shadowDepth: 3.0,
      animation: CaptionAnimation.pop,
      defaultPosition: CaptionPosition.center,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.glassmorphism,
      name: 'Glassmorphism',
      primaryHex: '#FFFFFF',
      highlightHex: '#90CAF9',
      outlineHex: '#33FFFFFF',
      backHex: '#7A1A2230',
      fontSize: 50,
      bold: true,
      borderStyle: 3,
      outlineWidth: 9.0,
      shadowDepth: 0.0,
      animation: CaptionAnimation.slideUp,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.minimalShadow,
      name: 'Minimal Shadow',
      primaryHex: '#FFFFFF',
      highlightHex: '#FFFFFF',
      outlineHex: '#000000',
      backHex: '#00000000',
      fontSize: 48,
      bold: false,
      borderStyle: 1,
      outlineWidth: 0.5,
      shadowDepth: 4.0,
      animation: CaptionAnimation.none,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.dynamicPop,
      name: 'Dynamic Pop',
      primaryHex: '#FFFDE7',
      highlightHex: '#00E676',
      outlineHex: '#121212',
      backHex: '#00000000',
      fontSize: 60,
      bold: true,
      borderStyle: 1,
      outlineWidth: 4.2,
      shadowDepth: 2.5,
      animation: CaptionAnimation.pop,
      defaultPosition: CaptionPosition.center,
    ),
    CaptionStylePreset(
      id: CaptionStyleId.newsBroadcast, geistTech, royalGold, cyberCyan, crimsonHook, emeraldClean, violetPop, warmEditorial, arcticMedium, solarBold,
      name: 'News Broadcast',
      primaryHex: '#FFFFFF',
      highlightHex: '#FFD600',
      outlineHex: '#0D2B52',
      backHex: '#E60D2B52',
      fontSize: 48,
      bold: true,
      borderStyle: 3,
      outlineWidth: 8.0,
      shadowDepth: 0.0,
      animation: CaptionAnimation.none,
      defaultPosition: CaptionPosition.bottom,
    ),
    CaptionStylePreset(id: CaptionStyleId.geistTech, name: 'Geist Tech', primaryHex: '#FFFFFF', highlightHex: '#22D3EE', outlineHex: '#0F172A', backHex: '#00000000', fontSize: 56, bold: true, borderStyle: 1, outlineWidth: 3.0, shadowDepth: 0.0, animation: CaptionAnimation.karaoke, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.royalGold, name: 'Royal Gold', primaryHex: '#FFF8E1', highlightHex: '#F59E0B', outlineHex: '#1C1917', backHex: '#00000000', fontSize: 54, bold: false, borderStyle: 1, outlineWidth: 2.5, shadowDepth: 1.0, animation: CaptionAnimation.karaoke, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.cyberCyan, name: 'Cyber Cyan', primaryHex: '#E0F2FE', highlightHex: '#38BDF8', outlineHex: '#082F49', backHex: '#00000000', fontSize: 60, bold: true, borderStyle: 1, outlineWidth: 3.5, shadowDepth: 0.0, animation: CaptionAnimation.pop, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.crimsonHook, name: 'Crimson Hook', primaryHex: '#FFFFFF', highlightHex: '#EF4444', outlineHex: '#111111', backHex: '#00000000', fontSize: 62, bold: true, borderStyle: 1, outlineWidth: 3.5, shadowDepth: 0.0, animation: CaptionAnimation.pop, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.emeraldClean, name: 'Emerald Clean', primaryHex: '#ECFDF5', highlightHex: '#10B981', outlineHex: '#064E3B', backHex: '#00000000', fontSize: 54, bold: false, borderStyle: 1, outlineWidth: 2.5, shadowDepth: 0.0, animation: CaptionAnimation.slideUp, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.violetPop, name: 'Violet Pop', primaryHex: '#FFFFFF', highlightHex: '#A855F7', outlineHex: '#1E1B4B', backHex: '#00000000', fontSize: 60, bold: true, borderStyle: 1, outlineWidth: 3.0, shadowDepth: 0.0, animation: CaptionAnimation.wordByWord, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.warmEditorial, name: 'Warm Editorial', primaryHex: '#FEF3C7', highlightHex: '#FBBF24', outlineHex: '#111827', backHex: '#00000000', fontSize: 52, bold: false, borderStyle: 1, outlineWidth: 2.0, shadowDepth: 1.0, animation: CaptionAnimation.none, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.arcticMedium, name: 'Arctic Medium', primaryHex: '#F8FAFC', highlightHex: '#60A5FA', outlineHex: '#0F172A', backHex: '#00000000', fontSize: 52, bold: false, borderStyle: 1, outlineWidth: 2.5, shadowDepth: 0.0, animation: CaptionAnimation.karaoke, defaultPosition: CaptionPosition.bottom),
    CaptionStylePreset(id: CaptionStyleId.solarBold, name: 'Solar Bold', primaryHex: '#FFFFFF', highlightHex: '#FB923C', outlineHex: '#111111', backHex: '#00000000', fontSize: 64, bold: true, borderStyle: 1, outlineWidth: 4.0, shadowDepth: 0.0, animation: CaptionAnimation.pop, defaultPosition: CaptionPosition.bottom),
  ];

  static CaptionStylePreset byId(CaptionStyleId id) =>
      all.firstWhere((preset) => preset.id == id, orElse: () => all.first);
}

class CaptionConfig {
  const CaptionConfig({
    this.styleId = CaptionStyleId.modernPodcast,
    this.fontFamily = 'NotoSansDevanagari',
    this.primaryHexOverride,
    this.highlightHexOverride,
    this.position,
  });

  final CaptionStyleId styleId;
  final String fontFamily;
  final String? primaryHexOverride;
  final String? highlightHexOverride;
  final CaptionPosition? position;

  CaptionStylePreset get preset => CaptionStylePreset.byId(styleId);
  String get effectivePrimaryHex => primaryHexOverride ?? preset.primaryHex;
  String get effectiveHighlightHex => highlightHexOverride ?? preset.highlightHex;
  CaptionPosition get effectivePosition => position ?? preset.defaultPosition;

  CaptionConfig copyWith({
    CaptionStyleId? styleId,
    String? fontFamily,
    String? primaryHexOverride,
    String? highlightHexOverride,
    CaptionPosition? position,
  }) {
    return CaptionConfig(
      styleId: styleId ?? this.styleId,
      fontFamily: fontFamily ?? this.fontFamily,
      primaryHexOverride: primaryHexOverride ?? this.primaryHexOverride,
      highlightHexOverride: highlightHexOverride ?? this.highlightHexOverride,
      position: position ?? this.position,
    );
  }

  Map<String, dynamic> toJson() => {
        'styleId': styleId.name,
        'fontFamily': fontFamily,
        'primaryHexOverride': primaryHexOverride,
        'highlightHexOverride': highlightHexOverride,
        'position': position?.name,
      };

  factory CaptionConfig.fromJson(Map<String, dynamic> json) {
    final styleName = json['styleId'] as String?;
    final posName = json['position'] as String?;
    return CaptionConfig(
      styleId: CaptionStyleId.values.firstWhere(
        (e) => e.name == styleName,
        orElse: () => CaptionStyleId.modernPodcast,
      ),
      fontFamily: (json['fontFamily'] as String?) ?? 'NotoSansDevanagari',
      primaryHexOverride: json['primaryHexOverride'] as String?,
      highlightHexOverride: json['highlightHexOverride'] as String?,
      position: posName == null
          ? null
          : CaptionPosition.values.firstWhere(
              (e) => e.name == posName,
              orElse: () => CaptionPosition.bottom,
            ),
    );
  }
}
