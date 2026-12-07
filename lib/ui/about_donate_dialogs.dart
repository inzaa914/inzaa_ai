import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> _copy(BuildContext c, String label, String v) async {
  await Clipboard.setData(ClipboardData(text: v));
  if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text('$label copied')));
}

void showDeveloperDialog(BuildContext context) {
  const tg = 'https://t.me/Inzaa914';
  showDialog<void>(context: context, builder: (c) => AlertDialog(
    title: const Text('Developer Info'),
    content: const SingleChildScrollView(child: Text(
      'App: INZAA AI\nDeveloper: Injimamul Haque\nTelegram: $tg\n\n'
      'Help:\n• Exports stay in Movies/INZAA_AI.\n'
      '• Re-enter Voice API keys after reinstall.\n'
      '• Set Battery to Unrestricted for long renders.',
    )),
    actions: [
      TextButton(onPressed: () => _copy(c, 'Telegram link', tg), child: const Text('Copy')),
      FilledButton(onPressed: () async {
        final ok = await launchUrl(Uri.parse(tg), mode: LaunchMode.externalApplication);
        if (!ok && c.mounted) await _copy(c, 'Telegram link', tg);
      }, child: const Text('Open Telegram')),
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
    ],
  ));
}

void showDonateDialog(BuildContext context) {
  showDialog<void>(context: context, builder: (c) => AlertDialog(
    title: const Text('Buy a coffee for me'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset(
        'assets/images/donate_qr.jpg', height: 210, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Text('Scan UPI below to support'),
      )),
      const SizedBox(height: 12),
      const Text('UPI: injimam14@axl\nAccount: 6747835431\nIFSC: KKBK0000150\n\n'
        'INZAA AI stays free. Every bit helps keep updates coming — thank you!'),
    ])),
    actions: [
      TextButton(onPressed: () => _copy(c, 'UPI ID', 'injimam14@axl'), child: const Text('Copy UPI')),
      TextButton(onPressed: () => _copy(c, 'Account No', '6747835431'), child: const Text('Copy A/C')),
      TextButton(onPressed: () => _copy(c, 'IFSC', 'KKBK0000150'), child: const Text('Copy IFSC')),
      TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close')),
    ],
  ));
}
