/// Google sign-in for the Gemini API (OAuth 2.0 for installed apps).
///
/// The native implementation opens Google's consent page in the system
/// browser and receives the redirect on a one-time loopback listener
/// (127.0.0.1, random port), protected with PKCE. Web builds (used only for
/// design previews) get a stub.
library;

export 'google_auth_stub.dart' if (dart.library.io) 'google_auth_io.dart';

/// OAuth client registered in the user's Google Cloud project
/// (application type "Desktop app").
class GoogleOAuthConfig {
  const GoogleOAuthConfig({
    required this.clientId,
    required this.clientSecret,
    required this.projectId,
  });

  final String clientId;

  /// Desktop OAuth clients have a secret that Google documents as not
  /// confidential; it is required by the token endpoint.
  final String clientSecret;

  /// Billing/quota project sent as `x-goog-user-project`.
  final String projectId;

  bool get isComplete =>
      clientId.trim().isNotEmpty && clientSecret.trim().isNotEmpty && projectId.trim().isNotEmpty;

  static const scopes = [
    'openid',
    'email',
    'https://www.googleapis.com/auth/cloud-platform',
    'https://www.googleapis.com/auth/generative-language.retriever',
  ];
}

class GoogleTokens {
  const GoogleTokens({
    required this.accessToken,
    required this.expiresAt,
    this.refreshToken,
    this.email,
  });

  final String accessToken;
  final DateTime expiresAt;
  final String? refreshToken;
  final String? email;

  bool get isFresh => DateTime.now().isBefore(expiresAt.subtract(const Duration(minutes: 2)));
}

class GoogleAuthException implements Exception {
  GoogleAuthException(this.message, {this.needsSignIn = false});
  final String message;

  /// The refresh token is no longer valid; the user must sign in again
  /// (Google expires them after 7 days while the app is in "Testing").
  final bool needsSignIn;

  @override
  String toString() => message;
}
