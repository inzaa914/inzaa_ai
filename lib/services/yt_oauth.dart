import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const ytClientId = String.fromEnvironment('YT_CLIENT_ID');
const ytClientSecret = String.fromEnvironment('YT_CLIENT_SECRET');

Future<String> connectYouTubeRefreshToken() async {
  final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redir = 'http://127.0.0.1:${srv.port}';
  final url = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
    'client_id': ytClientId,
    'redirect_uri': redir,
    'response_type': 'code',
    'scope': 'https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube.readonly',
    'access_type': 'offline',
    'prompt': 'consent',
  });
  final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
  if (!ok) { await srv.close(); throw Exception('Browser nahi khula'); }
  final req = await srv.first.timeout(const Duration(minutes: 3));
  final code = req.uri.queryParameters['code'];
  req.response..headers.contentType = ContentType.html..write('<h3>Done.</h3>');
  await req.response.close();
  await srv.close();
  if (code == null) throw Exception('Login cancel hua');
  final r = await http.post(Uri.https('oauth2.googleapis.com', '/token'), body: {
    'code': code, 'client_id': ytClientId, 'client_secret': ytClientSecret,
    'redirect_uri': redir, 'grant_type': 'authorization_code',
  });
  final rt = jsonDecode(r.body)['refresh_token'] as String?;
  if (rt == null) throw Exception('Token error: ${r.body}');
  return rt;
}

Future<List> fetchYtVideos(String refreshToken) async {
  final tr = await http.post(Uri.https('oauth2.googleapis.com', '/token'), body: {
    'refresh_token': refreshToken, 'client_id': ytClientId,
    'client_secret': ytClientSecret, 'grant_type': 'refresh_token',
  });
  final tok = jsonDecode(tr.body)['access_token'] as String?;
  if (tok == null) throw Exception('YT auth expired');
  final h = {'Authorization': 'Bearer $tok'};
  final ch = jsonDecode((await http.get(Uri.https('www.googleapis.com', '/youtube/v3/channels', {'part': 'contentDetails', 'mine': 'true'}), headers: h)).body);
  final up = ch['items'][0]['contentDetails']['relatedPlaylists']['uploads'] as String;
  final pl = jsonDecode((await http.get(Uri.https('www.googleapis.com', '/youtube/v3/playlistItems', {'part': 'contentDetails', 'playlistId': up, 'maxResults': '15'}), headers: h)).body);
  final ids = (pl['items'] as List).map((e) => e['contentDetails']['videoId'] as String).join(',');
  if (ids.isEmpty) return [];
  final vs = jsonDecode((await http.get(Uri.https('www.googleapis.com', '/youtube/v3/videos', {'part': 'snippet,statistics', 'id': ids}), headers: h)).body);
  return (vs["items"] as List).map((v) {
    final st = v['statistics'] ?? {};
    return {
      'title': '${v['snippet']['title']}',
      'views': '${st['viewCount'] ?? 0}',
      'likes': '${st['likeCount'] ?? 0}',
      'comments': '${st['commentCount'] ?? 0}',
    };
  }).toList();
}
