import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'dart:ui' as ui;

import 'package:psyche_explorer/head/head_controller.dart';
import 'package:psyche_explorer/head/head_model.dart';
import 'package:psyche_explorer/head/head_painter.dart';
import 'package:psyche_explorer/l10n/strings.dart';
import 'package:psyche_explorer/services/literature_service.dart';
import 'package:psyche_explorer/services/research_agent.dart';
import 'package:psyche_explorer/services/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:psyche_explorer/services/speech_service.dart';

void main() {
  group('Serbian transliteration', () {
    test('Latin to Cyrillic handles digraphs and keeps brand names', () {
      expect(latinToCyrillic('Ljubav, njiva, džep'), 'Љубав, њива, џеп');
      expect(latinToCyrillic('Pretražujem PubMed'), 'Претражујем PubMed');
    });

    test('Cyrillic to Latin round-trips', () {
      expect(cyrillicToLatin('Љубав и џеп'), 'Ljubav i džep');
    });

    test('every UI string exists in all languages', () {
      for (final l in AppLang.values) {
        final s = Strings(l);
        expect(s.starters, hasLength(4));
        expect(s.needKey, isNotEmpty);
      }
      expect(Strings(AppLang.srCyrl).sources, 'Извори');
    });
  });

  test('speech text drops citations and markdown', () {
    final out = SpeechService.prepareForSpeech(
        '**Psilocybin** reduced symptoms [S1][S2].\n- Small trial [W1]', AppLang.en);
    expect(out, 'Psilocybin reduced symptoms.\nSmall trial');
  });

  test('head model builds a sculpted molecular face', () {
    final sw = Stopwatch()..start();
    final m = HeadModel.build();
    // ignore: avoid_print
    print('head: ${m.count} atoms, ${m.bondCount} bonds, built in ${sw.elapsedMilliseconds} ms');
    expect(m.count, inInclusiveRange(700, 2200));
    expect(m.bondCount, greaterThan(m.count ~/ 2 * 2 - 1));
    expect(m.role.where((r) => r == AtomRole.pupil.index), hasLength(2));
    expect(m.role.where((r) => r == AtomRole.hydrogen.index).length, greaterThan(50));
    // no atom has more than four bonds (carbon valence)
    final deg = List<int>.filled(m.count, 0);
    for (final i in m.bonds) {
      deg[i]++;
    }
    expect(deg.reduce((a, b) => a > b ? a : b), lessThanOrEqualTo(4));
    // the face points forward: nose tip is the front-most region
    expect(HeadModel.surfaceZ(0, -0.25), greaterThan(HeadModel.surfaceZ(0.3, -0.25)));
    expect(m.molecules.map((e) => e.name), containsAll(['DMT', 'Psilocybin', 'Serotonin']));
  });

  testWidgets('neurons fire and relay signals, more while thinking', (tester) async {
    await tester.runAsync(() async {
      final model = HeadModel.build();
      int firings(HeadMood mood) {
        final r = HeadRenderer(model);
        final c = HeadController()..mood = mood;
        for (var i = 0; i < 180; i++) {
          c.tick(1 / 60);
          r.paint(ui.Canvas(ui.PictureRecorder()), const ui.Size(400, 400), c);
        }
        return r.fired;
      }

      final idle = firings(HeadMood.idle), thinking = firings(HeadMood.thinking);
      // spontaneous spikes ~1.5/s over 3 s; relays make firings outnumber them
      expect(idle, greaterThan(5));
      expect(thinking, greaterThan(idle * 3));
    });
  });

  test('deleting account data erases keys and settings, and stays erased', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    var s = await SettingsStore.load();
    await s.setOpenRouterKey('sk-or-x');
    await s.setGoogleApiKey('AIza-x');
    await s.setProvider(ApiProvider.openRouter);
    await s.setLang(AppLang.srCyrl);
    await s.deleteAccountData();
    expect(s.openRouterKey, isEmpty);
    expect(s.googleApiKey, isEmpty);
    expect(s.provider, ApiProvider.anthropic);
    expect(s.hasKey, isFalse);
    // a fresh load (next app launch) finds nothing either
    s = await SettingsStore.load();
    expect(s.lang, AppLang.en);
    expect(s.provider, ApiProvider.anthropic);
  });

  testWidgets('privacy policies are bundled in both languages', (tester) async {
    for (final f in ['PRIVACY.md', 'PRIVACY.sr.md']) {
      final text = await rootBundle.loadString(f);
      expect(text, contains('Europe PMC'), reason: f);
    }
  });

  test('parses Europe PMC records into PubMed links', () {
    final body = jsonEncode({
      'resultList': {
        'result': [
          {
            'id': '123',
            'source': 'MED',
            'pmid': '123',
            'title': 'Psilocybin for <i>depression</i>',
            'authorString': 'Smith A, Jones B, Lee C, Kim D.',
            'pubYear': '2022',
            'abstractText': 'Background...',
            'journalInfo': {
              'journal': {'title': 'NEJM'}
            },
          }
        ]
      }
    });
    final r = LiteratureService.parseEuropePmc(body).single;
    expect(r.url, 'https://pubmed.ncbi.nlm.nih.gov/123/');
    expect(r.title, 'Psilocybin for depression');
    expect(r.authors, 'Smith A, Jones B, Lee C et al.');
  });

  test('base URL is normalized to the Messages endpoint', () {
    for (final input in [
      'https://api.anthropic.com',
      'https://api.anthropic.com/',
      'api.anthropic.com',
      'https://api.anthropic.com/v1',
      'https://api.anthropic.com/v1/messages',
      '',
    ]) {
      expect(ResearchAgent.messagesUri(input).toString(), 'https://api.anthropic.com/v1/messages',
          reason: input);
    }
  });

  test('falls back to the next model when one is not available', () async {
    final seen = <String>[];
    final client = MockClient((req) async {
      final model = (jsonDecode(req.body) as Map)['model'] as String;
      seen.add(model);
      if (model == 'claude-opus-5-5') {
        return http.Response(
            jsonEncode({
              'type': 'error',
              'error': {'type': 'not_found_error', 'message': 'model: claude-opus-5-5'}
            }),
            404);
      }
      return http.Response(
          jsonEncode({
            'stop_reason': 'end_turn',
            'content': [
              {'type': 'text', 'text': 'Hello.'}
            ]
          }),
          200);
    });
    final agent = ResearchAgent(apiKey: () => 'k', baseUrl: () => '', client: client);
    final a = await agent.ask('hi', AppLang.en);
    expect(a.text, 'Hello.');
    expect(seen, ['claude-opus-5-5', 'claude-sonnet-5-5']);
  });

  test('a 404 from a non-Anthropic server is reported as an endpoint problem', () async {
    final client = MockClient((_) async => http.Response('{"detail":"Not Found"}', 404));
    final agent = ResearchAgent(apiKey: () => 'k', baseUrl: () => 'https://example.test', client: client);
    await expectLater(
      agent.ask('hi', AppLang.en),
      throwsA(isA<AgentException>()
          .having((e) => e.kind, 'kind', AgentErrorKind.endpoint)
          .having((e) => e.message, 'message', contains('example.test/v1/messages'))),
    );
  });

  test('OpenRouter mode runs the tool loop in OpenAI format', () async {
    var calls = 0;
    final client = MockClient((req) async {
      if (req.url.host == 'www.ebi.ac.uk') {
        return http.Response(
            jsonEncode({
              'resultList': {
                'result': [
                  {'id': '7', 'source': 'MED', 'pmid': '7', 'title': 'Meditation study', 'pubYear': '2020'}
                ]
              }
            }),
            200);
      }
      expect(req.url.toString(), 'https://openrouter.ai/api/v1/chat/completions');
      expect(req.headers['authorization'], 'Bearer or-key');
      final body = jsonDecode(req.body) as Map;
      expect(body['model'], 'anthropic/claude-sonnet-5.5');
      final msgs = body['messages'] as List;
      expect(msgs.first['role'], 'system');
      expect((body['tools'] as List).map((t) => t['function']['name']),
          ['search_literature', 'search_clinical_trials']);
      calls++;
      if (calls == 1) {
        return http.Response(
            jsonEncode({
              'choices': [
                {
                  'finish_reason': 'tool_calls',
                  'message': {
                    'role': 'assistant',
                    'content': null,
                    'tool_calls': [
                      {
                        'id': 'call_1',
                        'type': 'function',
                        'function': {
                          'name': 'search_literature',
                          'arguments': '{"query":"meditation brain","max_results":2}'
                        }
                      }
                    ]
                  }
                }
              ]
            }),
            200);
      }
      expect(msgs.last['role'], 'tool');
      expect(msgs.last['tool_call_id'], 'call_1');
      expect(msgs.last['content'], contains('[S1] Meditation study'));
      return http.Response(
          jsonEncode({
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {'role': 'assistant', 'content': 'It changes attention networks [S1].'}
              }
            ]
          }),
          200);
    });
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.openRouter,
      openRouterKey: () => 'or-key',
      openRouterModel: () => 'anthropic/claude-sonnet-5.5',
      client: client,
      literature: LiteratureService(client: client),
    );
    final a = await agent.ask('What happens in the brain during meditation?', AppLang.en);
    expect(a.text, 'It changes attention networks [S1].');
    expect(a.sources.single.url, 'https://pubmed.ncbi.nlm.nih.gov/7/');
  });

  test('custom gateway URLs resolve to chat/completions and models', () {
    expect(ResearchAgent.chatCompletionsUri('https://api.apinex.bond/v1').toString(),
        'https://api.apinex.bond/v1/chat/completions');
    expect(ResearchAgent.chatCompletionsUri('api.apinex.bond/v1/').toString(),
        'https://api.apinex.bond/v1/chat/completions');
    expect(ResearchAgent.chatCompletionsUri('https://api.apinex.bond/v1/chat/completions').toString(),
        'https://api.apinex.bond/v1/chat/completions');
    expect(ResearchAgent.modelsUri('https://api.apinex.bond/v1').toString(),
        'https://api.apinex.bond/v1/models');
  });

  test('custom provider talks to the configured gateway', () async {
    final client = MockClient((req) async {
      expect(req.url.toString(), 'https://api.apinex.bond/v1/chat/completions');
      expect(req.headers['authorization'], 'Bearer gw-key');
      expect((jsonDecode(req.body) as Map)['model'], 'claude-opus-5-5');
      return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'I only cover psychedelics, mental health and spirituality.'}
              }
            ]
          }),
          200);
    });
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.custom,
      customKey: () => 'gw-key',
      customBaseUrl: () => 'https://api.apinex.bond/v1',
      customModel: () => 'claude-opus-5-5',
      client: client,
    );
    final a = await agent.ask('Who won the football match?', AppLang.en);
    expect(a.text, contains('only cover'));
  });

  test('a Cloudflare bot-check page is reported clearly', () async {
    final client = MockClient((_) async => http.Response(
        '<!DOCTYPE html><html><head><title>Attention Required! | Cloudflare</title></head></html>', 403,
        headers: {'content-type': 'text/html; charset=UTF-8'}));
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.custom,
      customKey: () => 'gw-key',
      customModel: () => 'm',
      client: client,
    );
    await expectLater(
      agent.ask('hi', AppLang.en),
      throwsA(isA<AgentException>()
          .having((e) => e.kind, 'kind', AgentErrorKind.endpoint)
          .having((e) => e.message, 'message', contains('Cloudflare'))),
    );
  });

  test('Gemini runs tools through generateContent with a Google token', () async {
    var calls = 0, refreshed = 0;
    final client = MockClient((req) async {
      if (req.url.host == 'www.ebi.ac.uk') {
        return http.Response(
            jsonEncode({
              'resultList': {
                'result': [
                  {'id': '5', 'source': 'MED', 'pmid': '5', 'title': 'Psilocybin trial', 'pubYear': '2022'}
                ]
              }
            }),
            200);
      }
      expect(req.url.toString(),
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-4-neon:generateContent');
      expect(req.headers['x-goog-user-project'], 'my-project');
      final body = jsonDecode(req.body) as Map;
      final decl = (body['tools'] as List).single['functionDeclarations'] as List;
      expect(decl.map((d) => d['name']), ['search_literature', 'search_clinical_trials']);
      expect(decl.first['parameters'].containsKey('additionalProperties'), isFalse);
      expect(body['systemInstruction']['parts'][0]['text'], contains('PsycheExplorer'));
      calls++;
      if (calls == 1) {
        // expired token → app refreshes once and retries
        expect(req.headers['authorization'], 'Bearer old');
        return http.Response('{"error":{"code":401,"message":"expired"}}', 401);
      }
      expect(req.headers['authorization'], 'Bearer fresh');
      final contents = body['contents'] as List;
      if (calls == 2) {
        expect(contents.single['role'], 'user');
        return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'role': 'model',
                    'parts': [
                      {
                        'functionCall': {
                          'name': 'search_literature',
                          'args': {'query': 'psilocybin depression', 'max_results': 2}
                        },
                        'thoughtSignature': 'sig123'
                      }
                    ]
                  }
                }
              ]
            }),
            200);
      }
      // model turn echoed back with its thought signature, then our result
      expect(contents[1]['parts'][0]['thoughtSignature'], 'sig123');
      final fr = contents.last['parts'][0]['functionResponse'];
      expect(fr['name'], 'search_literature');
      expect(fr['response']['content'], contains('[S1] Psilocybin trial'));
      return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'role': 'model',
                  'parts': [
                    {'text': 'thinking...', 'thought': true},
                    {'text': 'A trial found benefits [S1].'}
                  ]
                }
              }
            ]
          }),
          200);
    });
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.google,
      googleToken: ({bool forceRefresh = false}) async {
        if (forceRefresh) refreshed++;
        return refreshed > 0 ? 'fresh' : 'old';
      },
      googleProject: () => 'my-project',
      googleModel: () => 'gemini-4-neon',
      client: client,
      literature: LiteratureService(client: client),
    );
    final a = await agent.ask('Does psilocybin help depression?', AppLang.en);
    expect(a.text, 'A trial found benefits [S1].');
    expect(a.sources.single.url, 'https://pubmed.ncbi.nlm.nih.gov/5/');
    expect(refreshed, 1);
  });

  test('Gemini with an AI Studio key uses x-goog-api-key and no sign-in', () async {
    final client = MockClient((req) async {
      expect(req.headers['x-goog-api-key'], 'AIza-test');
      expect(req.headers.containsKey('authorization'), isFalse);
      expect(req.headers.containsKey('x-goog-user-project'), isFalse);
      return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'role': 'model',
                  'parts': [
                    {'text': 'Hello.'}
                  ]
                }
              }
            ]
          }),
          200);
    });
    var tokenAsked = false;
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.google,
      googleApiKey: () => 'AIza-test',
      googleToken: ({bool forceRefresh = false}) async {
        tokenAsked = true;
        return 'unused';
      },
      client: client,
    );
    final a = await agent.ask('hi', AppLang.en);
    expect(a.text, 'Hello.');
    expect(tokenAsked, isFalse);
  });

  test('a free-tier "limit: 0" quota error suggests another model', () async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({
          'error': {
            'code': 429,
            'message': 'Quota exceeded for metric: generate_content_free_tier_requests, limit: 0, model: gemini-4-neon',
            'status': 'RESOURCE_EXHAUSTED'
          }
        }),
        429));
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.google,
      googleApiKey: () => 'AIza-test',
      client: client,
    );
    await expectLater(
      agent.ask('hi', AppLang.en),
      throwsA(isA<AgentException>().having((e) => e.message, 'message', contains('gemini-3.8-flash'))),
    );
  });

  test('OpenRouter errors sent with HTTP 200 are surfaced', () async {
    final client = MockClient((_) async => http.Response(
        jsonEncode({
          'error': {'code': 402, 'message': 'Insufficient credits'}
        }),
        200));
    final agent = ResearchAgent(
      apiKey: () => '',
      baseUrl: () => '',
      provider: () => ApiProvider.openRouter,
      openRouterKey: () => 'or-key',
      client: client,
    );
    await expectLater(
      agent.ask('hi', AppLang.en),
      throwsA(isA<AgentException>().having((e) => e.message, 'message', contains('Insufficient credits'))),
    );
  });

  test('agent runs a literature tool round and returns cited sources', () async {
    var calls = 0;
    final client = MockClient((req) async {
      if (req.url.host == 'www.ebi.ac.uk') {
        return http.Response(
            jsonEncode({
              'resultList': {
                'result': [
                  {'id': '9', 'source': 'MED', 'pmid': '9', 'title': 'Trial', 'pubYear': '2021'}
                ]
              }
            }),
            200);
      }
      calls++;
      final body = jsonDecode(req.body) as Map;
      expect(req.headers['x-api-key'], 'k');
      expect(body['model'], 'claude-opus-5-5');
      if (calls == 1) {
        return http.Response(
            jsonEncode({
              'stop_reason': 'tool_use',
              'content': [
                {
                  'type': 'tool_use',
                  'id': 't1',
                  'name': 'search_literature',
                  'input': {'query': 'psilocybin', 'max_results': 3}
                }
              ]
            }),
            200);
      }
      final msgs = body['messages'] as List;
      expect((msgs.last['content'] as List).first['type'], 'tool_result');
      return http.Response(
          jsonEncode({
            'stop_reason': 'end_turn',
            'content': [
              {'type': 'text', 'text': 'It helped [S1].'}
            ]
          }),
          200);
    });
    final agent = ResearchAgent(
      apiKey: () => 'k',
      baseUrl: () => 'https://api.example.test',
      client: client,
      literature: LiteratureService(client: client),
    );
    final a = await agent.ask('Does psilocybin help depression?', AppLang.en);
    expect(a.text, 'It helped [S1].');
    expect(a.sources.single.url, 'https://pubmed.ncbi.nlm.nih.gov/9/');
  });
}
