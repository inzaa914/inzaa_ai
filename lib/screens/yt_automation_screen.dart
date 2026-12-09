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
  static const _keys = ['LLM_API_KEY', 'CARTESIA_API_KEY', 'CARTESIA_KABIR_VOICE_ID', 'PIXABAY_KEY', 'INZAA_COVERR_KEY', 'NTFY_TOPIC'];
  final _store = const FlutterSecureStorage();
  final _patCtrl = TextEditingController();
  final _ctrls = {for (final k in _keys) k: TextEditingController()};
  Set<String> _set = {};
  List _videos = [];
  bool _enabled = true, _busy = false, _ytOk = false, _kidsYtOk = false;
  String _status = '';

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final pat = await _store.read(key: 'gh_pat');
    final rt = await _store.read(key: 'yt_rt');
    final krt = await _store.read(key: 'kids_yt_rt');
    if (pat != null && mounted) { _patCtrl.text = pat; _sync(); }
    if (rt != null && mounted) { setState(() => _ytOk = true); _loadDash(rt); }
    if (krt != null && mounted) setState(() => _kidsYtOk = true);
  }

  Map<String, String> _hdr(String p) => {'Authorization': 'Bearer $p', 'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28'};
  Future<void> _putSecret(String p, String k, String v) async {
    final pk = jsonDecode((await http.get(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets/public-key'), headers: _hdr(p))).body);
    final enc = base64Encode(SealedBox(PublicKey(base64Decode(pk['key']))).encrypt(Uint8List.fromList(utf8.encode(v))));
    final r = await http.put(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets/$k'),
      headers: {..._hdr(p), 'Content-Type': 'application/json'}, body: jsonEncode({'encrypted_value': enc, 'key_id': pk['key_id']}));
    if (r.statusCode != 201 && r.statusCode != 204) throw Exception(r.body);
    _set.add(k);
  }

  Future<void> _loadDash(String rt) async {
    try { final v = await fetchYtVideos(rt); if (mounted) setState(() => _videos = v); }
    catch (e) { if (mounted) setState(() => _status = '$e'); }
  }

  Future<void> _sync() async {
    final p = _patCtrl.text.trim();
    if (p.isEmpty) return;
    await _store.write(key: 'gh_pat', value: p);
    final r = await http.get(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets'), headers: _hdr(p));
    if (r.statusCode == 200 && mounted) {
      setState(() => _set = (jsonDecode(r.body)['secrets'] as List).map((e) => e['name'] as String).toSet());
    }
  }

  Future<void> _connectYt() async {
    setState(() { _busy = true; _status = 'Google login khul raha hai...'; });
    try {
      final rt = await connectYouTubeRefreshToken();
      await _store.write(key: 'yt_rt', value: rt);
      setState(() => _ytOk = true);
      final p = _patCtrl.text.trim();
      if (p.isNotEmpty) {
        await _store.write(key: 'gh_pat', value: p);
        await _putSecret(p, 'YT_CLIENT_ID', ytClientId);
        await _putSecret(p, 'YT_CLIENT_SECRET', ytClientSecret);
        await _putSecret(p, 'YT_REFRESH_TOKEN', rt);
      }
      await _loadDash(rt);
      setState(() => _status = p.isEmpty ? 'YT connected (auto-upload ke liye PAT daalo)' : 'YT connected');
    } catch (e) { setState(() => _status = '$e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _connectKidsYt() async {
    setState(() { _busy = true; _status = 'Kids YouTube login khul raha hai...'; });
    try {
      final rt = await connectYouTubeRefreshToken();
      await _store.write(key: 'kids_yt_rt', value: rt);
      setState(() => _kidsYtOk = true);
      final p = _patCtrl.text.trim();
      if (p.isNotEmpty) await _putSecret(p, 'KIDS_YT_REFRESH_TOKEN', rt);
      setState(() => _status = p.isEmpty ? 'Kids YT connected (PAT daalo)' : 'Kids YT connected!');
    } catch (e) { setState(() => _status = '$e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _runKids(String fmt, String lng) async {
    final p = _patCtrl.text.trim();
    if (p.isEmpty) { setState(() => _status = 'GitHub PAT daalo'); return; }
    setState(() { _busy = true; _status = 'Starting kids_${fmt}_$lng...'; });
    try {
      final r = await http.post(Uri.parse('https://api.github.com/repos/$_repo/actions/workflows/kids_${fmt}_$lng.yml/dispatches'),
        headers: {..._hdr(p), 'Content-Type': 'application/json'}, body: jsonEncode({'ref': 'main'}));
      setState(() => _status = r.statusCode == 204 ? 'Kids $fmt ($lng) started!' : 'Error ${r.statusCode}');
    } catch (e) { setState(() => _status = '$e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _setDaily(bool v) async {
    setState(() => _enabled = v);
    final p = _patCtrl.text.trim();
    if (p.isEmpty) return;
    final u = Uri.parse('https://api.github.com/repos/$_repo/contents/automation/config.json');
    final g = await http.get(u, headers: _hdr(p));
    final sha = g.statusCode == 200 ? jsonDecode(g.body)['sha'] : null;
    final cfg = jsonEncode({'enabled': v, 'niche': 'auto trending Hindi facts and psychology', 'language': 'Devanagari Hindi', 'target_seconds': 38, 'bgm_volume': 0.14});
    await http.put(u, headers: {..._hdr(p), 'Content-Type': 'application/json'},
      body: jsonEncode({'message': 'chore: toggle daily', 'content': base64Encode(utf8.encode('$cfg\n')), if (sha != null) 'sha': sha}));
  }

  Future<void> _saveKey(String k) async {
    final p = _patCtrl.text.trim(), v = _ctrls[k]!.text.trim();
    if (p.isEmpty || v.isEmpty) { setState(() => _status = 'PAT aur key dono daalo'); return; }
    setState(() => _busy = true);
    try {
      await _store.write(key: 'gh_pat', value: p);
      await _putSecret(p, k, v);
      final rt = await _store.read(key: 'yt_rt');
      if (rt != null) {
        await _putSecret(p, 'YT_CLIENT_ID', ytClientId);
        await _putSecret(p, 'YT_CLIENT_SECRET', ytClientSecret);
        await _putSecret(p, 'YT_REFRESH_TOKEN', rt);
      }
      _ctrls[k]!.clear();
      setState(() => _status = '$k saved');
    } catch (e) { setState(() => _status = '$e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _delKey(String k) async {
    final p = _patCtrl.text.trim();
    if (p.isEmpty) return;
    await http.delete(Uri.parse('https://api.github.com/repos/$_repo/actions/secrets/$k'), headers: _hdr(p));
    setState(() { _set.remove(k); _status = '$k disconnected'; });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('INZAA Auto YT'), actions: [IconButton(onPressed: _sync, icon: const Icon(Icons.refresh))]),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      if (_status.isNotEmpty) Text(_status),
      ElevatedButton(onPressed: _busy ? null : _connectYt, child: Text(_ytOk ? 'YouTube Connected (Reconnect)' : 'Connect with YouTube')),
      SwitchListTile(title: const Text('Roz 1 Hindi Short Auto'), value: _enabled, onChanged: _setDaily),
      const Text('Dashboard', style: TextStyle(fontWeight: FontWeight.bold)),
      if (_videos.isEmpty) const Text('Connect ke baad videos aur views yahan dikhenge'),
      for (final v in _videos) ListTile(dense: true, title: Text('${v['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${v['views']} views · ${v['likes']} likes · ${v['comments']} comments')),
      const Divider(height: 28),
      const Text('Kids Rhymes (2nd Channel)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      const SizedBox(height: 6),
      ElevatedButton(onPressed: _busy ? null : _connectKidsYt, child: Text(_kidsYtOk ? 'Kids YT Connected (Reconnect)' : 'Connect Kids YouTube')),
      Wrap(spacing: 8, children: [
        ElevatedButton(onPressed: _busy ? null : () => _runKids('short', 'hi'), child: const Text('Short HI')),
        ElevatedButton(onPressed: _busy ? null : () => _runKids('short', 'en'), child: const Text('Short EN')),
        ElevatedButton(onPressed: _busy ? null : () => _runKids('long', 'hi'), child: const Text('Long HI')),
        ElevatedButton(onPressed: _busy ? null : () => _runKids('long', 'en'), child: const Text('Long EN')),
      ]),
      const Divider(height: 28),
      TextField(controller: _patCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'GitHub PAT (background runner)')),
      for (final k in _keys) Row(children: [
        Expanded(child: TextField(controller: _ctrls[k], obscureText: true, decoration: InputDecoration(labelText: '$k (${_set.contains(k) ? "OK" : "Missing"})'))),
        ElevatedButton(onPressed: _busy ? null : () => _saveKey(k), child: const Text('Save')),
        if (_set.contains(k)) TextButton(onPressed: () => _delKey(k), child: const Text('X')),
      ]),
    ]),
  );
}
