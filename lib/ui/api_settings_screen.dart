import 'package:flutter/material.dart';

import '../services/voice_settings_store.dart';

/// Contains strictly two user-configurable API options:
/// Cartesia API Key and ElevenLabs API Key, plus preferred provider selection.
/// Stock media APIs are never exposed here.
class ApiSettingsScreen extends StatefulWidget {
  const ApiSettingsScreen({super.key});

  @override
  State<ApiSettingsScreen> createState() => _ApiSettingsScreenState();
}

class _ApiSettingsScreenState extends State<ApiSettingsScreen> {
  final _store = VoiceSettingsStore();
  final _cartesiaController = TextEditingController();
  final _elevenLabsController = TextEditingController();

  VoiceProvider _preferred = VoiceProvider.cartesia;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cartesiaController.dispose();
    _elevenLabsController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final current = await _store.load();
    if (!mounted) return;
    setState(() {
      _cartesiaController.text = current.cartesiaApiKey;
      _elevenLabsController.text = current.elevenLabsApiKey;
      _preferred = current.preferredProvider;
      _loading = false;
    });
  }

  Future<void> _save() async {
    await _store.save(
      VoiceSettings(
        cartesiaApiKey: _cartesiaController.text,
        elevenLabsApiKey: _elevenLabsController.text,
        preferredProvider: _preferred,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Voice API Settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _cartesiaController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Cartesia API Key',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _elevenLabsController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'ElevenLabs API Key',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                SegmentedButton<VoiceProvider>(
                  segments: const [
                    ButtonSegment(
                      value: VoiceProvider.cartesia,
                      label: Text('Cartesia'),
                    ),
                    ButtonSegment(
                      value: VoiceProvider.elevenLabs,
                      label: Text('ElevenLabs'),
                    ),
                  ],
                  selected: {_preferred},
                  onSelectionChanged: (set) =>
                      setState(() => _preferred = set.first),
                ),
                const SizedBox(height: 12),
                Text(
                  'If free quota runs out or keys are blank, INZAA AI falls back '
                  'to free local Android TTS automatically.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _save,
                  child: const Text('Save'),
                ),
              ],
            ),
    );
  }
}
