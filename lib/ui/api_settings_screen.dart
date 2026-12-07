import 'package:flutter/services.dart';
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
  bool _testingCartesia = false;
  bool _testingEleven = false;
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
    if (current.cartesiaApiKey.isNotEmpty) await _testCartesia();
    if (current.elevenLabsApiKey.isNotEmpty) await _testElevenLabs();
  }

  Future<void> _persist() async {
    await _store.save(
      VoiceSettings(
        cartesiaApiKey: _cartesiaController.text,
        elevenLabsApiKey: _elevenLabsController.text,
        preferredProvider: _preferred,
      ),
    );
  }

  Future<void> _saveProvider(String label) async {
    await _persist();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label API key saved')),
    );
  }

  Future<void> _testCartesia() async {
    final key = _cartesiaController.text.trim();
    if (key.isEmpty) {
      setState(() => _cartesiaConnected = false);
      return;
    }
    setState(() => _testingCartesia = true);
    final voices = await _voiceService.fetchAvailableVoices(
      VoiceSettings(
        cartesiaApiKey: key,
        elevenLabsApiKey: '',
        preferredProvider: VoiceProvider.cartesia,
      ),
    );
    if (!mounted) return;
    setState(() {
      _cartesiaConnected = voices.any((v) => v.provider == 'cartesia');
      _testingCartesia = false;
    });
  }

  Future<void> _testElevenLabs() async {
    final key = _elevenLabsController.text.trim();
    if (key.isEmpty) {
      setState(() => _elevenConnected = false);
      return;
    }
    setState(() => _testingEleven = true);
    final voices = await _voiceService.fetchAvailableVoices(
      VoiceSettings(
        cartesiaApiKey: '',
        elevenLabsApiKey: key,
        preferredProvider: VoiceProvider.elevenLabs,
      ),
    );
    if (!mounted) return;
    setState(() {
      _elevenConnected = voices.any((v) => v.provider == 'elevenlabs');
      _testingEleven = false;
    });
  }

  Widget? _statusIcon(bool? ok) {
    if (ok == null) return null;
    return Icon(
      ok ? Icons.check_circle : Icons.error_outline,
      color: ok ? Colors.green : Colors.red,
    );
  }

  Widget _providerCard({
    required String title,
    required TextEditingController controller,
    required bool? connected,
    required bool testing,
    required VoidCallback onSave,
    required VoidCallback onTest,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: controller,
              obscureText: true,
              decoration: InputDecoration(
                labelText: '$title API Key',
                border: const OutlineInputBorder(),
                suffixIcon: _statusIcon(connected),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: onSave,
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: testing ? null : onTest,
                    child: Text(testing ? 'Testing...' : 'Test'),
                  ),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: () {
                final u = title == 'Cartesia' ? 'https://play.cartesia.ai/keys' : 'https://elevenlabs.io/docs/overview/administration/workspaces/api-keys';
                Clipboard.setData(ClipboardData(text: u));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied $u')));
              },
              icon: const Icon(Icons.key, size: 16),
              label: const Text('Get API Key'),
            ),
          ],
        ),
      ),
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
                _providerCard(
                  title: 'Cartesia',
                  controller: _cartesiaController,
                  connected: _cartesiaConnected,
                  testing: _testingCartesia,
                  onSave: () => _saveProvider('Cartesia'),
                  onTest: _testCartesia,
                ),
                const SizedBox(height: 14),
                _providerCard(
                  title: 'ElevenLabs',
                  controller: _elevenLabsController,
                  connected: _elevenConnected,
                  testing: _testingEleven,
                  onSave: () => _saveProvider('ElevenLabs'),
                  onTest: _testElevenLabs,
                ),
                const SizedBox(height: 18),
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
                  onSelectionChanged: (set) async {
                    setState(() => _preferred = set.first);
                    await _persist();
                  },
                ),
              ],
            ),
    );
  }
}
