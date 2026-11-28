import 'google_auth.dart';

/// Web stub: Google sign-in is only available in the native apps.
class GoogleAuth {
  static Future<GoogleTokens> signIn(GoogleOAuthConfig config) async =>
      throw GoogleAuthException('Sign in with Google is available in the Android, iOS and Windows apps.');

  static Future<GoogleTokens> refresh(GoogleOAuthConfig config, String refreshToken) async =>
      throw GoogleAuthException('Not available on web.', needsSignIn: true);

  static Future<void> revoke(String token) async {}
}
