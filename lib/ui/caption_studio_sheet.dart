import 'package:flutter/material.dart';
import '../models/caption_style.dart';

class CaptionStudioSheet extends StatefulWidget {
  const CaptionStudioSheet({super.key, required this.initial});
  final CaptionConfig initial;
  @override
  State<CaptionStudioSheet> createState() => _CaptionStudioSheetState();
}

class _CaptionStudioSheetState extends State<CaptionStudioSheet> {
  late CaptionConfig _c = widget.initial;
  Color _hex(String h) => Color(int.parse(h.replaceFirst('#', '').padLeft(8, 'FF'), radix: 16));
  @override
  Widget build(BuildContext context) => SafeArea(child: SizedBox(height: 560, child: Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: Row(children: [
      Expanded(child: Text('Captions (${CaptionStylePreset.all.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
    ])),
    Expanded(child: ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 16), itemCount: CaptionStylePreset.all.length, itemBuilder: (_, i) {
      final p = CaptionStylePreset.all[i]; final sel = _c.styleId == p.id;
      return GestureDetector(onTap: () => setState(() => _c = _c.copyWith(styleId: p.id)), child: Container(
        margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: sel ? const Color(0xFF111111) : const Color(0xFFE5E7EB), width: sel ? 2 : 1)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Expanded(child: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600))), Text(p.bold ? 'Bold' : 'Medium', style: const TextStyle(fontSize: 12, color: Colors.grey)), if (sel) ...[const SizedBox(width: 6), const Icon(Icons.check_circle, size: 18, color: Color(0xFF111111))]]),
          const SizedBox(height: 8),
          Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12), decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(10)), child: Center(child: Text.rich(TextSpan(style: TextStyle(fontSize: (p.fontSize * 0.34).clamp(15, 22), fontWeight: p.bold ? FontWeight.w800 : FontWeight.w500), children: [
            TextSpan(text: 'समुद्र के ', style: TextStyle(color: _hex(p.primaryHex))),
            TextSpan(text: 'रहस्य', style: TextStyle(color: _hex(p.highlightHex))),
          ])))),
        ]),
      ));
    })),
    Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 14), child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => Navigator.pop(context, _c), child: const Text('Apply')))),
  ])));
}
