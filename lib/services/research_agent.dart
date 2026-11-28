import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../l10n/strings.dart';
import 'google_auth.dart';
import 'literature_service.dart';
import 'settings_store.dart';

enum SourceKind { paper, preprint, review, trial, web }

/// A source shown under an answer, e.g. "[S3] Title — Authors (2021)".
class SourceRef {
  const SourceRef({
    required this.label,
    required this.title,
    required this.url,
    this.detail = '',
    this.kind = SourceKind.paper,
    this.year = '',
  });

  final String label;
  final String title;
  final String url;
  final String detail;
  final SourceKind kind;
  final String year;

  static SourceKind kindOf(ResearchRecord r) {
    if (r.origin == 'ClinicalTrials.gov') return SourceKind.trial;
    final k = r.kind.toLowerCase();
    if (k.contains('preprint')) return SourceKind.preprint;
    if (k.contains('review') || k.contains('meta-analysis')) return SourceKind.review;
    return SourceKind.paper;
  }
}

class AgentAnswer {
  const AgentAnswer({
    required this.text,
    required this.sources,
    this.refused = false,
  });

  final String text;
  final List<SourceRef> sources;
  final bool refused;
}

enum AgentStepKind { thinking, literature, trials, web, composing }

class AgentStep {
  const AgentStep(this.kind, [this.query = '']);
  final AgentStepKind kind;
  final String query;
}

enum AgentErrorKind { auth, rateLimit, network, endpoint, other }

/// An OpenAI-compatible chat endpoint with its credentials.
class _ChatEndpoint {
  const _ChatEndpoint(this.label, this.uri, this.key, this.model);
  final String label;
  final Uri uri;
  final String key;
  final String model;
}

/// A failed API response, classified.
class _ApiError {
  _ApiError(this.status, this.uri, this.type, this.message, this.raw);

  final int status;
  final Uri uri;

  /// Anthropic error type (e.g. not_found_error); null when the body is not
  /// an Anthropic error, which means the URL points somewhere else.
  final String? type;
  final String? message;
  final String raw;

  bool get fromAnthropic => type != null;

  bool get isModelMissing =>
      status == 404 && type == 'not_found_error' && (message ?? '').toLowerCase().contains('model');

  static _ApiError parse(http.Response res, Uri uri) {
    final raw = utf8.decode(res.bodyBytes, allowMalformed: true).trim();
    String? type, message;
    try {
      final json = jsonDecode(raw);
      if (json is Map && json['type'] == 'error' && json['error'] is Map) {
        type = json['error']['type'] as String?;
        message = json['error']['message'] as String?;
      }
    } catch (_) {}
    return _ApiError(res.statusCode, uri, type, message, raw);
  }

  String describe() {
    final where = '${uri.host}${uri.path}';
    if (fromAnthropic) return 'HTTP $status ($type): ${message ?? ''}';
    final snippet = raw.isEmpty
        ? 'empty response'
        : raw.length > 160
            ? '${raw.substring(0, 160)}…'
            : raw;
    return 'HTTP $status from $where — this does not look like the Anthropic API '
        '($snippet). Check the API base URL in Settings; the default is '
        'https://api.anthropic.com.';
  }
}

class AgentException implements Exception {
  AgentException(this.kind, this.message);
  final AgentErrorKind kind;
  final String message;

  @override
  String toString() => message;
}

/// Research assistant that answers only from literature it retrieves live.
///
/// Dart has no official Anthropic SDK, so this talks to the Messages API over
/// raw HTTP. Literature search runs on-device against Europe PMC and
/// ClinicalTrials.gov; Claude's server-side web search is restricted to
/// scholarly and public-health domains.
class ResearchAgent {
  ResearchAgent({
    required this.apiKey,
    required this.baseUrl,
    ApiProvider Function()? provider,
    String Function()? openRouterKey,
    String Function()? openRouterModel,
    String Function()? customKey,
    String Function()? customBaseUrl,
    String Function()? customModel,
    this.googleToken,
    String Function()? googleApiKey,
    String Function()? googleProject,
    String Function()? googleModel,
    LiteratureService? literature,
    http.Client? client,
  })  : googleApiKey = googleApiKey ?? (() => ''),
        googleProject = googleProject ?? (() => ''),
        googleModel = googleModel ?? (() => SettingsStore.defaultGoogleModel),
        provider = provider ?? (() => ApiProvider.anthropic),
        openRouterKey = openRouterKey ?? (() => ''),
        openRouterModel = openRouterModel ?? (() => SettingsStore.defaultOpenRouterModel),
        customKey = customKey ?? (() => ''),
        customBaseUrl = customBaseUrl ?? (() => SettingsStore.defaultCustomBaseUrl),
        customModel = customModel ?? (() => ''),
        _literature = literature ?? LiteratureService(),
        _client = client ?? http.Client();

  /// Read on every request so changes in Settings apply immediately.
  final String Function() apiKey;
  final String Function() baseUrl;
  final ApiProvider Function() provider;
  final String Function() openRouterKey;
  final String Function() openRouterModel;
  final String Function() customKey;
  final String Function() customBaseUrl;
  final String Function() customModel;
  final Future<String> Function({bool forceRefresh})? googleToken;

  /// Gemini API key from Google AI Studio; used instead of [googleToken]
  /// when set.
  final String Function() googleApiKey;
  final String Function() googleProject;
  final String Function() googleModel;

  /// Gemini conversation as generateContent `contents`.
  final List<Map<String, dynamic>> _gHistory = [];

  static final openRouterUri = Uri.parse('https://openrouter.ai/api/v1/chat/completions');

  /// OpenRouter conversation in OpenAI chat format (kept separate from the
  /// Anthropic transcript; switching provider starts a fresh context).
  final List<Map<String, dynamic>> _chatHistory = [];
  ApiProvider? _activeProvider;

  final LiteratureService _literature;
  final http.Client _client;

  /// Preferred model first; later entries are used only if the API reports
  /// that a model isn't available to this account.
  static const models = ['claude-opus-5-5', 'claude-sonnet-5-5', 'claude-opus-5'];
  static const model = 'claude-opus-5-5';
  static const _maxIterations = 10;
  int _modelIndex = 0;

  String get activeModel => models[_modelIndex];

  /// Normalizes a user-entered base URL to the Messages endpoint:
  /// adds https:// when missing and tolerates a trailing /v1 or /v1/messages.
  static Uri messagesUri(String base) {
    var b = base.trim();
    if (b.isEmpty) b = 'https://api.anthropic.com';
    if (!b.contains('://')) b = 'https://$b';
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    for (final suffix in ['/v1/messages', '/messages', '/v1']) {
      if (b.endsWith(suffix)) {
        b = b.substring(0, b.length - suffix.length);
        break;
      }
    }
    return Uri.parse('$b/v1/messages');
  }

  static Map<String, String> _headers(String key) => {
        'content-type': 'application/json',
        'x-api-key': key,
        'anthropic-version': '2026-10-21',
        'anthropic-beta': 'server-side-fallback-2026-07-01',
      };

  /// Checks the key, URL and model with a tiny request (a few tokens).
  /// Returns null when everything works, or a readable problem description.
  static Future<String?> testConnection({
    required String apiKey,
    required String baseUrl,
    http.Client? client,
  }) async {
    if (apiKey.trim().isEmpty) return 'No API key entered.';
    final c = client ?? http.Client();
    final uri = messagesUri(baseUrl);
    for (final m in models) {
      try {
        final res = await c
            .post(uri,
                headers: _headers(apiKey.trim()),
                body: jsonEncode({
                  'model': m,
                  'max_tokens': 16,
                  'messages': [
                    {'role': 'user', 'content': 'ping'}
                  ],
                }))
            .timeout(const Duration(seconds: 40));
        if (res.statusCode == 200) {
          return m == models.first ? null : 'Connected, using $m (${models.first} is not available on this account).';
        }
        final info = _ApiError.parse(res, uri);
        if (info.isModelMissing) continue;
        return info.describe();
      } catch (e) {
        return 'Could not reach ${uri.host}: $e';
      }
    }
    return 'None of these models are available on this account: ${models.join(', ')}.';
  }

  /// Full API transcript, echoed back unchanged on every request.
  final List<Map<String, dynamic>> _history = [];
  final Map<String, SourceRef> _sources = {};
  final Map<String, String> _webLabels = {}; // url -> label
  int _sCounter = 0;

  void reset() {
    _history.clear();
    _chatHistory.clear();
    _gHistory.clear();
    _activeProvider = null;
    _sources.clear();
    _webLabels.clear();
    _sCounter = 0;
  }

  Future<AgentAnswer> ask(
    String userText,
    AppLang lang, {
    void Function(AgentStep step)? onStep,
  }) async {
    final p = provider();
    if (_activeProvider != null && _activeProvider != p) {
      _history.clear();
      _chatHistory.clear();
      _gHistory.clear();
    }
    _activeProvider = p;
    if (p == ApiProvider.google) {
      return _askGemini(userText, lang, onStep);
    }
    if (p != ApiProvider.anthropic) {
      return _askChat(_endpoint(p), userText, lang, onStep);
    }

    final checkpoint = _history.length;
    _history.add({
      'role': 'user',
      'content': [
        {'type': 'text', 'text': userText},
      ],
    });
    onStep?.call(const AgentStep(AgentStepKind.thinking));

    try {
      final segment = <Map<String, dynamic>>[];
      for (var i = 0; i < _maxIterations; i++) {
        final response = await _post(_requestBody(lang));
        final content = (response['content'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        _history.add({'role': 'assistant', 'content': content});
        final stop = response['stop_reason'] as String?;

        for (final b in content) {
          if (b['type'] == 'server_tool_use' && b['name'] == 'web_search') {
            final q = ((b['input'] as Map?)?['query'] as String?) ?? '';
            onStep?.call(AgentStep(AgentStepKind.web, q));
          }
        }

        if (stop == 'refusal') {
          _truncate(checkpoint);
          return const AgentAnswer(text: '', sources: [], refused: true);
        }

        if (stop == 'tool_use') {
          segment.clear();
          final calls =
              content.where((b) => b['type'] == 'tool_use').toList();
          final results =
              await Future.wait(calls.map((c) => _runTool(c, onStep)));
          _history.add({'role': 'user', 'content': results});
          onStep?.call(const AgentStep(AgentStepKind.composing));
          continue;
        }

        segment.addAll(content);
        if (stop == 'pause_turn') {
          // Server-side web search paused a long turn: send it back to resume.
          continue;
        }
        break; // end_turn, max_tokens, stop_sequence
      }

      final text = _composeText(segment).trim();
      return AgentAnswer(text: text, sources: _citedSources(text));
    } catch (e) {
      // Keep the transcript valid: drop the turn that failed.
      _truncate(checkpoint);
      if (e is AgentException) rethrow;
      if (e is TimeoutException || e is http.ClientException) {
        throw AgentException(AgentErrorKind.network, e.toString());
      }
      throw AgentException(AgentErrorKind.other, e.toString());
    }
  }

  void _truncate(int length) {
    if (_history.length > length) _history.removeRange(length, _history.length);
  }

  // -------------------------------------------------------------------------
  // OpenAI-compatible chat completions with function calling
  // (OpenRouter, and custom gateways such as Apinex)
  // -------------------------------------------------------------------------

  static const _chatModeNote =
      '\n\nTOOLS IN THIS MODE. web_search is not available here: use only '
      'search_literature and search_clinical_trials, and cite their labels.';

  static final List<Map<String, dynamic>> _openAiTools = [
    for (final t in _tools)
      if (t['input_schema'] != null)
        {
          'type': 'function',
          'function': {
            'name': t['name'],
            'description': t['description'],
            'parameters': t['input_schema'],
          },
        },
  ];

  /// `{base}/chat/completions` from a user-entered base URL such as
  /// `https://api.apinex.bond/v1` (a full endpoint URL is accepted too).
  static Uri chatCompletionsUri(String base) {
    var b = base.trim();
    if (!b.contains('://')) b = 'https://$b';
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    if (b.endsWith('/chat/completions')) return Uri.parse(b);
    return Uri.parse('$b/chat/completions');
  }

  static Uri modelsUri(String base) {
    final u = chatCompletionsUri(base).toString();
    return Uri.parse('${u.substring(0, u.length - '/chat/completions'.length)}/models');
  }

  static String hostLabel(String base) =>
      Uri.tryParse(base.contains('://') ? base.trim() : 'https://${base.trim()}')?.host ?? base;

  _ChatEndpoint _endpoint(ApiProvider p) => p == ApiProvider.openRouter
      ? _ChatEndpoint('OpenRouter', openRouterUri, openRouterKey().trim(), openRouterModel().trim())
      : _ChatEndpoint(hostLabel(customBaseUrl()), chatCompletionsUri(customBaseUrl()),
          customKey().trim(), customModel().trim());

  static Map<String, String> _chatHeaders(String key) => {
        'content-type': 'application/json',
        'authorization': 'Bearer $key',
        'x-title': 'PsycheExplorer',
      };

  Future<AgentAnswer> _askChat(
    _ChatEndpoint ep,
    String userText,
    AppLang lang,
    void Function(AgentStep step)? onStep,
  ) async {
    if (ep.model.isEmpty) {
      throw AgentException(AgentErrorKind.endpoint, 'Choose a model for ${ep.label} in Settings.');
    }
    final checkpoint = _chatHistory.length;
    _chatHistory.add({'role': 'user', 'content': userText});
    onStep?.call(const AgentStep(AgentStepKind.thinking));
    final system = '$_systemPrompt$_chatModeNote\n\nLanguage: ${lang.modelInstruction}';

    try {
      var text = '';
      for (var i = 0; i < _maxIterations; i++) {
        final res = await _postChat(ep, {
          'model': ep.model,
          'max_tokens': 8000,
          'messages': [
            {'role': 'system', 'content': system},
            ..._chatHistory,
          ],
          'tools': _openAiTools,
          'tool_choice': 'auto',
        });
        final choices = (res['choices'] as List?) ?? const [];
        if (choices.isEmpty || choices.first is! Map) {
          throw AgentException(AgentErrorKind.other, '${ep.label} returned no answer.');
        }
        final msg = Map<String, dynamic>.from((choices.first as Map)['message'] as Map? ?? {});
        final calls = ((msg['tool_calls'] as List?) ?? const [])
            .whereType<Map>()
            .map((c) => Map<String, dynamic>.from(c))
            .toList();
        final content = _contentText(msg['content']);

        _chatHistory.add({
          'role': 'assistant',
          'content': calls.isNotEmpty && content.isEmpty ? null : content,
          if (calls.isNotEmpty) 'tool_calls': calls,
        });

        if (calls.isEmpty) {
          text = content;
          break;
        }

        final results = await Future.wait(calls.map((c) async {
          final fn = (c['function'] as Map?) ?? const {};
          var input = <String, dynamic>{};
          try {
            final parsed = jsonDecode(fn['arguments'] as String? ?? '{}');
            if (parsed is Map) input = Map<String, dynamic>.from(parsed);
          } catch (_) {
            // Malformed arguments: _runTool reports an empty-query error.
          }
          final r = await _runTool({'id': c['id'], 'name': fn['name'], 'input': input}, onStep);
          return <String, dynamic>{
            'role': 'tool',
            'tool_call_id': c['id'],
            'content': r['content'],
          };
        }));
        _chatHistory.addAll(results);
        onStep?.call(const AgentStep(AgentStepKind.composing));
      }

      final out = text.trim();
      return AgentAnswer(text: out, sources: _citedSources(out));
    } catch (e) {
      if (_chatHistory.length > checkpoint) {
        _chatHistory.removeRange(checkpoint, _chatHistory.length);
      }
      if (e is AgentException) rethrow;
      if (e is TimeoutException || e is http.ClientException) {
        throw AgentException(AgentErrorKind.network, e.toString());
      }
      throw AgentException(AgentErrorKind.other, e.toString());
    }
  }

  static String _contentText(Object? content) {
    if (content is String) return content;
    if (content is List) {
      return content.whereType<Map>().map((p) => p['text'] as String? ?? '').join();
    }
    return '';
  }

  Future<Map<String, dynamic>> _postChat(_ChatEndpoint ep, Map<String, dynamic> body) async {
    if (ep.key.isEmpty) throw AgentException(AgentErrorKind.auth, 'Missing ${ep.label} key');

    for (var attempt = 0;; attempt++) {
      final http.Response res;
      try {
        res = await _client
            .post(ep.uri, headers: _chatHeaders(ep.key), body: jsonEncode(body))
            .timeout(const Duration(minutes: 5));
      } on TimeoutException {
        if (attempt < 2) continue;
        rethrow;
      }

      final retryable = res.statusCode == 408 || res.statusCode == 429 || res.statusCode >= 500;
      if (retryable && attempt < 2 && !_isHtml(res)) {
        final after = int.tryParse(res.headers['retry-after'] ?? '');
        await Future<void>.delayed(Duration(seconds: after ?? (2 << attempt)));
        continue;
      }
      _throwIfChatError(res, ep.label);
      return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    }
  }

  static bool _isHtml(http.Response res) =>
      (res.headers['content-type'] ?? '').contains('text/html') ||
      utf8.decode(res.bodyBytes, allowMalformed: true).trimLeft().startsWith('<');

  /// Errors arrive as {"error": {"message", "code"}}, sometimes with HTTP 200
  /// (for example when an upstream provider fails).
  static void _throwIfChatError(http.Response res, String label) {
    final raw = utf8.decode(res.bodyBytes, allowMalformed: true);
    if (_isHtml(res)) {
      final blocked = raw.contains('Cloudflare') || raw.contains('cf-chl') || res.headers['cf-mitigated'] != null;
      throw AgentException(
        AgentErrorKind.endpoint,
        blocked
            ? '$label answered with a Cloudflare bot-check page (HTTP ${res.statusCode}) instead of an API '
                'response, so apps cannot use it. Ask the provider for an API address without the browser check.'
            : '$label answered with a web page (HTTP ${res.statusCode}) instead of an API response. '
                'Check the base URL in Settings.',
      );
    }
    Map? err;
    try {
      final j = jsonDecode(raw);
      if (j is Map && j['error'] is Map) err = j['error'] as Map;
      if (j is Map && j['error'] is String) err = {'message': j['error']};
    } catch (_) {
      if (res.statusCode == 200) {
        throw AgentException(AgentErrorKind.other, '$label sent an unreadable response.');
      }
    }
    if (res.statusCode == 200 && err == null) return;

    final code = int.tryParse('${err?['code'] ?? ''}') ?? res.statusCode;
    final message = '$label ${code == 200 ? '' : 'HTTP $code: '}${err?['message'] ?? raw}';
    switch (code) {
      case 401:
      case 403:
        throw AgentException(AgentErrorKind.auth, message);
      case 429:
        throw AgentException(AgentErrorKind.rateLimit, message);
      case 404:
        throw AgentException(AgentErrorKind.endpoint, message);
      default:
        throw AgentException(AgentErrorKind.other, message);
    }
  }

  /// Tiny request to check a key, endpoint and model.
  static Future<String?> testChat({
    required String label,
    required Uri uri,
    required String apiKey,
    required String model,
    http.Client? client,
  }) async {
    if (apiKey.trim().isEmpty) return 'No $label key entered.';
    if (model.trim().isEmpty) return 'Choose a model first.';
    final c = client ?? http.Client();
    try {
      final res = await c
          .post(uri,
              headers: _chatHeaders(apiKey.trim()),
              body: jsonEncode({
                'model': model.trim(),
                'max_tokens': 16,
                'messages': [
                  {'role': 'user', 'content': 'ping'}
                ],
              }))
          .timeout(const Duration(seconds: 40));
      _throwIfChatError(res, label);
      return null;
    } on AgentException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not reach ${uri.host}: $e';
    }
  }

  static Future<String?> testOpenRouter({required String apiKey, required String model}) => testChat(
        label: 'OpenRouter',
        uri: openRouterUri,
        apiKey: apiKey,
        model: model.trim().isEmpty ? SettingsStore.defaultOpenRouterModel : model,
      );

  static Future<String?> testCustom({
    required String baseUrl,
    required String apiKey,
    required String model,
  }) =>
      testChat(label: hostLabel(baseUrl), uri: chatCompletionsUri(baseUrl), apiKey: apiKey, model: model);

  /// Tool-capable models on OpenRouter (public list, no key needed).
  static Future<List<String>> openRouterModels({http.Client? client}) async {
    final c = client ?? http.Client();
    final res = await c
        .get(Uri.parse('https://openrouter.ai/api/v1/models'))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final data = ((jsonDecode(utf8.decode(res.bodyBytes)) as Map)['data'] as List?) ?? const [];
    final ids = <String>[
      for (final m in data.whereType<Map>())
        if (((m['supported_parameters'] as List?) ?? const []).contains('tools') &&
            !(m['id'] as String).endsWith(':batch'))
          m['id'] as String,
    ];
    ids.sort((a, b) {
      final pa = a.startsWith('anthropic/') ? 0 : 1, pb = b.startsWith('anthropic/') ? 0 : 1;
      return pa != pb ? pa - pb : a.compareTo(b);
    });
    return ids;
  }

  // -------------------------------------------------------------------------
  // Google Gemini (Interactions API, signed in with Google OAuth)
  // -------------------------------------------------------------------------

  /// `models/{model}:generateContent` — the stable Gemini endpoint that free
  /// AI Studio keys and OAuth tokens both support.
  static Uri geminiUri(String model) =>
      Uri.https('generativelanguage.googleapis.com', '/v1beta/models/${model.trim()}:generateContent');

  static Map<String, dynamic> _withoutAdditional(Map<String, dynamic> s) => {
        for (final e in s.entries)
          if (e.key != 'additionalProperties')
            e.key: e.value is Map<String, dynamic> ? _withoutAdditional(e.value as Map<String, dynamic>) : e.value,
      };

  static final List<Map<String, dynamic>> _geminiTools = [
    {
      'functionDeclarations': [
        for (final t in _tools)
          if (t['input_schema'] != null)
            {
              'name': t['name'],
              'description': t['description'],
              'parameters': _withoutAdditional(t['input_schema'] as Map<String, dynamic>),
            },
      ],
    },
  ];

  static Map<String, String> _googleHeaders(String token, String project) => {
        'content-type': 'application/json',
        'authorization': 'Bearer $token',
        if (project.trim().isNotEmpty) 'x-goog-user-project': project.trim(),
      };

  static Map<String, String> _googleKeyHeaders(String apiKey) => {
        'content-type': 'application/json',
        'x-goog-api-key': apiKey.trim(),
      };

  Future<AgentAnswer> _askGemini(
    String userText,
    AppLang lang,
    void Function(AgentStep step)? onStep,
  ) async {
    final model = googleModel().trim().isEmpty ? SettingsStore.defaultGoogleModel : googleModel().trim();
    final checkpoint = _gHistory.length;
    _gHistory.add({
      'role': 'user',
      'parts': [
        {'text': userText},
      ],
    });
    onStep?.call(const AgentStep(AgentStepKind.thinking));
    final system = '$_systemPrompt$_chatModeNote\n\nLanguage: ${lang.modelInstruction}';

    try {
      var text = '';
      for (var i = 0; i < _maxIterations; i++) {
        final res = await _postGemini(model, {
          'systemInstruction': {
            'parts': [
              {'text': system},
            ],
          },
          'contents': _gHistory,
          'tools': _geminiTools,
          'generationConfig': {'maxOutputTokens': 8192},
        });
        final candidates = (res['candidates'] as List?) ?? const [];
        final cand = candidates.isEmpty ? null : candidates.first as Map?;
        final content = cand?['content'] as Map?;
        if (content == null) {
          final block = (res['promptFeedback'] as Map?)?['blockReason'] ?? cand?['finishReason'];
          throw AgentException(AgentErrorKind.other, 'Gemini returned no answer${block != null ? ' ($block)' : ''}.');
        }
        // Keep the model turn exactly as returned (thought signatures included).
        final modelTurn = Map<String, dynamic>.from(content)..putIfAbsent('role', () => 'model');
        _gHistory.add(modelTurn);
        final parts = ((modelTurn['parts'] as List?) ?? const []).whereType<Map>().toList();
        final calls = [
          for (final p in parts)
            if (p['functionCall'] is Map) Map<String, dynamic>.from(p['functionCall'] as Map),
        ];
        if (calls.isEmpty) {
          text = _geminiText(parts);
          break;
        }
        final results = await Future.wait(calls.map((c) async {
          final args = c['args'];
          final input = args is Map ? Map<String, dynamic>.from(args) : <String, dynamic>{};
          final r = await _runTool({'id': c['id'] ?? c['name'], 'name': c['name'], 'input': input}, onStep);
          return <String, dynamic>{
            'functionResponse': {
              if (c['id'] != null) 'id': c['id'],
              'name': c['name'],
              'response': {'content': r['content']},
            },
          };
        }));
        _gHistory.add({'role': 'user', 'parts': results});
        onStep?.call(const AgentStep(AgentStepKind.composing));
      }
      final out = text.trim();
      return AgentAnswer(text: out, sources: _citedSources(out));
    } catch (e) {
      if (_gHistory.length > checkpoint) _gHistory.removeRange(checkpoint, _gHistory.length);
      if (e is AgentException) rethrow;
      if (e is GoogleAuthException) throw AgentException(AgentErrorKind.auth, e.message);
      if (e is TimeoutException || e is http.ClientException) {
        throw AgentException(AgentErrorKind.network, e.toString());
      }
      throw AgentException(AgentErrorKind.other, e.toString());
    }
  }

  /// Visible answer text (thought summaries are skipped).
  static String _geminiText(List<Map> parts) => [
        for (final p in parts)
          if (p['text'] is String && p['thought'] != true) p['text'] as String,
      ].join();

  Future<Map<String, dynamic>> _postGemini(String model, Map<String, dynamic> body) async {
    final apiKey = googleApiKey().trim();
    final getToken = googleToken;
    if (apiKey.isEmpty && getToken == null) {
      throw AgentException(AgentErrorKind.auth, 'Add a Gemini API key or sign in with Google in Settings.');
    }
    var token = apiKey.isEmpty ? await getToken!() : '';
    var refreshed = apiKey.isNotEmpty; // keys don't refresh
    for (var attempt = 0;; attempt++) {
      final http.Response res;
      try {
        res = await _client
            .post(geminiUri(model),
                headers: apiKey.isNotEmpty ? _googleKeyHeaders(apiKey) : _googleHeaders(token, googleProject()),
                body: jsonEncode(body))
            .timeout(const Duration(minutes: 3));
      } on TimeoutException {
        if (attempt < 1) continue;
        rethrow;
      }
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
      if (res.statusCode == 401 && !refreshed) {
        refreshed = true;
        token = await getToken!(forceRefresh: true);
        continue;
      }
      if (res.statusCode >= 500 && attempt < 2) {
        await Future<void>.delayed(Duration(seconds: 2 << attempt));
        continue;
      }
      throw _googleError(res);
    }
  }

  static AgentException _googleError(http.Response res) {
    final raw = utf8.decode(res.bodyBytes, allowMalformed: true);
    String message = raw;
    var reason = '';
    try {
      var j = jsonDecode(raw);
      if (j is List && j.isNotEmpty) j = j.first; // Google sometimes wraps errors in an array
      if (j is Map && j['error'] is Map) {
        message = '${j['error']['message'] ?? raw}';
        reason = '${((j['error']['details'] as List?)?.whereType<Map>().firstOrNull)?['reason'] ?? ''}';
      }
    } catch (_) {}
    if (reason == 'API_KEY_INVALID') {
      return AgentException(AgentErrorKind.auth, 'Google rejected the Gemini API key. Check it in Settings.');
    }
    if (res.statusCode == 429 && message.contains('limit: 0')) {
      return AgentException(AgentErrorKind.endpoint,
          'This model is not included in your free Gemini quota. Pick another model in Settings (for example gemini-3.8-flash).');
    }
    final text = 'Gemini HTTP ${res.statusCode}: $message';
    return switch (res.statusCode) {
      401 => AgentException(AgentErrorKind.auth, 'Your Google sign-in has expired. Sign in again in Settings.'),
      403 || 404 => AgentException(AgentErrorKind.endpoint, text),
      429 => AgentException(AgentErrorKind.rateLimit, text),
      _ => AgentException(AgentErrorKind.other, text),
    };
  }

  /// Tiny Gemini request to check the key or sign-in, project and model.
  static Future<String?> testGemini({
    String token = '',
    String apiKey = '',
    String project = '',
    required String model,
    http.Client? client,
  }) async {
    final c = client ?? http.Client();
    final m = model.trim().isEmpty ? SettingsStore.defaultGoogleModel : model.trim();
    try {
      final res = await c
          .post(geminiUri(m),
              headers: apiKey.trim().isNotEmpty ? _googleKeyHeaders(apiKey) : _googleHeaders(token, project),
              body: jsonEncode({
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': 'Reply with the word ok.'},
                    ],
                  },
                ],
              }))
          .timeout(const Duration(seconds: 60));
      if (res.statusCode == 200) return null;
      return _googleError(res).message;
    } catch (e) {
      return 'Could not reach Google: $e';
    }
  }

  /// Gemini models available to the signed-in account.
  static Future<List<String>> geminiModels({
    String token = '',
    String apiKey = '',
    String project = '',
    http.Client? client,
  }) async {
    final c = client ?? http.Client();
    final res = await c
        .get(Uri.https('generativelanguage.googleapis.com', '/v1beta/models', {'pageSize': '1000'}),
            headers: apiKey.trim().isNotEmpty ? _googleKeyHeaders(apiKey) : _googleHeaders(token, project))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) throw _googleError(res);
    final models = ((jsonDecode(utf8.decode(res.bodyBytes)) as Map)['models'] as List?) ?? const [];
    final ids = <String>[
      for (final m in models.whereType<Map>())
        if ((m['name'] as String? ?? '').contains('gemini') &&
            ((m['supportedGenerationMethods'] as List?) ?? const []).contains('generateContent'))
          (m['name'] as String).replaceFirst('models/', ''),
    ]..sort((a, b) => b.compareTo(a));
    return ids;
  }

  /// Models offered by a custom OpenAI-compatible gateway (`GET {base}/models`).
  static Future<List<String>> customModels({
    required String baseUrl,
    required String apiKey,
    http.Client? client,
  }) async {
    final c = client ?? http.Client();
    final res = await c
        .get(modelsUri(baseUrl), headers: {'authorization': 'Bearer ${apiKey.trim()}'})
        .timeout(const Duration(seconds: 30));
    _throwIfChatError(res, hostLabel(baseUrl));
    final data = ((jsonDecode(utf8.decode(res.bodyBytes)) as Map)['data'] as List?) ?? const [];
    final ids = [for (final m in data.whereType<Map>()) if (m['id'] is String) m['id'] as String]..sort();
    return ids;
  }

  // -------------------------------------------------------------------------
  // Request
  // -------------------------------------------------------------------------

  Map<String, dynamic> _requestBody(AppLang lang) => {
        'model': activeModel,
        'max_tokens': 16000,
        'system': '$_systemPrompt\n\nLanguage: ${lang.modelInstruction}',
        'output_config': {'effort': 'medium'},
        // On a safety-classifier decline, the API re-runs the request on a
        // fallback model chosen by refusal category.
        'fallbacks': 'default',
        'tools': _tools,
        'messages': _history,
      };

  Future<Map<String, dynamic>> _post(Map<String, dynamic> body) async {
    final key = apiKey().trim();
    if (key.isEmpty) {
      throw AgentException(AgentErrorKind.auth, 'Missing API key');
    }
    final uri = messagesUri(baseUrl());

    for (var attempt = 0;; attempt++) {
      final http.Response res;
      try {
        res = await _client
            .post(uri, headers: _headers(key), body: jsonEncode(body))
            .timeout(const Duration(minutes: 5));
      } on TimeoutException {
        if (attempt < 2) continue;
        rethrow;
      }

      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }

      final retryable = res.statusCode == 408 ||
          res.statusCode == 409 ||
          res.statusCode == 429 ||
          res.statusCode >= 500;
      if (retryable &&
          attempt < 2 &&
          res.headers['x-should-retry'] != 'false') {
        final after = int.tryParse(res.headers['retry-after'] ?? '');
        await Future<void>.delayed(
            Duration(seconds: after ?? (2 << attempt)));
        continue;
      }

      final info = _ApiError.parse(res, uri);

      // The account can't use this model: move to the next one and retry.
      if (info.isModelMissing && _modelIndex < models.length - 1) {
        _modelIndex++;
        body['model'] = activeModel;
        attempt = -1;
        continue;
      }

      final message = info.describe();
      if (!info.fromAnthropic) {
        throw AgentException(AgentErrorKind.endpoint, message);
      }
      switch (res.statusCode) {
        case 401:
        case 403:
          throw AgentException(AgentErrorKind.auth, message);
        case 429:
          throw AgentException(AgentErrorKind.rateLimit, message);
        default:
          throw AgentException(AgentErrorKind.other, message);
      }
    }
  }

  // -------------------------------------------------------------------------
  // Tools
  // -------------------------------------------------------------------------

  Future<Map<String, dynamic>> _runTool(
    Map<String, dynamic> call,
    void Function(AgentStep)? onStep,
  ) async {
    final id = call['id'];
    final input = (call['input'] as Map?) ?? const {};
    final query = (input['query'] as String? ?? '').trim();
    final requested = (input['max_results'] as num?)?.toInt() ?? 6;
    final max = requested.clamp(1, 8);

    Map<String, dynamic> result(String text, {bool error = false}) => {
          'type': 'tool_result',
          'tool_use_id': id,
          'content': text,
          if (error) 'is_error': true,
        };

    if (query.isEmpty) return result('Error: query must not be empty.', error: true);

    try {
      switch (call['name']) {
        case 'search_literature':
          onStep?.call(AgentStep(AgentStepKind.literature, query));
          return result(_format(await _literature.searchEuropePmc(query, max: max)));
        case 'search_clinical_trials':
          onStep?.call(AgentStep(AgentStepKind.trials, query));
          return result(
              _format(await _literature.searchClinicalTrials(query, max: max)));
        default:
          return result('Error: unknown tool ${call['name']}.', error: true);
      }
    } catch (e) {
      return result('Search failed: $e. Try again or rephrase the query.',
          error: true);
    }
  }

  String _format(List<ResearchRecord> records) {
    if (records.isEmpty) {
      return 'No results. Try broader or different English keywords.';
    }
    final b = StringBuffer();
    for (final r in records) {
      final label = 'S${++_sCounter}';
      final detail = [
        if (r.authors.isNotEmpty) r.authors,
        if (r.venue.isNotEmpty) r.venue,
        if (r.year.isNotEmpty) r.year,
      ].join(' · ');
      _sources[label] = SourceRef(
        label: label,
        title: r.title,
        url: r.url,
        detail: [
          if (r.authors.isNotEmpty) r.authors,
          if (r.venue.isNotEmpty) r.venue,
        ].join(' · '),
        kind: SourceRef.kindOf(r),
        year: r.year,
      );
      b
        ..writeln('[$label] ${r.title}')
        ..writeln('  $detail')
        ..writeln('  Type: ${r.kind.isEmpty ? 'n/a' : r.kind} | ${r.identifier} | ${r.origin}')
        ..writeln('  Summary: ${r.summary.isEmpty ? '(no abstract)' : r.summary}')
        ..writeln();
    }
    return b.toString();
  }

  // -------------------------------------------------------------------------
  // Output
  // -------------------------------------------------------------------------

  String _composeText(List<Map<String, dynamic>> blocks) {
    final b = StringBuffer();
    for (final block in blocks) {
      if (block['type'] != 'text') continue;
      b.write(block['text'] as String? ?? '');
      final citations = (block['citations'] as List?) ?? const [];
      final labels = <String>{};
      for (final c in citations.whereType<Map>()) {
        final url = c['url'] as String?;
        if (url == null) continue;
        final label = _webLabels.putIfAbsent(url, () {
          final l = 'W${_webLabels.length + 1}';
          _sources[l] = SourceRef(
            label: l,
            title: (c['title'] as String?)?.trim().isNotEmpty == true
                ? c['title'] as String
                : url,
            url: url,
            detail: (Uri.tryParse(url)?.host ?? '').replaceFirst('www.', ''),
            kind: SourceKind.web,
          );
          return l;
        });
        labels.add(label);
      }
      if (labels.isNotEmpty) b.write(' ${labels.map((l) => '[$l]').join()}');
    }
    return b.toString();
  }

  /// Sources actually cited in [text], in order of first citation.
  List<SourceRef> _citedSources(String text) {
    final seen = <String>{};
    final out = <SourceRef>[];
    for (final m in RegExp(r'\[([^\]]+)\]').allMatches(text)) {
      for (final token in m.group(1)!.split(RegExp(r'[,;\s]+'))) {
        final src = _sources[token.trim()];
        if (src != null && seen.add(src.label)) out.add(src);
      }
    }
    return out;
  }

  static final List<Map<String, dynamic>> _tools = [
    {
      'name': 'search_literature',
      'description':
          'Search peer-reviewed biomedical, psychiatric and psychological '
              'literature in Europe PMC (covers all of PubMed/MEDLINE, PubMed '
              'Central and preprints). Returns titles, authors, journal, year, '
              'publication type, abstract and a citation label like [S4]. Use '
              'concise English keyword queries; quotes and AND/OR work. Call it '
              'several times with different queries for broad questions.',
      'input_schema': {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description': 'English search query, e.g. psilocybin AND '
                '"treatment-resistant depression" AND randomized',
          },
          'max_results': {
            'type': 'integer',
            'description': 'How many records to return, 1 to 8.',
          },
        },
        'required': ['query', 'max_results'],
        'additionalProperties': false,
      },
      'strict': true,
    },
    {
      'name': 'search_clinical_trials',
      'description':
          'Search the ClinicalTrials.gov registry (NIH/NLM) for registered '
              'clinical trials: phase, status, enrollment, sponsor and summary. '
              'Use for questions about ongoing, recruiting or completed trials.',
      'input_schema': {
        'type': 'object',
        'properties': {
          'query': {
            'type': 'string',
            'description': 'English search terms, e.g. psilocybin anorexia',
          },
          'max_results': {
            'type': 'integer',
            'description': 'How many trials to return, 1 to 8.',
          },
        },
        'required': ['query', 'max_results'],
        'additionalProperties': false,
      },
      'strict': true,
    },
    {
      'type': 'web_search_20260209',
      'name': 'web_search',
      'max_uses': 3,
      'allowed_domains': [
        'pubmed.ncbi.nlm.nih.gov',
        'ncbi.nlm.nih.gov',
        'nih.gov',
        'europepmc.org',
        'clinicaltrials.gov',
        'who.int',
        'cochranelibrary.com',
        'nature.com',
        'science.org',
        'cell.com',
        'pnas.org',
        'thelancet.com',
        'nejm.org',
        'jamanetwork.com',
        'bmj.com',
        'sciencedirect.com',
        'springer.com',
        'wiley.com',
        'sagepub.com',
        'tandfonline.com',
        'frontiersin.org',
        'plos.org',
        'mdpi.com',
        'oup.com',
        'cambridge.org',
        'psychiatryonline.org',
        'apa.org',
        'biorxiv.org',
        'medrxiv.org',
        'psyarxiv.com',
        'osf.io',
        'doi.org',
      ],
    },
  ];

  static const _systemPrompt = '''
You are PsycheExplorer, a research assistant inside a mobile and desktop app. Your answers are shown in a chat and read aloud by an animated head made of molecules.

SCOPE. You discuss only scientific research on:
1. Psychedelics and related compounds: psilocybin, LSD, DMT and ayahuasca, 5-MeO-DMT, mescaline, MDMA, ketamine and esketamine, ibogaine, salvinorin A, and similar. Pharmacology, neuroscience, clinical trials, history of research, risks, safety and harm-reduction findings, policy research.
2. Mental health: depression, anxiety, PTSD, addiction, OCD, eating disorders, end-of-life distress, psychosis, wellbeing; treatments, psychotherapy and neuroscience.
3. Spirituality as studied scientifically: mystical and religious experience, meditation and contemplative practice, mindfulness, prayer, spirituality and health, consciousness, near-death experiences.
If a request falls outside these topics, do not answer it and do not call tools. Say kindly, in one or two sentences, that you only cover these three areas, and suggest a related question you can help with. Greetings and questions about what you can do are fine.

EVIDENCE. Base every factual claim on research you retrieved in this conversation with your tools; never answer a substantive question from memory alone. Search first: use search_literature (several focused queries for broad questions, and look for systematic reviews and meta-analyses), search_clinical_trials for registered trials, and web_search only when those databases are not enough (it is limited to scholarly and public-health sites). Never invent studies, authors, numbers or links. Cite inline with the labels the tools give you, like [S3] or [S2][S5]; web search citations are attached automatically. Say what kind of evidence it is (meta-analysis, randomized trial, open-label pilot, observational study, preprint), give sample sizes and key limitations when they matter, and say plainly when evidence is preliminary, mixed or missing.

SAFETY. You are not a clinician. Do not give personal medical advice, dosing instructions for non-clinical use, or instructions for obtaining, growing or synthesizing controlled substances. You may report what studies did and found, including doses used in trials, for educational purposes, and summarize harm-reduction research. Mention important risks and contraindications when relevant (for example psychosis or bipolar history, lithium, serotonergic interactions, cardiovascular risk). If someone seems to be in crisis or at risk of harming themselves, respond with warmth first, urge them to contact local emergency services or a crisis line now, and keep research secondary.

STYLE. Be clear and warm. Keep answers to about 120 to 250 words unless the user asks for more depth. Use plain paragraphs and, when helpful, short bullet lists starting with "- ". Use **bold** sparingly. No tables, no headings, and no raw URLs in the text: the app lists the cited sources under your answer. Send search queries to tools in English whatever language you answer in.''';
}
