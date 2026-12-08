import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:pinenacl/x25519.dart';
import '../services/yt_oauth.dart';

class YtAutomationScreen extends StatefulWidget {
  const YtAutomationScreen({super.key});
  @override
  State<YtAutomationScreen> createState() => _YtAutomationScreenState();
}

class _YtAutomationScreenState extends State<YtAutomationScreen> {
  static const _repo = 'inzaa914/inzaa_ai';
  static const _secretKeys = [
    'PIXABAY_KEY', 'INZAA_COVERR_KEY', 'LLM_API_KEY',
    'CARTESIA_API_KEY', 'CARTESIA_KABIR_VOICE_ID',
    'NTFY_TOPIC', 'YT_CLIENT_ID', 'YT_CLIENT_SECRET',
  ];
  final _store = const FlutterSecureStorage();
  final _patCtrl = TextEditingController();
  final _nicheCtrl = TextEditingController(text: 'dark psychology facts');
  final _ctrls = {for (final k in _secretKeys) k: TextEditingController()};
  Set<String> _setSecrets = {};
  bool _enabled = true, _busy = false;
  String _status = '';

  @override
  void initState() {
    super.initState();
    _store.read(key: 'gh_pat').then((p) {
      if (p != null && mounted) { _patCtrl.text = p; _refreshSecrets(); }
    });
  }

  Map<String, String> _hdr(String pat) => {
    'Authorization': 'Bearer $pat',
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  Future<String> _pat() async {
    final p = _patCtrl.text.trim();
    if (p.isEmpty) throw Exception('Pehle GitHub PAT daalo');
    await _store.write(key: 'gh_pat', value: p);
    return p;
  }

  Future<void> _run(String msg, Future<void> Function(String pat) fn) async {
    setState(() { _busy = true; _status = msg; });
    try { await fn(await _pat()); } catch (e) { setState(() => _status = '$e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _putSecret(String pat, String k, String v) async {
    final pk = jsonDecode((await http.get(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets/public-key'), headers: _hdr(pat))).body);
    final enc = base64Encode(SealedBox(PublicKey(base64Decode(pk['key']))).encrypt(Uint8List.fromList(utf8.encode(v))));
    final r = await http.put(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets/$k'),
      headers: {..._hdr(pat), 'Content-Type': 'application/json'},
      body: jsonEncode({'encrypted_value': enc, 'key_id': pk['key_id']}));
    if (r.statusCode != 201 && r.statusCode != 204) throw Exception(r.body);
    _setSecrets.add(k);
  }
  Future<void> _refreshSecrets() => _run('Sync...', (pat) async {
    final r = await http.get(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets'), headers: _hdr(pat));
    if (r.statusCode != 200) throw Exception(r.body);
    _setSecrets = (jsonDecode(r.body)['secrets'] as List).map((e) => e['name'] as String).toSet();
    _status = 'Synced';
  });

  Future<void> _saveSecret(String k) => _run('Saving $k...', (pat) async {
    final v = _ctrls[k]!.text.trim();
    if (v.isEmpty) return;
    await _putSecret(pat, k, v);
    _ctrls[k]!.clear();
    _status = '$k connected';
  });

  Future<void> _deleteSecret(String k) => _run('Removing $k...', (pat) async {
    final r = await http.delete(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets/$k'), headers: _hdr(pat));
    if (r.statusCode != 204 && r.statusCode != 404) throw Exception(r.body);
    _setSecrets.remove(k);
    _status = '$k disconnected';
  });

  Future<void> _connectYt() => _run('Google login...', (pat) async {
    final cid = _ctrls['YT_CLIENT_ID']!.text.trim();
    final sec = _ctrls['YT_CLIENT_SECRET']!.text.trim();
    if (cid.isEmpty || sec.isEmpty) throw Exception('YT_CLIENT_ID aur YT_CLIENT_SECRET box me daalo');
    await _putSecret(pat, 'YT_CLIENT_ID', cid);
    await _putSecret(pat, 'YT_CLIENT_SECRET', sec);
    final rt = await connectYouTubeRefreshToken(cid, sec);
    await _putSecret(pat, 'YT_REFRESH_TOKEN', rt);
    _status = 'YouTube connected';
  });

  Future<void> _saveConfig() => _run('Saving config...', (pat) async {
    final u = Uri.parse('https://api.github.com/repos/$_repo/contents/automation/config.json');
    final g = await http.get(u, headers: _hdr(pat));
    final sha = g.statusCode == 200 ? jsonDecode(g.body)['sha'] : null;
    final cfg = jsonEncode({'enabled': _enabled, 'niche': _nicheCtrl.text.trim(), 'language': 'hi', 'target_seconds': 38, 'bgm_volume': 0.14});
    final r = await http.put(u, headers: {..._hdr(pat), 'Content-Type': 'application/json'},
      body: jsonEncode({'message': 'chore: config', 'content': base64Encode(utf8.encode('$cfg\n')), if (sha != null) 'sha': sha}));
    if (r.statusCode != 200 && r.statusCode != 201) throw Exception(r.body);
    _status = 'Config saved';
  });

  Future<void> _runNow() => _run('Starting...', (pat) async {
    final r = await http.post(Uri.parse('https://api.github.com/repos/$_repo/actions/workflows/auto_short.yml/dispatches'),
      headers: {..._hdr(pat), 'Content-Type': 'application/json'}, body: jsonEncode({'ref': 'main'}));
    if (r.statusCode != 204) throw Exception(r.body);
    _status = 'Workflow started';
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('YT Auto Short'), actions: [IconButton(onPressed: _busy ? null : _refreshSecrets, icon: const Icon(Icons.refresh))]),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      if (_status.isNotEmpty) Text(_status),
      TextField(controller: _patCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'GitHub PAT')),
      SwitchListTile(title: const Text('Daily 1 Short'), value: _enabled, onChanged: (v) => setState(() => _enabled = v)),
      TextField(controller: _nicheCtrl, decoration: const InputDecoration(labelText: 'Niche')),
      Row(children: [
        Expanded(child: ElevatedButton(onPressed: _busy ? null : _saveConfig, child: const Text('Save Config'))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(onPressed: _busy ? null : _runNow, child: const Text('Run Now'))),
      ]),
      const SizedBox(height: 12),
      ElevatedButton(onPressed: _busy ? null : _connectYt, child: Text('Connect with YouTube (${_setSecrets.contains("YT_REFRESH_TOKEN") ? "Connected" : "Not set"})')),
      if (_setSecrets.contains('YT_REFRESH_TOKEN')) TextButton(onPressed: _busy ? null : () => _deleteSecret('YT_REFRESH_TOKEN'), child: const Text('Disconnect YouTube')),
      const SizedBox(height: 12),
      for (final k in _secretKeys) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$k — ${_setSecrets.contains(k) ? "Connected" : "Not set"}'),
        Row(children: [
          Expanded(child: TextField(controller: _ctrls[k], obscureText: true, decoration: const InputDecoration(hintText: 'Key paste karo'))),
          ElevatedButton(onPressed: _busy ? null : () => _saveSecret(k), child: const Text('Save')),
          if (_setSecrets.contains(k)) TextButton(onPressed: _busy ? null : () => _deleteSecret(k), child: const Text('Disconnect')),
        ]),
      ]),
    ]),
  );
}
