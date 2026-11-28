import 'package:material_ui/material_ui.dart';

import '../head/head_controller.dart';
import '../l10n/strings.dart';
import '../services/settings_store.dart';
import '../state/chat_controller.dart';
import 'composer.dart';
import 'empty_state.dart';
import 'head_stage.dart';
import 'language_switch.dart';
import 'logo.dart';
import '../services/research_agent.dart';
import 'message_view.dart';
import 'privacy_dialog.dart';
import 'research_progress.dart';
import 'settings_sheet.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.chat,
    required this.head,
  });

  final SettingsStore settings;
  final ChatController chat;
  final HeadController head;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  int _lastSignature = 0;

  ChatController get chat => widget.chat;
  SettingsStore get settings => widget.settings;

  @override
  void initState() {
    super.initState();
    chat.addListener(_autoScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!settings.hasKey) _openSettings();
    });
  }

  @override
  void dispose() {
    chat.removeListener(_autoScroll);
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _autoScroll() {
    final sig = chat.messages.length * 100 + chat.liveSteps.length + (chat.busy ? 1 : 0);
    if (sig == _lastSignature) return;
    _lastSignature = sig;
    // Follow new content only if the reader is already near the bottom, or
    // has just sent a message — don't yank them away from an older answer.
    final justSent = chat.messages.isNotEmpty && chat.messages.last.sender == Sender.user;
    final nearBottom = !_scroll.hasClients || _scroll.position.extentAfter < 240;
    if (!justSent && !nearBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
      }
    });
  }

  Future<void> _send([String? text]) async {
    final t = text ?? _input.text;
    if (t.trim().isEmpty || chat.busy) return;
    if (settings.hasKey && !settings.aiConsent && !await _askConsent()) return;
    _input.clear();
    chat.send(t);
  }

  /// One-time notice naming who receives the user's questions.
  Future<bool> _askConsent() async {
    final s = Strings(settings.lang);
    final provider = switch (settings.provider) {
      ApiProvider.anthropic => 'Anthropic',
      ApiProvider.openRouter => 'OpenRouter',
      ApiProvider.google => 'Google (Gemini)',
      ApiProvider.custom => ResearchAgent.hostLabel(settings.customBaseUrl),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.consentTitle),
        content: Text(s.consentBody(provider), style: const TextStyle(height: 1.45)),
        actions: [
          TextButton(
              onPressed: () => showPrivacyPolicy(ctx, settings.lang), child: Text(s.privacyPolicy)),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.consentAgree)),
        ],
      ),
    );
    if (ok == true) await settings.setAiConsent();
    return ok == true;
  }

  Future<void> _openSettings() => showSettings(context, settings, chat.google, chat.deleteAccountData);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([chat, settings, widget.head.moodListenable]),
      builder: (context, _) {
        final s = Strings(settings.lang);
        return Scaffold(
          body: SafeArea(
            child: LayoutBuilder(builder: (context, box) {
              final wide = box.maxWidth >= 1000;
              final compact = box.maxWidth < 440;
              return Column(children: [
                _Header(
                  strings: s,
                  settings: settings,
                  compact: compact,
                  showScope: wide && (chat.messages.isNotEmpty || chat.busy),
                  canReset: chat.messages.isNotEmpty && !chat.busy,
                  onNew: chat.newConversation,
                  onSettings: _openSettings,
                ),
                Expanded(child: wide ? _wideBody(s, box) : _narrowBody(s, box)),
              ]);
            }),
          ),
        );
      },
    );
  }

  Widget _stage(Strings s, {required bool compact}) => HeadStage(
        head: widget.head,
        chat: chat,
        settings: settings,
        strings: s,
        compact: compact,
      );

  Widget _wideBody(Strings s, BoxConstraints box) {
    final stageW = (box.maxWidth * 0.36).clamp(380.0, 540.0);
    return Row(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
        child: SizedBox(width: stageW, child: _stage(s, compact: false)),
      ),
      Expanded(child: _chatColumn(s)),
    ]);
  }

  Widget _narrowBody(Strings s, BoxConstraints box) {
    final started = chat.messages.isNotEmpty || chat.busy;
    final full = (box.maxHeight * 0.34).clamp(210.0, 320.0);
    return Column(children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        height: started ? 170 : full,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: _stage(s, compact: true),
      ),
      Expanded(child: _chatColumn(s)),
    ]);
  }

  Widget _chatColumn(Strings s) {
    final empty = chat.messages.isEmpty && !chat.busy;
    return Column(children: [
      Expanded(
        child: empty
            ? EmptyState(
                strings: s,
                hasKey: settings.hasKey,
                onAsk: _send,
                onOpenSettings: _openSettings,
              )
            : Scrollbar(
                controller: _scroll,
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                  itemCount: chat.messages.length + (chat.busy ? 1 : 0),
                  itemBuilder: (context, i) {
                    final Widget child = i < chat.messages.length
                        ? MessageView(
                            message: chat.messages[i],
                            strings: s,
                            onReplay: () => chat.replay(chat.messages[i]),
                            onOpenSettings: _openSettings,
                          )
                        : ResearchProgress(
                            strings: s, steps: chat.liveSteps, phase: chat.phase);
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: child,
                      ),
                    );
                  },
                ),
              ),
      ),
      Composer(
        controller: _input,
        focusNode: _focus,
        strings: s,
        busy: chat.busy,
        onSend: _send,
      ),
    ]);
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.strings,
    required this.settings,
    required this.compact,
    required this.showScope,
    required this.canReset,
    required this.onNew,
    required this.onSettings,
  });

  final Strings strings;
  final SettingsStore settings;
  final bool compact;
  final bool showScope;
  final bool canReset;
  final VoidCallback onNew;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
      decoration: const BoxDecoration(
        color: Tokens.bg,
        border: Border(bottom: BorderSide(color: Tokens.border)),
      ),
      child: Row(children: [
        const LogoMark(size: 26),
        const SizedBox(width: 10),
        Text(strings.appTitle, style: t.titleMedium?.copyWith(fontSize: 16, letterSpacing: -0.3)),
        if (showScope) ...[
          Container(
            width: 1,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: Tokens.border,
          ),
          Flexible(child: Eyebrow(strings.scope)),
        ],
        const Spacer(),
        LanguageSwitch(
          value: settings.lang,
          onChanged: settings.setLang,
          compact: compact,
        ),
        const SizedBox(width: 6),
        IconButton(
          tooltip: strings.newChat,
          onPressed: canReset ? onNew : null,
          icon: const Icon(Icons.edit_square, size: 20),
        ),
        IconButton(
          tooltip: strings.settings,
          onPressed: onSettings,
          icon: const Icon(Icons.tune_rounded, size: 20),
        ),
      ]),
    );
  }
}
