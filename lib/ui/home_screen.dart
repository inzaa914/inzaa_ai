import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/script_intelligence_engine.dart';
import '../models/caption_style.dart';
import '../models/generation_stage.dart';
import '../models/video_format.dart';
import '../services/video_pipeline.dart';
import '../services/voice_service.dart';
import 'api_settings_screen.dart';
import 'caption_studio_sheet.dart';
import 'result_preview_screen.dart';
import 'voice_picker_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  @override
  State<HomeScreen> createState() => _HomeScreenState();

}
class _HomeScreenState extends State<HomeScreen> {
  static const _kCaptionConfigKey = 'inzaa_caption_config_v1';

  final _scriptController = TextEditingController();
  final _pipeline = VideoPipeline();

  bool _captionsEnabled = true;
  bool _backgroundMusicEnabled = true;
  VideoFormat _format = VideoFormat.shortVertical;
  CaptionConfig _captionConfig = const CaptionConfig();

  int _wordCount = 0;
  bool _isGenerating = false;
  GenerationProgress? _progress;

  @override
  void initState() {
    super.initState();
    _loadCaptionConfig();
  }

  @override
  void dispose() {
    _scriptController.dispose();
    super.dispose();
  }

  Future<void> _loadCaptionConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCaptionConfigKey);
    if (raw == null) return;
    try {
      setState(() {
        _captionConfig = CaptionConfig.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      });
    } catch (_) {}
  }

  Future<void> _saveCaptionConfig(CaptionConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCaptionConfigKey, jsonEncode(config.toJson()));
    setState(() => _captionConfig = config);
  }

  void _onScriptChanged(String value) {
    final words = value
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    if (words.length > ScriptIntelligenceEngine.maxWords) {
      final trimmed = words.take(ScriptIntelligenceEngine.maxWords).join(' ');
      _scriptController.value = TextEditingValue(
        text: trimmed,
        selection: TextSelection.collapsed(offset: trimmed.length),
      );
      setState(() => _wordCount = ScriptIntelligenceEngine.maxWords);
      return;
    }
    setState(() => _wordCount = words.length);
  }

  Future<void> _openCaptionStudio() async {
    final updated = await showModalBottomSheet<CaptionConfig>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CaptionStudioSheet(initial: _captionConfig),
    );
    if (updated != null) {
      await _saveCaptionConfig(updated);
    }
  }

  Future<void> _openApiSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ApiSettingsScreen()),
    );
  }

  Future<void> _generate() async {
    final script = _scriptController.text.trim();
    if (script.isEmpty || _isGenerating) return;

    final selectedVoice = await showModalBottomSheet<VoiceOption>(
      context: context,
      builder: (_) => const VoicePickerSheet(),
    );
    if (selectedVoice == null || !mounted) return;

    setState(() {
      _isGenerating = true;
      _progress = const GenerationProgress(
        stage: GenerationStage.scriptAnalysis,
        completedUnits: 0,
        totalUnits: 1,
        detail: 'Starting pipeline...',
      );
    });

    try {
      final result = await _pipeline.run(
        script: script,
        format: _format,
        captionsEnabled: _captionsEnabled,
        captionConfig: _captionConfig,
        backgroundMusicEnabled: _backgroundMusicEnabled,
        selectedVoice: selectedVoice,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );

      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ResultPreviewScreen(result: result),
        ),
      );
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Paused safely (progress preserved): $err'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('INZAA AI'),
        actions: [
          PopupMenuButton<String>(
            enabled: !_isGenerating,
            onSelected: (value) {
              if (value == 'api') _openApiSettings();
              if (value == 'theme') widget.onToggleTheme();
              if (value == 'terms') showDialog<void>(context: context, builder: (_) => AlertDialog(title: const Text('Terms & Conditions'), content: const Text('Videos render on your device. Optional Cartesia/ElevenLabs keys stay in local secure storage. You are responsible for your script rights and third-party media licenses.'), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]));
              if (value == 'dev') showDialog<void>(context: context, builder: (_) => AlertDialog(title: const Text('Developer Info'), content: const Text('App: INZAA AI\nDeveloper: Add your name\nContact: Add your email'), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]));
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'api',
                child: Text('Voice API Settings'),
              ),
              PopupMenuItem(
                value: 'theme',
                child: Text(widget.isDarkMode ? 'Light Theme' : 'Dark Theme'),
              ),
              const PopupMenuItem(value: 'terms', child: Text('Terms & Conditions')),
              const PopupMenuItem(value: 'dev', child: Text('Developer Info')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: TextField(
                  controller: _scriptController,
                  enabled: !_isGenerating,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  onChanged: _onScriptChanged,
                  decoration: InputDecoration(
                    hintText: 'Paste Hindi or English script (max 6,000 words)...',
                    filled: true,
                    fillColor: cs.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '$_wordCount / ${ScriptIntelligenceEngine.maxWords} words',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 6),
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      dense: true,
                      title: const Text('Captions'),
                      subtitle: Text(_captionConfig.preset.name),
                      value: _captionsEnabled,
                      onChanged: _isGenerating
                          ? null
                          : (v) => setState(() => _captionsEnabled = v),
                      secondary: IconButton(
                        icon: const Icon(Icons.tune),
                        onPressed: _isGenerating ? null : _openCaptionStudio,
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      dense: true,
                      title: const Text('Background Music'),
                      value: _backgroundMusicEnabled,
                      onChanged: _isGenerating
                          ? null
                          : (v) => setState(() => _backgroundMusicEnabled = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text('SHORT VIDEO (9:16)', maxLines: 1))),
                      selected: _format == VideoFormat.shortVertical,
                      onSelected: _isGenerating
                          ? null
                          : (_) => setState(
                                () => _format = VideoFormat.shortVertical,
                              ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      label: const Center(child: Text('LONG VIDEO (16:9)')),
                      selected: _format == VideoFormat.longHorizontal,
                      onSelected: _isGenerating
                          ? null
                          : (_) => setState(
                                () => _format = VideoFormat.longHorizontal,
                              ),
                    ),
                  ),
                ],
              ),
              if (_progress != null && _isGenerating) ...[
                _buildProgressCard(_progress!),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: (_isGenerating || _wordCount == 0) ? null : _generate,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(_isGenerating ? 'GENERATING...' : 'GENERATE VIDEO'),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget _buildProgressCard(GenerationProgress p) {
    final active = switch (p.stage) {
      GenerationStage.scriptAnalysis => 0,
      GenerationStage.sceneCreation => 0,
      GenerationStage.voiceGeneration => 1,
      GenerationStage.captionGeneration => 1,
      GenerationStage.videoDownloads => 2,
      _ => 3,
    };
    const steps = ['Analyze Script & Scenes', 'Generate Voiceover Audio', 'Download Visual Clips', 'Rendering'];
    final pct = (p.overallFraction * 100).round().clamp(0, 100);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFE8F8F0), borderRadius: BorderRadius.circular(999)), child: const Text('Runs safely in background', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0E7C52)))),
        const SizedBox(height: 10),
        Text('$pct% completed', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: p.overallFraction),
        const SizedBox(height: 6),
        Text(p.detail, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        for (var i = 0; i < steps.length; i++) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
          if (i < active) const Icon(Icons.check_circle, size: 18, color: Color(0xFF10B981))
          else if (i == active) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else const Icon(Icons.radio_button_unchecked, size: 18, color: Colors.grey),
          const SizedBox(width: 10),
          Text(steps[i], style: TextStyle(fontWeight: i == active ? FontWeight.w600 : FontWeight.w400)),
        ])),
      ]),
    );
  }
}
