import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../services/google_auth.dart';
import '../services/google_session.dart';
import '../services/research_agent.dart';
import '../services/settings_store.dart';
import 'language_switch.dart';
import 'logo.dart';
import 'privacy_dialog.dart';
import 'theme.dart';

/// Opens settings as a bottom sheet on phones and a dialog on wide screens.
Future<void> showSettings(BuildContext context, SettingsStore settings, GoogleSession google,
    Future<void> Function() deleteData) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  if (wide) {
    return showDialog(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: _SettingsBody(settings: settings, google: google, deleteData: deleteData, padding: const EdgeInsets.fromLTRB(24, 22, 24, 20)),
        ),
      ),
    );
  }
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Tokens.rXl)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _SettingsBody(settings: settings, google: google, deleteData: deleteData, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20)),
    ),
  );
}

class _SettingsBody extends StatefulWidget {
  const _SettingsBody({required this.settings, required this.google, required this.deleteData, required this.padding});
  final SettingsStore settings;
  final GoogleSession google;
  final Future<void> Function() deleteData;
  final EdgeInsets padding;

  @override
  State<_SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<_SettingsBody> {
  late final _key = TextEditingController(text: widget.settings.apiKey);
  late final _base = TextEditingController(text: widget.settings.baseUrl);
  late final _orKey = TextEditingController(text: widget.settings.openRouterKey);
  late final _orModel = TextEditingController(text: widget.settings.openRouterModel);
  late final _cBase = TextEditingController(text: widget.settings.customBaseUrl);
  late final _cKey = TextEditingController(text: widget.settings.customKey);
  late final _cModel = TextEditingController(text: widget.settings.customModel);
  late final _gId = TextEditingController(text: widget.settings.googleClientId);
  late final _gSecret = TextEditingController(text: widget.settings.googleClientSecret);
  late final _gProject = TextEditingController(text: widget.settings.googleProject);
  late final _gModel = TextEditingController(text: widget.settings.googleModel);
  late final _gKey = TextEditingController(text: widget.settings.googleApiKey);
  bool _gBusy = false;
  String? _gError;
  late ApiProvider _provider = widget.settings.provider;
  late AppLang _lang = widget.settings.lang;
  late bool _voice = widget.settings.voice;
  bool _obscure = true;
  bool _testing = false;
  bool _testOk = false;
  String? _testResult;

  bool get _isOr => _provider == ApiProvider.openRouter;
  bool get _isCustom => _provider == ApiProvider.custom;
  bool get _isGoogle => _provider == ApiProvider.google;

  Future<void> _storeGoogleConfig() => widget.settings.setGoogleConfig(
        clientId: _gId.text, clientSecret: _gSecret.text, project: _gProject.text, model: _gModel.text);

  Future<void> _googleSignIn() async {
    await _storeGoogleConfig();
    setState(() {
      _gBusy = true;
      _gError = null;
    });
    try {
      await widget.google.signIn();
    } on GoogleAuthException catch (e) {
      _gError = e.message;
    } catch (e) {
      _gError = '$e';
    }
    if (mounted) setState(() => _gBusy = false);
  }

  Future<void> _confirmDelete() async {
    final s = Strings(_lang);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteConfirmTitle),
        content: Text(s.deleteDataHelp),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Tokens.danger, foregroundColor: const Color(0xFF2A0710)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.deleteConfirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await widget.deleteData();
    if (!mounted) return;
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(s.deleted), width: 300));
  }

  Future<void> _googleSignOut() async {
    await widget.google.signOut();
    if (mounted) setState(() {});
  }

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final problem = switch (_provider) {
      ApiProvider.openRouter => await ResearchAgent.testOpenRouter(apiKey: _orKey.text, model: _orModel.text),
      ApiProvider.custom => await ResearchAgent.testCustom(
          baseUrl: _cBase.text, apiKey: _cKey.text, model: _cModel.text),
      ApiProvider.anthropic => await ResearchAgent.testConnection(apiKey: _key.text, baseUrl: _base.text),
      ApiProvider.google => await _testGoogle(),
    };
    if (!mounted) return;
    final s = Strings(_lang);
    setState(() {
      _testing = false;
      _testOk = problem == null || problem.startsWith('Connected');
      _testResult = problem ?? s.connectionOk;
    });
  }

  Future<String?> _testGoogle() async {
    await _storeGoogleConfig();
    if (_gKey.text.trim().isNotEmpty) {
      return ResearchAgent.testGemini(apiKey: _gKey.text, model: _gModel.text);
    }
    try {
      final token = await widget.google.accessToken();
      return await ResearchAgent.testGemini(token: token, project: _gProject.text, model: _gModel.text);
    } on GoogleAuthException catch (e) {
      return e.message;
    }
  }

  Future<void> _browseModels() async {
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _ModelPicker(
        strings: Strings(_lang),
        current: _modelField.text,
        load: switch (_provider) {
          ApiProvider.custom => () => ResearchAgent.customModels(baseUrl: _cBase.text, apiKey: _cKey.text),
          ApiProvider.google => () async {
              await _storeGoogleConfig();
              if (_gKey.text.trim().isNotEmpty) return ResearchAgent.geminiModels(apiKey: _gKey.text);
              final token = await widget.google.accessToken();
              return ResearchAgent.geminiModels(token: token, project: _gProject.text);
            },
          _ => ResearchAgent.openRouterModels,
        },
      ),
    );
    if (picked != null) setState(() => _modelField.text = picked);
  }

  TextEditingController get _modelField => switch (_provider) {
        ApiProvider.custom => _cModel,
        ApiProvider.google => _gModel,
        _ => _orModel,
      };

  @override
  void dispose() {
    _key.dispose();
    _base.dispose();
    _orKey.dispose();
    _orModel.dispose();
    _cBase.dispose();
    _cKey.dispose();
    _cModel.dispose();
    _gId.dispose();
    _gSecret.dispose();
    _gProject.dispose();
    _gModel.dispose();
    _gKey.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final st = widget.settings;
    await st.setApiKey(_key.text);
    await st.setBaseUrl(_base.text);
    await st.setOpenRouterKey(_orKey.text);
    await st.setOpenRouterModel(_orModel.text);
    await st.setCustom(key: _cKey.text, baseUrl: _cBase.text, model: _cModel.text);
    await _storeGoogleConfig();
    await st.setGoogleApiKey(_gKey.text);
    await st.setProvider(_provider);
    await st.setVoice(_voice);
    await st.setLang(_lang);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = Strings(_lang);
    final t = Theme.of(context).textTheme;
    final hasKey = _isGoogle
        ? (widget.settings.googleSignedIn || _gKey.text.trim().isNotEmpty)
        : (_isCustom ? _cKey : _isOr ? _orKey : _key).text.trim().isNotEmpty;
    const mono = TextStyle(fontFamily: Tokens.mono, fontSize: 13.5);

    Widget keyField(TextEditingController c, String label, String hint) => TextField(
          controller: c,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          style: mono,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            helperText: s.apiKeyHelp,
            prefixIcon: const Icon(Icons.key_rounded, size: 18),
            suffixIcon: IconButton(
              icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        );

    return SingleChildScrollView(
      padding: widget.padding,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const LogoMark(size: 30),
          const SizedBox(width: 12),
          Expanded(child: Text(s.settings, style: t.headlineSmall)),
          IconButton(
            tooltip: s.cancel,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ]),
        const SizedBox(height: 22),

        // --- Connection -----------------------------------------------------
        Row(children: [
          Eyebrow(s.connection),
          const Spacer(),
          _StatusBadge(
              ok: hasKey,
              text: _isGoogle
                  ? (hasKey ? s.googleConnected : s.googleNotConnected)
                  : (hasKey ? s.keySet : s.keyMissing)),
        ]),
        const SizedBox(height: 10),
        _ProviderSwitch(
          customHost: ResearchAgent.hostLabel(_cBase.text),
          value: _provider,
          onChanged: (p) => setState(() {
            _provider = p;
            _testResult = null;
          }),
        ),
        const SizedBox(height: 14),
        if (_provider == ApiProvider.anthropic) ...[
          keyField(_key, s.apiKey, 'sk-ant-…'),
          const SizedBox(height: 14),
          TextField(
            controller: _base,
            autocorrect: false,
            keyboardType: TextInputType.url,
            style: mono,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.baseUrl,
              prefixIcon: const Icon(Icons.dns_rounded, size: 18),
              suffixIcon: _base.text.trim() == SettingsStore.defaultBaseUrl
                  ? null
                  : IconButton(
                      tooltip: s.resetUrl,
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      onPressed: () => setState(() => _base.text = SettingsStore.defaultBaseUrl),
                    ),
            ),
          ),
        ] else if (_isCustom) ...[
          TextField(
            controller: _cBase,
            autocorrect: false,
            keyboardType: TextInputType.url,
            style: mono,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.customBaseUrl,
              hintText: SettingsStore.defaultCustomBaseUrl,
              prefixIcon: const Icon(Icons.dns_rounded, size: 18),
              suffixIcon: _cBase.text.trim() == SettingsStore.defaultCustomBaseUrl
                  ? null
                  : IconButton(
                      tooltip: s.resetUrl,
                      icon: const Icon(Icons.restart_alt_rounded, size: 18),
                      onPressed: () => setState(() => _cBase.text = SettingsStore.defaultCustomBaseUrl),
                    ),
            ),
          ),
          const SizedBox(height: 14),
          keyField(_cKey, s.customKey, 'sk-…'),
          const SizedBox(height: 14),
          TextField(
            controller: _cModel,
            autocorrect: false,
            style: mono,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.model,
              hintText: 'claude-opus-5-5',
              prefixIcon: const Icon(Icons.memory_rounded, size: 18),
              suffixIcon: IconButton(
                tooltip: s.browseModels,
                icon: const Icon(Icons.manage_search_rounded, size: 20),
                onPressed: _browseModels,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(s.customNote, style: const TextStyle(fontSize: 12, color: Tokens.textFaint, height: 1.4)),
        ] else if (_isGoogle) ...[
          keyField(_gKey, s.geminiKey, 'AIza…'),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: Tokens.accent, padding: const EdgeInsets.symmetric(horizontal: 6)),
              onPressed: () => launchUrl(Uri.parse('https://aistudio.google.com/apikey'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: Text(s.getGeminiKey),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            const Expanded(child: Divider()),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Eyebrow(s.orSignIn)),
            const Expanded(child: Divider()),
          ]),
          const SizedBox(height: 10),
          _GooglePanel(
            strings: s,
            settings: widget.settings,
            busy: _gBusy,
            error: _gError,
            configured: _gId.text.trim().isNotEmpty && _gSecret.text.trim().isNotEmpty && _gProject.text.trim().isNotEmpty,
            onSignIn: _googleSignIn,
            onSignOut: _googleSignOut,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _gModel,
            autocorrect: false,
            style: mono,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.model,
              hintText: SettingsStore.defaultGoogleModel,
              prefixIcon: const Icon(Icons.memory_rounded, size: 18),
              suffixIcon: IconButton(
                tooltip: s.browseModels,
                icon: const Icon(Icons.manage_search_rounded, size: 20),
                onPressed: widget.settings.googleSignedIn || _gKey.text.trim().isNotEmpty ? _browseModels : null,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in const ['gemini-4-neon', 'gemini-4-carbon', 'gemini-4-argon', 'gemini-3.8-flash'])
              _ModelChip(
                label: m,
                selected: _gModel.text.trim() == m,
                onTap: () => setState(() => _gModel.text = m),
              ),
          ]),
          const SizedBox(height: 10),
          Text(s.googleNote, style: const TextStyle(fontSize: 12, color: Tokens.textFaint, height: 1.4)),
          const SizedBox(height: 6),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 4),
              initiallyExpanded: false,
              leading: const Icon(Icons.build_circle_outlined, size: 18, color: Tokens.textMuted),
              title: Text(s.googleSetup, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              children: [
                Text(s.googleSetupHelp, style: const TextStyle(fontSize: 12, color: Tokens.textFaint, height: 1.45)),
                const SizedBox(height: 12),
                TextField(
                  controller: _gId,
                  autocorrect: false,
                  style: mono,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.googleClientId, hintText: '…apps.googleusercontent.com'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _gSecret,
                  autocorrect: false,
                  obscureText: _obscure,
                  style: mono,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.googleClientSecret, hintText: 'GOCSPX-…'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _gProject,
                  autocorrect: false,
                  style: mono,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.googleProject, hintText: 'my-project-123456'),
                ),
              ],
            ),
          ),
        ] else ...[
          keyField(_orKey, s.openRouterKey, 'sk-or-…'),
          const SizedBox(height: 14),
          TextField(
            controller: _orModel,
            autocorrect: false,
            style: mono,
            decoration: InputDecoration(
              labelText: s.model,
              hintText: SettingsStore.defaultOpenRouterModel,
              prefixIcon: const Icon(Icons.memory_rounded, size: 18),
              suffixIcon: IconButton(
                tooltip: s.browseModels,
                icon: const Icon(Icons.manage_search_rounded, size: 20),
                onPressed: _browseModels,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in const [
              'anthropic/claude-opus-5.5',
              'anthropic/claude-sonnet-5.5',
              'anthropic/claude-haiku-5.5',
            ])
              _ModelChip(
                label: m.replaceFirst('anthropic/', ''),
                selected: _orModel.text.trim() == m,
                onTap: () => setState(() => _orModel.text = m),
              ),
          ]),
          const SizedBox(height: 10),
          Text(s.openRouterNote, style: const TextStyle(fontSize: 12, color: Tokens.textFaint, height: 1.4)),
        ],
        const SizedBox(height: 12),
        Row(children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Tokens.text,
              side: const BorderSide(color: Tokens.borderStrong),
              minimumSize: const Size(0, 38),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rMd)),
            ),
            onPressed: _testing ? null : _test,
            icon: _testing
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.6))
                : const Icon(Icons.network_check_rounded, size: 17),
            label: Text(_testing ? s.testing : s.testConnection),
          ),
        ]),
        if (_testResult != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _testOk ? Tokens.accentDim : Tokens.dangerDim,
              borderRadius: BorderRadius.circular(Tokens.rMd),
              border: Border.all(color: (_testOk ? Tokens.accent : Tokens.danger).withValues(alpha: 0.35)),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(_testOk ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                  size: 18, color: _testOk ? Tokens.accent : Tokens.danger),
              const SizedBox(width: 10),
              Expanded(child: SelectableText(_testResult!, style: const TextStyle(fontSize: 12.5, height: 1.4))),
            ]),
          ),
        ],
        const SizedBox(height: 26),

        // --- Preferences ----------------------------------------------------
        Eyebrow(s.preferences),
        const SizedBox(height: 10),
        _Row(
          icon: Icons.translate_rounded,
          title: s.language,
          subtitle: _lang.label,
          trailing: LanguageSwitch(value: _lang, onChanged: (l) => setState(() => _lang = l)),
        ),
        const SizedBox(height: 8),
        _Row(
          icon: Icons.graphic_eq_rounded,
          title: s.voice,
          subtitle: s.voiceHelp,
          trailing: Switch(value: _voice, onChanged: (v) => setState(() => _voice = v)),
        ),
        const SizedBox(height: 24),

        FilledButton(onPressed: _save, child: Text(s.save)),
        const SizedBox(height: 10),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Tokens.danger),
          onPressed: _confirmDelete,
          icon: const Icon(Icons.delete_forever_rounded, size: 18),
          label: Text(s.deleteData),
        ),
        TextButton.icon(
          onPressed: () => showPrivacyPolicy(context, _lang),
          icon: const Icon(Icons.privacy_tip_outlined, size: 18),
          label: Text(s.privacyPolicy),
        ),
        const SizedBox(height: 16),
        Text(
          _isGoogle
              ? 'Google · ${_gModel.text.trim().isEmpty ? SettingsStore.defaultGoogleModel : _gModel.text.trim()} · Europe PMC · ClinicalTrials.gov'
              : _isCustom
              ? '${ResearchAgent.hostLabel(_cBase.text)} · ${_cModel.text.trim().isEmpty ? '—' : _cModel.text.trim()} · Europe PMC · ClinicalTrials.gov'
              : _isOr
              ? 'OpenRouter · ${_orModel.text.trim().isEmpty ? SettingsStore.defaultOpenRouterModel : _orModel.text.trim()} · Europe PMC · ClinicalTrials.gov'
              : 'Anthropic · ${ResearchAgent.model} · Europe PMC · ClinicalTrials.gov',
          textAlign: TextAlign.center,
          style: t.labelSmall,
        ),
      ]),
    );
  }
}

class _ProviderSwitch extends StatelessWidget {
  const _ProviderSwitch({required this.value, required this.onChanged, required this.customHost});
  final ApiProvider value;
  final String customHost;
  final ValueChanged<ApiProvider> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(ApiProvider p, String label, String sub) {
      final sel = p == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(p),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                color: sel ? Tokens.surfaceHigh : Colors.transparent,
                borderRadius: BorderRadius.circular(Tokens.rSm + 1),
                border: Border.all(color: sel ? Tokens.accent.withValues(alpha: 0.5) : Colors.transparent),
              ),
              child: Column(children: [
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: sel ? Tokens.text : Tokens.textMuted)),
                const SizedBox(height: 2),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: Tokens.mono,
                        fontSize: 9.5,
                        color: sel ? Tokens.accent : Tokens.textFaint)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Tokens.bg,
        borderRadius: BorderRadius.circular(Tokens.rMd),
        border: Border.all(color: Tokens.border),
      ),
      child: Column(children: [
        Row(children: [
          seg(ApiProvider.anthropic, 'Anthropic', 'api.anthropic.com'),
          const SizedBox(width: 4),
          seg(ApiProvider.openRouter, 'OpenRouter', 'openrouter.ai'),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          seg(ApiProvider.google, 'Google Gemini', 'sign in with Google'),
          const SizedBox(width: 4),
          seg(ApiProvider.custom, customHost.contains('apinex') ? 'Apinex' : 'Custom', customHost),
        ]),
      ]),
    );
  }
}

/// Google account status with a "Sign in with Google" / "Sign out" action.
class _GooglePanel extends StatelessWidget {
  const _GooglePanel({
    required this.strings,
    required this.settings,
    required this.busy,
    required this.error,
    required this.configured,
    required this.onSignIn,
    required this.onSignOut,
  });

  final Strings strings;
  final SettingsStore settings;
  final bool busy;
  final String? error;
  final bool configured;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        final signedIn = settings.googleSignedIn;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Tokens.surface,
            borderRadius: BorderRadius.circular(Tokens.rMd),
            border: Border.all(color: signedIn ? Tokens.accent.withValues(alpha: 0.35) : Tokens.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (signedIn)
              Row(children: [
                const _GoogleG(size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.googleConnected, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    if (settings.googleEmail.isNotEmpty)
                      Text(settings.googleEmail,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: Tokens.textMuted)),
                  ]),
                ),
                TextButton(onPressed: onSignOut, child: Text(s.googleSignOut)),
              ])
            else
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1F1F1F),
                  disabledBackgroundColor: Tokens.surfaceHigh,
                  minimumSize: const Size(0, 46),
                ),
                onPressed: busy || !configured ? null : onSignIn,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (busy)
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    const _GoogleG(size: 18),
                  const SizedBox(width: 10),
                  Text(busy ? s.googleWaiting : s.googleSignIn),
                ]),
              ),
            if (!configured && !signedIn) ...[
              const SizedBox(height: 8),
              Text(s.googleNeedsSetup,
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: Tokens.textFaint)),
            ],
            if (error != null) ...[
              const SizedBox(height: 10),
              SelectableText(error!, style: const TextStyle(fontSize: 12.5, color: Tokens.danger, height: 1.4)),
            ],
          ]),
        );
      },
    );
  }
}

/// Simple four-colour "G" mark drawn with arcs (no bundled logo asset).
class _GoogleG extends StatelessWidget {
  const _GoogleG({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GPainter());
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: r * 0.78);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.36;
    const deg = 3.14159265 / 180;
    void arc(double start, double sweep, Color c) =>
        canvas.drawArc(rect, start * deg, sweep * deg, false, p..color = c);
    arc(-40, -95, const Color(0xFFEA4335)); // red, top
    arc(-135, -90, const Color(0xFFFBBC05)); // yellow, left
    arc(135, -100, const Color(0xFF34A853)); // green, bottom
    arc(35, -75, const Color(0xFF4285F4)); // blue, right
    canvas.drawLine(
      Offset(size.width / 2, size.height / 2),
      Offset(rect.right + p.strokeWidth / 2, size.height / 2),
      p..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ModelChip extends StatelessWidget {
  const _ModelChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? Tokens.accentDim : Tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.rSm),
          side: BorderSide(color: selected ? Tokens.accent.withValues(alpha: 0.5) : Tokens.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Tokens.rSm),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(label,
                style: TextStyle(
                    fontFamily: Tokens.mono,
                    fontSize: 11.5,
                    color: selected ? Tokens.accent : Tokens.textMuted)),
          ),
        ),
      );
}

/// Searchable list of OpenRouter models that support tool calling.
class _ModelPicker extends StatefulWidget {
  const _ModelPicker({required this.strings, required this.current, required this.load});
  final Strings strings;
  final String current;
  final Future<List<String>> Function() load;

  @override
  State<_ModelPicker> createState() => _ModelPickerState();
}

class _ModelPickerState extends State<_ModelPicker> {
  late final Future<List<String>> _models = widget.load();
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Column(children: [
            TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v.toLowerCase()),
              decoration: InputDecoration(
                hintText: s.searchModels,
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<List<String>>(
                future: _models,
                builder: (context, snap) {
                  if (snap.hasError) {
                    final err = snap.error;
                    return Center(
                        child: Text(err is AgentException ? err.message : s.errNetwork,
                            textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.4)));
                  }
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                  }
                  final list = snap.data!.where((m) => m.toLowerCase().contains(_q)).toList();
                  return ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final m = list[i];
                      final sel = m == widget.current.trim();
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.rSm)),
                        selected: sel,
                        selectedTileColor: Tokens.accentDim,
                        title: Text(m,
                            style: TextStyle(
                                fontFamily: Tokens.mono,
                                fontSize: 12.5,
                                color: sel ? Tokens.accent : Tokens.text)),
                        onTap: () => Navigator.of(context).pop(m),
                      );
                    },
                  );
                },
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(s.cancel)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.subtitle, required this.trailing});
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Tokens.surface,
        borderRadius: BorderRadius.circular(Tokens.rMd),
        border: Border.all(color: Tokens.border),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: Tokens.textMuted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: Tokens.textFaint)),
          ]),
        ),
        const SizedBox(width: 10),
        trailing,
      ]),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.ok, required this.text});
  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = ok ? Tokens.accent : Tokens.textFaint;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 6, height: 6, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(text, style: TextStyle(fontSize: 12, color: c)),
    ]);
  }
}
