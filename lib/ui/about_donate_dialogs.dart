import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> _copy(BuildContext c, String label, String v) async {
  await Clipboard.setData(ClipboardData(text: v));
  if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('$label copied')));
}

Widget _copyRow(BuildContext c, String label, String v) => Row(children: [
  Expanded(child: Text('$label: $v')),
  IconButton(icon: const Icon(Icons.copy, size: 18), onPressed: () => _copy(c, label, v), visualDensity: VisualDensity.compact),
]);

void showDeveloperDialog(BuildContext context) {
  const tg = 'https://t.me/Inzaa914';
  showDialog<void>(context: context, builder: (c) => AlertDialog(
    title: const Text('Developer Info'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('App: INZAA AI\nDeveloper: Injimamul Haque'),
      _copyRow(c, 'Telegram', tg),
      const Text('\nHelp:\n• Exports stay in Movies/INZAA_AI.\n• Re-enter Voice API keys after reinstall.\n• Set Battery to Unrestricted for long renders.'),
    ])),
    actions: [
      FilledButton(onPressed: () async {
        final ok = await launchUrl(Uri.parse(tg), mode: LaunchMode.externalApplication);
        if (!ok && c.mounted) await _copy(c, 'Telegram', tg);
      }, child: const Text('Open Telegram')),
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
    ],
  ));
}

void showDonateDialog(BuildContext context) {
  showDialog<void>(context: context, builder: (c) => AlertDialog(
    title: const Text('Buy a coffee for me'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset('assets/images/donate_qr.jpg', height: 210, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Text('Scan UPI below to support'))),
      const SizedBox(height: 10),
      _copyRow(c, 'UPI', 'injimam14@axl'),
      _copyRow(c, 'Account', '6747835431'),
      _copyRow(c, 'IFSC', 'KKBK0000150'),
      const SizedBox(height: 8),
      const Text('INZAA AI stays free. Every bit helps keep updates coming — thank you!'),
    ])),
    actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
  ));
}
