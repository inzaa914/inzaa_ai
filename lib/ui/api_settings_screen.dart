import 'package:flutter/material.dart';

import '../services/voice_service.dart';
import '../services/voice_settings_store.dart';

class ApiSettingsScreen extends StatefulWidget {
  const ApiSettingsScreen({super.key});

  @override
  State<ApiSettingsScreen> createState() => _ApiSettingsScreenState();
}

class _ApiSettingsScreenState extends State<ApiSettingsScreen> {
  final _store = VoiceSettingsStore();
  final _voiceService = VoiceService();
  final _cartesiaController = TextEditingController();
  final _elevenLabsController = TextEditingController();

  VoiceProvider _preferred = VoiceProvider.cartesia;
  bool _loading = true;
  bool _testing = false;
  bool? _cartesiaConnected;
  bool? _elevenConnected;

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
    if (current.cartesiaApiKey.isNotEmpty ||
        current.elevenLabsApiKey.isNotEmpty) {
      await _testConnections();
    }
  }

  Future<void> _testConnections() async {
    setState(() => _testing = true);
    final cartesiaKey = _cartesiaController.text.trim();
    final elevenKey = _elevenLabsController.text.trim();

    final voices = await _voiceService.fetchAvailableVoices(
      VoiceSettings(
        cartesiaApiKey: cartesiaKey,
        elevenLabsApiKey: elevenKey,
        preferredProvider: _preferred,
      ),
    );

    if (!mounted) return;
    setState(() {
      _cartesiaConnected = cartesiaKey.isEmpty
          ? null
          : voices.any((v) => v.provider == 'cartesia');
      _elevenConnected = elevenKey.isEmpty
          ? null
          : voices.any((v) => v.provider == 'elevenlabs');
      _testing = false;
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

  Widget? _statusIcon(bool? ok) {
    if (ok == null) return null;
    return Icon(
      ok ? Icons.check_circle : Icons.error_outline,
      color: ok ? Colors.green : Colors.red,
    );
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
                  decoration: InputDecoration(
                    labelText: 'Cartesia API Key',
                    border: const OutlineInputBorder(),
                    suffixIcon: _statusIcon(_cartesiaConnected),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _elevenLabsController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'ElevenLabs API Key',
                    border: const OutlineInputBorder(),
                    suffixIcon: _statusIcon(_elevenConnected),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _testing ? null : _testConnections,
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.verified_outlined),
                  label: Text(_testing ? 'Testing...' : 'Test API Connections'),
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
