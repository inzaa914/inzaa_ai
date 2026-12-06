import 'package:flutter/material.dart';

import '../services/voice_service.dart';
import '../services/voice_settings_store.dart';

class VoicePickerSheet extends StatefulWidget {
  const VoicePickerSheet({super.key});

  @override
  State<VoicePickerSheet> createState() => _VoicePickerSheetState();
}

class _VoicePickerSheetState extends State<VoicePickerSheet> {
  final _settingsStore = VoiceSettingsStore();
  final _voiceService = VoiceService();

  List<VoiceOption> _voices = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await _settingsStore.load();
    final voices = await _voiceService.fetchAvailableVoices(settings);
    if (!mounted) return;
    setState(() {
      _voices = voices;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Choose Voice',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      itemCount: _voices.length,
                      itemBuilder: (_, idx) {
                        final voice = _voices[idx];
                        return ListTile(
                          leading: const Icon(Icons.record_voice_over_outlined),
                          title: Text(voice.name),
                          subtitle: Text(voice.providerLabel),
                          onTap: () => Navigator.of(context).pop(voice),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
