import 'package:flutter/material.dart';

import '../services/voice_service.dart';
import '../services/voice_settings_store.dart';

class VoicePickerSheet extends StatefulWidget {
  const VoicePickerSheet({super.key});

  @override
  State<VoicePickerSheet> createState() => _VoicePickerSheetState();
}

class _VoicePickerSheetState extends State<VoicePickerSheet> {
  static List<VoiceOption>? _cached;
  static DateTime? _cachedAt;

  final _settingsStore = VoiceSettingsStore();
  final _voiceService = VoiceService();

  List<VoiceOption> _voices = VoiceService.fallbackDefaults;
  bool _refreshing = true;

  @override
  void initState() {
    super.initState();
    if (_cached != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < const Duration(minutes: 5)) {
      _voices = _cached!;
      _refreshing = false;
      return;
    }
    _load();
  }

  Future<void> _load() async {
    final settings = await _settingsStore.load();
    final voices = await _voiceService
        .fetchAvailableVoices(settings)
        .timeout(
          const Duration(seconds: 6),
          onTimeout: () => VoiceService.fallbackDefaults,
        );
    _cached = voices;
    _cachedAt = DateTime.now();
    if (!mounted) return;
    setState(() {
      _voices = voices;
      _refreshing = false;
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
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Choose Voice',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (_refreshing)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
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
