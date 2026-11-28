import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'google_auth.dart';

/// OAuth 2.0 for installed apps with PKCE and a loopback redirect
/// (https://developers.google.com/identity/protocols/oauth2/native-app).
class GoogleAuth {
  static final _authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth');
  static final _tokenUri = Uri.https('oauth2.googleapis.com', '/token');

  static String _random(int bytes) {
    final r = math.Random.secure();
    return base64UrlEncode(List<int>.generate(bytes, (_) => r.nextInt(256))).replaceAll('=', '');
  }

  /// Opens Google's consent page and waits (up to 5 minutes) for the user.
  static Future<GoogleTokens> signIn(GoogleOAuthConfig config, {http.Client? client}) async {
    if (!config.isComplete) {
      throw GoogleAuthException('Google sign-in is not configured in this build.');
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = 'http://127.0.0.1:${server.port}';
    final verifier = _random(48);
    final challenge = base64UrlEncode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
    final state = _random(16);

    final url = _authUri.replace(queryParameters: {
      'client_id': config.clientId.trim(),
      'redirect_uri': redirect,
      'response_type': 'code',
      'scope': GoogleOAuthConfig.scopes.join(' '),
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'consent',
    });

    try {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw GoogleAuthException('Could not open the browser for Google sign-in.');
      }

      String? code;
      await for (final req in server.timeout(const Duration(minutes: 5))) {
        final q = req.uri.queryParameters;
        if (!q.containsKey('code') && !q.containsKey('error')) {
          req.response.statusCode = 404; // e.g. favicon
          await req.response.close();
          continue;
        }
        final ok = q['state'] == state && q['code'] != null;
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.html
          ..write(_page(ok
              ? 'Signed in to PsycheExplorer. You can close this tab and return to the app.'
              : 'Sign-in was cancelled or failed (${q['error'] ?? 'state mismatch'}). Return to the app to try again.'));
        await req.response.close();
        if (!ok) {
          throw GoogleAuthException(q['error'] == 'access_denied'
              ? 'Google sign-in was cancelled.'
              : 'Google sign-in failed: ${q['error'] ?? 'invalid response'}.');
        }
        code = q['code'];
        break;
      }
      if (code == null) throw GoogleAuthException('Google sign-in did not complete.');

      return await _token({
        'code': code,
        'client_id': config.clientId.trim(),
        'client_secret': config.clientSecret.trim(),
        'redirect_uri': redirect,
        'grant_type': 'authorization_code',
        'code_verifier': verifier,
      }, client: client);
    } on TimeoutException {
      throw GoogleAuthException('Google sign-in timed out. Please try again.');
    } finally {
      await server.close(force: true);
    }
  }

  static Future<GoogleTokens> refresh(GoogleOAuthConfig config, String refreshToken,
      {http.Client? client}) async {
    final t = await _token({
      'client_id': config.clientId.trim(),
      'client_secret': config.clientSecret.trim(),
      'refresh_token': refreshToken,
      'grant_type': 'refresh_token',
    }, client: client);
    // Google keeps the original refresh token when it doesn't send a new one.
    return GoogleTokens(
      accessToken: t.accessToken,
      expiresAt: t.expiresAt,
      refreshToken: t.refreshToken ?? refreshToken,
      email: t.email,
    );
  }

  static Future<void> revoke(String token) async {
    try {
      await http.post(Uri.https('oauth2.googleapis.com', '/revoke'), body: {'token': token});
    } catch (_) {}
  }

  static Future<GoogleTokens> _token(Map<String, String> form, {http.Client? client}) async {
    final c = client ?? http.Client();
    final res = await c.post(_tokenUri, body: form).timeout(const Duration(seconds: 30));
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      final err = json['error'] as String? ?? 'HTTP ${res.statusCode}';
      throw GoogleAuthException(
        'Google sign-in failed: ${json['error_description'] ?? err}',
        needsSignIn: err == 'invalid_grant',
      );
    }
    return GoogleTokens(
      accessToken: json['access_token'] as String,
      expiresAt: DateTime.now().add(Duration(seconds: (json['expires_in'] as num?)?.toInt() ?? 3600)),
      refreshToken: json['refresh_token'] as String?,
      email: _emailFromIdToken(json['id_token'] as String?),
    );
  }

  /// Reads the email claim from the ID token Google just issued to us over
  /// TLS (no signature check needed for display purposes).
  static String? _emailFromIdToken(String? idToken) {
    if (idToken == null) return null;
    final parts = idToken.split('.');
    if (parts.length < 2) return null;
    try {
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      return (payload as Map)['email'] as String?;
    } catch (_) {
      return null;
    }
  }

  static String _page(String message) => '''<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>PsycheExplorer</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#090B11;color:#E8EBF2;
font:16px/1.5 system-ui,sans-serif}div{max-width:420px;padding:28px;border:1px solid #242A39;border-radius:18px;
background:#131722;text-align:center}b{color:#3FD8C4}</style></head>
<body><div><b>PsycheExplorer</b><p>${const HtmlEscape().convert(message)}</p></div></body></html>''';
}
