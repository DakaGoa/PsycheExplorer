import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';

/// Where model requests go: Anthropic directly, OpenRouter, or a custom
/// OpenAI-compatible gateway (e.g. Apinex).
enum ApiProvider { anthropic, openRouter, google, custom }

/// Persists user preferences; API keys live in the platform keystore
/// (Android Keystore, iOS Keychain, Windows Credential Manager).
class SettingsStore extends ChangeNotifier {
  SettingsStore._(this._prefs, this._secure);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  static const defaultBaseUrl = String.fromEnvironment(
    'ANTHROPIC_BASE_URL',
    defaultValue: 'https://api.anthropic.com',
  );
  static const _buildKey = String.fromEnvironment('ANTHROPIC_API_KEY');
  static const _keyName = 'anthropic_api_key';
  static const _orKeyName = 'openrouter_api_key';

  /// Optional key preloaded at build time (--dart-define=OPENROUTER_API_KEY=…).
  static const _buildOrKey = String.fromEnvironment('OPENROUTER_API_KEY');
  static const defaultOpenRouterModel = 'anthropic/claude-opus-5.5';
  static const _customKeyName = 'custom_api_key';
  static const defaultCustomBaseUrl = 'https://api.apinex.bond/v1';

  String _apiKey = '';
  String _orKey = '';
  String _orModel = defaultOpenRouterModel;
  String _customKey = '';
  String _customBaseUrl = defaultCustomBaseUrl;
  String _customModel = '';

  // Google (Gemini) — OAuth client from the developer's Cloud project,
  // optionally preset at build time.
  static const defaultGoogleModel = 'gemini-4-neon';
  static const _googleRefreshName = 'google_refresh_token';
  static const _buildGoogleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const _buildGoogleClientSecret = String.fromEnvironment('GOOGLE_CLIENT_SECRET');
  static const _buildGoogleProject = String.fromEnvironment('GOOGLE_PROJECT_ID');
  String _gClientId = _buildGoogleClientId;
  String _gClientSecret = _buildGoogleClientSecret;
  String _gProject = _buildGoogleProject;
  String _gModel = defaultGoogleModel;
  String _gRefresh = '';
  String _gEmail = '';
  static const _googleKeyName = 'google_api_key';
  String _gApiKey = '';
  ApiProvider _provider = ApiProvider.anthropic;
  AppLang _lang = AppLang.en;
  bool _voice = true;
  String _baseUrl = defaultBaseUrl;

  static Future<SettingsStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    const secure = FlutterSecureStorage();
    final s = SettingsStore._(prefs, secure);
    try {
      s._apiKey = await secure.read(key: _keyName) ?? '';
      s._orKey = await secure.read(key: _orKeyName) ?? '';
      s._customKey = await secure.read(key: _customKeyName) ?? '';
      s._gRefresh = await secure.read(key: _googleRefreshName) ?? '';
      s._gApiKey = await secure.read(key: _googleKeyName) ?? '';
    } catch (e) {
      debugPrint('Secure storage read failed: $e');
    }
    if (s._apiKey.isEmpty) s._apiKey = _buildKey;
    s._provider =
        ApiProvider.values.asNameMap()[prefs.getString('provider')] ?? ApiProvider.anthropic;
    s._orModel = prefs.getString('openRouterModel') ?? defaultOpenRouterModel;

    // A build with a preloaded OpenRouter key stores it securely and switches
    // to OpenRouter once; after that the user's own choices win.
    if (_buildOrKey.isNotEmpty && prefs.getString('seededOrKey') != _buildOrKey.substring(0, 12)) {
      await s.setOpenRouterKey(_buildOrKey);
      s._provider = ApiProvider.openRouter;
      await prefs.setString('provider', ApiProvider.openRouter.name);
      await prefs.setString('seededOrKey', _buildOrKey.substring(0, 12));
    }
    s._customBaseUrl = prefs.getString('customBaseUrl') ?? defaultCustomBaseUrl;
    s._customModel = prefs.getString('customModel') ?? '';
    s._gClientId = prefs.getString('gClientId') ?? _buildGoogleClientId;
    s._gClientSecret = prefs.getString('gClientSecret') ?? _buildGoogleClientSecret;
    s._gProject = prefs.getString('gProject') ?? _buildGoogleProject;
    s._gModel = prefs.getString('gModel') ?? defaultGoogleModel;
    s._gEmail = prefs.getString('gEmail') ?? '';
    s._lang = AppLang.values.asNameMap()[prefs.getString('lang')] ?? AppLang.en;
    s._voice = prefs.getBool('voice') ?? true;
    s._baseUrl = prefs.getString('baseUrl') ?? defaultBaseUrl;
    return s;
  }

  String get apiKey => _apiKey;
  String get openRouterKey => _orKey;
  String get openRouterModel => _orModel;
  ApiProvider get provider => _provider;

  String get customKey => _customKey;
  String get customBaseUrl => _customBaseUrl;
  String get customModel => _customModel;

  String get googleClientId => _gClientId;
  String get googleClientSecret => _gClientSecret;
  String get googleProject => _gProject;
  String get googleModel => _gModel;
  String get googleRefreshToken => _gRefresh;
  String get googleEmail => _gEmail;
  bool get googleSignedIn => _gRefresh.isNotEmpty;

  /// Gemini API key from Google AI Studio (alternative to signing in).
  String get googleApiKey => _gApiKey;

  Future<void> setGoogleApiKey(String value) async {
    _gApiKey = value.trim();
    try {
      if (_gApiKey.isEmpty) {
        await _secure.delete(key: _googleKeyName);
      } else {
        await _secure.write(key: _googleKeyName, value: _gApiKey);
      }
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
    }
    notifyListeners();
  }

  /// Whether the active provider is ready (has a key, or a Google sign-in).
  bool get hasKey => switch (_provider) {
        ApiProvider.anthropic => _apiKey,
        ApiProvider.openRouter => _orKey,
        ApiProvider.google => _gApiKey.isNotEmpty ? _gApiKey : _gRefresh,
        ApiProvider.custom => _customKey,
      }
          .trim()
          .isNotEmpty;

  Future<void> setGoogleConfig({
    required String clientId,
    required String clientSecret,
    required String project,
    required String model,
  }) async {
    _gClientId = clientId.trim();
    _gClientSecret = clientSecret.trim();
    _gProject = project.trim();
    _gModel = model.trim().isEmpty ? defaultGoogleModel : model.trim();
    await _prefs.setString('gClientId', _gClientId);
    await _prefs.setString('gClientSecret', _gClientSecret);
    await _prefs.setString('gProject', _gProject);
    await _prefs.setString('gModel', _gModel);
    notifyListeners();
  }

  /// Stores (or clears, with empty values) the Google sign-in.
  Future<void> setGoogleSession({required String refreshToken, required String email}) async {
    _gRefresh = refreshToken;
    _gEmail = email;
    await _prefs.setString('gEmail', email);
    try {
      if (refreshToken.isEmpty) {
        await _secure.delete(key: _googleRefreshName);
      } else {
        await _secure.write(key: _googleRefreshName, value: refreshToken);
      }
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
    }
    notifyListeners();
  }

  Future<void> setCustom({required String key, required String baseUrl, required String model}) async {
    _customKey = key.trim();
    _customBaseUrl = baseUrl.trim().isEmpty ? defaultCustomBaseUrl : baseUrl.trim();
    _customModel = model.trim();
    await _prefs.setString('customBaseUrl', _customBaseUrl);
    await _prefs.setString('customModel', _customModel);
    try {
      if (_customKey.isEmpty) {
        await _secure.delete(key: _customKeyName);
      } else {
        await _secure.write(key: _customKeyName, value: _customKey);
      }
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
    }
    notifyListeners();
  }

  Future<void> setProvider(ApiProvider value) async {
    _provider = value;
    await _prefs.setString('provider', value.name);
    notifyListeners();
  }

  Future<void> setOpenRouterKey(String value) async {
    _orKey = value.trim();
    try {
      if (_orKey.isEmpty) {
        await _secure.delete(key: _orKeyName);
      } else {
        await _secure.write(key: _orKeyName, value: _orKey);
      }
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
    }
    notifyListeners();
  }

  Future<void> setOpenRouterModel(String value) async {
    final v = value.trim();
    _orModel = v.isEmpty ? defaultOpenRouterModel : v;
    await _prefs.setString('openRouterModel', _orModel);
    notifyListeners();
  }
  AppLang get lang => _lang;
  bool get voice => _voice;
  String get baseUrl => _baseUrl;

  Future<void> setApiKey(String value) async {
    _apiKey = value.trim();
    try {
      if (_apiKey.isEmpty) {
        await _secure.delete(key: _keyName);
      } else {
        await _secure.write(key: _keyName, value: _apiKey);
      }
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
    }
    notifyListeners();
  }

  /// The user agreed to their questions being sent to the AI provider.
  bool get aiConsent => _prefs.getBool('aiConsent') ?? false;
  Future<void> setAiConsent() => _prefs.setBool('aiConsent', true);

  /// Account deletion: erases every key, sign-in and preference stored on
  /// this device. The app has no server-side account, so this is complete.
  Future<void> deleteAccountData() async {
    try {
      await _secure.deleteAll();
    } catch (e) {
      debugPrint('Secure storage delete failed: $e');
    }
    await _prefs.clear();
    // keep a key baked into the build from being re-seeded on next launch
    if (_buildOrKey.isNotEmpty) await _prefs.setString('seededOrKey', _buildOrKey.substring(0, 12));
    _apiKey = _orKey = _customKey = _gRefresh = _gEmail = _gApiKey = '';
    _orModel = defaultOpenRouterModel;
    _customBaseUrl = defaultCustomBaseUrl;
    _customModel = '';
    _gClientId = _buildGoogleClientId;
    _gClientSecret = _buildGoogleClientSecret;
    _gProject = _buildGoogleProject;
    _gModel = defaultGoogleModel;
    _provider = ApiProvider.anthropic;
    _baseUrl = defaultBaseUrl;
    _voice = true;
    notifyListeners();
  }

  Future<void> setLang(AppLang value) async {
    _lang = value;
    await _prefs.setString('lang', value.name);
    notifyListeners();
  }

  Future<void> setVoice(bool value) async {
    _voice = value;
    await _prefs.setBool('voice', value);
    notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    final v = value.trim();
    _baseUrl = v.isEmpty ? defaultBaseUrl : v;
    await _prefs.setString('baseUrl', _baseUrl);
    notifyListeners();
  }
}
