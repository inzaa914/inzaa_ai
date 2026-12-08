import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

Future<String> connectYouTubeRefreshToken(String clientId, String clientSecret) async {
  final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final redir = 'http://127.0.0.1:${srv.port}';
  final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
    'client_id': clientId,
    'redirect_uri': redir,
    'response_type': 'code',
    'scope': 'https://www.googleapis.com/auth/youtube.upload https://www.googleapis.com/auth/youtube.readonly',
    'access_type': 'offline',
    'prompt': 'consent',
  });
  await launchUrl(authUrl, mode: LaunchMode.externalApplication);
  final req = await srv.first.timeout(const Duration(minutes: 3));
  final code = req.uri.queryParameters['code'];
  req.response
    ..headers.contentType = ContentType.html
    ..write('<h3>Connected. INZAA AI par wapas jao.</h3>');
  await req.response.close();
  await srv.close();
  if (code == null) throw Exception('Login cancel ya code nahi mila');

  final tok = await http.post(Uri.https('oauth2.googleapis.com', '/token'), body: {
    'code': code,
    'client_id': clientId,
    'client_secret': clientSecret,
    'redirect_uri': redir,
    'grant_type': 'authorization_code',
  });
  final data = jsonDecode(tok.body);
  final rt = data['refresh_token'] as String?;
  if (rt == null) throw Exception('Refresh token nahi mila: ${tok.body}');
  return rt;
}
