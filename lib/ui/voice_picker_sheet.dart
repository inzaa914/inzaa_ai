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
  List<VoiceOption> _voices = VoiceService.fallbackDefaults;
  bool _refreshing = true;
  int _tab = 0;
  @override
  void initState() {
    super.initState();
    if (_cached != null && _cachedAt != null && DateTime.now().difference(_cachedAt!) < const Duration(minutes: 5)) {
      _voices = _cached!; _refreshing = false; return;
    }
    _load();
  }
  Future<void> _load() async {
    final s = await VoiceSettingsStore().load();
    final v = await VoiceService().fetchAvailableVoices(s).timeout(const Duration(seconds: 6), onTimeout: () => VoiceService.fallbackDefaults);
    _cached = v; _cachedAt = DateTime.now();
    if (mounted) setState(() { _voices = v; _refreshing = false; });
  }
  @override
  Widget build(BuildContext context) {
    final std = _voices.where((v) => v.provider == 'default').toList();
    final neu = _voices.where((v) => v.provider != 'default').toList();
    final items = _tab == 0 ? std : neu;
    return SafeArea(child: SizedBox(height: 440, child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: Row(children: [
        const Expanded(child: Text('Choose Voice', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
        if (_refreshing) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
      ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: SegmentedButton<int>(
        segments: [ButtonSegment(value: 0, label: Text('Standard ${std.length}')), ButtonSegment(value: 1, label: Text('Neural ${neu.length}'))],
        selected: {_tab}, onSelectionChanged: (s) => setState(() => _tab = s.first),
      )),
      const SizedBox(height: 8),
      Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 200), child: items.isEmpty
        ? const Center(key: ValueKey('empty'), child: Text('Add Cartesia or ElevenLabs key in Voice API Settings'))
        : ListView.builder(key: ValueKey(_tab), itemCount: items.length, itemBuilder: (_, i) {
            final v = items[i];
            return ListTile(title: Text(v.name), subtitle: Text(v.providerLabel), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.pop(context, v));
          }))),
    ])));
  }
}
