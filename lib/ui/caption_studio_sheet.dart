import 'package:flutter/material.dart';

import '../models/caption_style.dart';

class CaptionStudioSheet extends StatefulWidget {
  const CaptionStudioSheet({super.key, required this.initial});

  final CaptionConfig initial;

  @override
  State<CaptionStudioSheet> createState() => _CaptionStudioSheetState();
}

class _CaptionStudioSheetState extends State<CaptionStudioSheet> {
  late CaptionConfig _config;

  static const _fonts = [
    'NotoSansDevanagari',
    'sans-serif',
    'serif',
    'monospace',
  ];

  static const _swatches = [
    '#FFFFFF',
    '#FFD54F',
    '#39FF14',
    '#00F5FF',
    '#FF6E40',
  ];

  @override
  void initState() {
    super.initState();
    _config = widget.initial;
  }

  Color _parseColor(String hex) {
    final clean = hex.replaceFirst('#', '');
    if (clean.length == 6) return Color(int.parse('FF$clean', radix: 16));
    if (clean.length == 8) return Color(int.parse(clean, radix: 16));
    return Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    final preset = _config.preset;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 110,
              decoration: BoxDecoration(
                color: const Color(0xFF161C22),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: switch (_config.effectivePosition) {
                CaptionPosition.top => Alignment.topCenter,
                CaptionPosition.center => Alignment.center,
                CaptionPosition.bottom => Alignment.bottomCenter,
              },
              padding: const EdgeInsets.all(12),
              child: RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: TextStyle(
                    fontFamily: _config.fontFamily,
                    fontSize: 20,
                    fontWeight: preset.bold ? FontWeight.bold : FontWeight.w400,
                    color: _parseColor(_config.effectivePrimaryHex),
                  ),
                  children: [
                    const TextSpan(text: 'हर सुबह '),
                    TextSpan(
                      text: 'नई शुरुआत',
                      style: TextStyle(
                        color: _parseColor(_config.effectiveHighlightHex),
                      ),
                    ),
                    const TextSpan(text: ' होती है'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: CaptionStylePreset.all.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final item = CaptionStylePreset.all[idx];
                  return ChoiceChip(
                    label: Text(item.name),
                    selected: _config.styleId == item.id,
                    onSelected: (_) => setState(
                      () => _config = _config.copyWith(styleId: item.id),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _config.fontFamily,
              decoration: const InputDecoration(
                labelText: 'Font',
                border: OutlineInputBorder(),
              ),
              items: _fonts
                  .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                  .toList(),
              onChanged: (f) {
                if (f != null) {
                  setState(() => _config = _config.copyWith(fontFamily: f));
                }
              },
            ),
            const SizedBox(height: 12),
            SegmentedButton<CaptionPosition>(
              segments: const [
                ButtonSegment(value: CaptionPosition.top, label: Text('Top')),
                ButtonSegment(value: CaptionPosition.center, label: Text('Center')),
                ButtonSegment(value: CaptionPosition.bottom, label: Text('Bottom')),
              ],
              selected: {_config.effectivePosition},
              onSelectionChanged: (s) =>
                  setState(() => _config = _config.copyWith(position: s.first)),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: _swatches.map((hex) {
                return GestureDetector(
                  onTap: () => setState(
                    () => _config = _config.copyWith(highlightHexOverride: hex),
                  ),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: _parseColor(hex),
                    child: _config.effectiveHighlightHex == hex
                        ? const Icon(Icons.check, size: 16, color: Colors.black)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_config),
              child: const Text('Apply Caption Style'),
            ),
          ],
        ),
      ),
    );
  }
}
