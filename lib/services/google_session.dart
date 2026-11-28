import 'google_auth.dart';
import 'settings_store.dart';

/// Holds the current Google access token, refreshing it from the stored
/// refresh token when it expires.
class GoogleSession {
  GoogleSession(this.settings);

  final SettingsStore settings;
  GoogleTokens? _tokens;
  Future<String>? _refreshing;

  GoogleOAuthConfig get config => GoogleOAuthConfig(
        clientId: settings.googleClientId,
        clientSecret: settings.googleClientSecret,
        projectId: settings.googleProject,
      );

  /// A valid access token, refreshing if needed.
  Future<String> accessToken({bool forceRefresh = false}) {
    final t = _tokens;
    if (!forceRefresh && t != null && t.isFresh) return Future.value(t.accessToken);
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<String> _refresh() async {
    final rt = settings.googleRefreshToken;
    if (rt.isEmpty) {
      throw GoogleAuthException('Sign in with Google in Settings first.', needsSignIn: true);
    }
    try {
      final t = await GoogleAuth.refresh(config, rt);
      _tokens = t;
      if (t.refreshToken != null && t.refreshToken != rt) {
        await settings.setGoogleSession(refreshToken: t.refreshToken!, email: settings.googleEmail);
      }
      return t.accessToken;
    } on GoogleAuthException catch (e) {
      if (e.needsSignIn) await signOut(revoke: false);
      rethrow;
    }
  }

  Future<void> signIn() async {
    final t = await GoogleAuth.signIn(config);
    _tokens = t;
    await settings.setGoogleSession(
      refreshToken: t.refreshToken ?? '',
      email: t.email ?? '',
    );
    if (t.refreshToken == null) {
      throw GoogleAuthException('Google did not return a long-lived sign-in. Please try again.');
    }
  }

  Future<void> signOut({bool revoke = true}) async {
    final rt = settings.googleRefreshToken;
    _tokens = null;
    await settings.setGoogleSession(refreshToken: '', email: '');
    if (revoke && rt.isNotEmpty) await GoogleAuth.revoke(rt);
  }
}
