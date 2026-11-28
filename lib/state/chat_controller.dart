import 'package:flutter/foundation.dart';

import '../head/head_controller.dart';
import '../l10n/strings.dart';
import '../services/google_session.dart';
import '../services/research_agent.dart';
import '../services/settings_store.dart';
import '../services/speech_service.dart';

enum Sender { user, assistant, system }

class ChatMessage {
  ChatMessage(
    this.sender,
    this.text, {
    this.sources = const [],
    this.steps = const [],
    this.isError = false,
    this.offerSettings = false,
    this.lang,
  });

  final Sender sender;
  final String text;
  final List<SourceRef> sources;

  /// Searches made while researching this answer.
  final List<AgentStep> steps;
  final bool isError;

  /// Show an "Open settings" action (key or URL problems).
  final bool offerSettings;

  /// Language the answer was written in (for replaying speech).
  final AppLang? lang;
}

class ChatController extends ChangeNotifier {
  ChatController({required this.settings, required this.head})
      : speech = SpeechService(head),
        google = GoogleSession(settings) {
    agent = ResearchAgent(
      googleToken: google.accessToken,
      googleApiKey: () => settings.googleApiKey,
      googleProject: () => settings.googleProject,
      googleModel: () => settings.googleModel,
      apiKey: () => settings.apiKey,
      baseUrl: () => settings.baseUrl,
      provider: () => settings.provider,
      openRouterKey: () => settings.openRouterKey,
      openRouterModel: () => settings.openRouterModel,
      customKey: () => settings.customKey,
      customBaseUrl: () => settings.customBaseUrl,
      customModel: () => settings.customModel,
    );
  }

  final SettingsStore settings;
  final HeadController head;
  final SpeechService speech;
  final GoogleSession google;
  late final ResearchAgent agent;

  final List<ChatMessage> messages = [];
  bool busy = false;

  /// Searches made so far in the turn being researched.
  final List<AgentStep> liveSteps = [];

  /// Latest phase of the current turn (thinking / searching / composing).
  AgentStepKind? phase;

  Strings get s => Strings(settings.lang);

  /// Short status line for the head stage.
  String? get status {
    if (!busy) return head.mood == HeadMood.speaking ? s.statusSpeaking : null;
    final last = liveSteps.isEmpty ? null : liveSteps.last;
    return switch (phase) {
      AgentStepKind.literature => s.statusSearchLit(last?.query ?? ''),
      AgentStepKind.trials => s.statusSearchTrials(last?.query ?? ''),
      AgentStepKind.web => s.statusSearchWeb,
      AgentStepKind.composing => s.statusComposing,
      _ => s.statusThinking,
    };
  }

  Future<void> send(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || busy) return;
    await speech.stop();

    messages.add(ChatMessage(Sender.user, text));
    if (!settings.hasKey) {
      messages.add(ChatMessage(Sender.system, s.needKey, isError: true, offerSettings: true));
      notifyListeners();
      return;
    }

    final lang = settings.lang;
    busy = true;
    phase = AgentStepKind.thinking;
    liveSteps.clear();
    head.mood = HeadMood.thinking;
    notifyListeners();

    try {
      final answer = await agent.ask(text, lang, onStep: (step) {
        phase = step.kind;
        if (step.query.isNotEmpty &&
            (step.kind == AgentStepKind.literature ||
                step.kind == AgentStepKind.trials ||
                step.kind == AgentStepKind.web)) {
          liveSteps.add(step);
        }
        notifyListeners();
      });
      final body = answer.refused ? s.refusal : answer.text;
      messages.add(ChatMessage(
        Sender.assistant,
        body,
        sources: answer.sources,
        steps: List.of(liveSteps),
        lang: lang,
      ));
      _finish();
      if (settings.voice && !answer.refused) {
        speech.speak(body, lang);
      }
    } on AgentException catch (e) {
      final msg = switch (e.kind) {
        AgentErrorKind.auth => s.errAuth,
        AgentErrorKind.rateLimit => s.errRate,
        AgentErrorKind.network => s.errNetwork,
        AgentErrorKind.endpoint || AgentErrorKind.other => s.errGeneric(e.message),
      };
      messages.add(ChatMessage(Sender.system, msg,
          isError: true,
          offerSettings: e.kind == AgentErrorKind.auth || e.kind == AgentErrorKind.endpoint));
      _finish();
    }
  }

  void _finish() {
    busy = false;
    phase = null;
    liveSteps.clear();
    head.mood = HeadMood.idle;
    notifyListeners();
  }

  Future<void> replay(ChatMessage m) =>
      speech.speak(m.text, m.lang ?? settings.lang);

  Future<void> stopSpeaking() async {
    await speech.stop();
    notifyListeners();
  }

  /// Signs out of Google (revoking access) and erases all local data.
  Future<void> deleteAccountData() async {
    await speech.stop();
    try {
      await google.signOut();
    } catch (_) {
      // revoking is best effort; local data is erased regardless
    }
    agent.reset();
    messages.clear();
    await settings.deleteAccountData();
    notifyListeners();
  }

  Future<void> newConversation() async {
    if (busy) return;
    await speech.stop();
    agent.reset();
    messages.clear();
    notifyListeners();
  }
}
