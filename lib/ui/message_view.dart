import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../services/research_agent.dart';
import '../state/chat_controller.dart';
import 'logo.dart';
import 'theme.dart';

Future<void> openSource(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.message,
    required this.strings,
    required this.onReplay,
    required this.onOpenSettings,
  });

  final ChatMessage message;
  final Strings strings;
  final VoidCallback onReplay;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return switch (message.sender) {
      Sender.user => _UserMessage(text: message.text),
      Sender.system => _Notice(
          message: message, strings: strings, onOpenSettings: onOpenSettings),
      Sender.assistant =>
        _AssistantMessage(message: message, strings: strings, onReplay: onReplay),
    };
  }
}

class _UserMessage extends StatelessWidget {
  const _UserMessage({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 20, left: 48),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            color: Tokens.surfaceHigh,
            border: Border.all(color: Tokens.border),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(Tokens.rLg),
              topRight: Radius.circular(Tokens.rLg),
              bottomLeft: Radius.circular(Tokens.rLg),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: SelectableText(text, style: const TextStyle(fontSize: 15, height: 1.45)),
        ),
      ),
    );
  }
}

class _AssistantMessage extends StatefulWidget {
  const _AssistantMessage({
    required this.message,
    required this.strings,
    required this.onReplay,
  });

  final ChatMessage message;
  final Strings strings;
  final VoidCallback onReplay;

  @override
  State<_AssistantMessage> createState() => _AssistantMessageState();
}

class _AssistantMessageState extends State<_AssistantMessage> {
  bool _showSteps = false;
  bool _allSources = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final s = widget.strings;
    final sources = m.sources;
    final shown = _allSources ? sources : sources.take(3).toList();
    final byLabel = {for (final src in sources) src.label: src};

    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // byline
        Row(children: [
          const LogoMark(size: 22),
          const SizedBox(width: 10),
          Text(s.appTitle,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          if (m.steps.isNotEmpty) ...[
            const SizedBox(width: 10),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => setState(() => _showSteps = !_showSteps),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Eyebrow(s.researchedN(m.steps.length)),
                  Icon(_showSteps ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 15, color: Tokens.textFaint),
                ]),
              ),
            ),
          ],
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 32, top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: _showSteps
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: StepList(steps: m.steps, strings: s),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            RichAnswer(text: m.text, sources: byLabel),
            if (sources.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(children: [
                Eyebrow('${s.sources} · ${sources.length}'),
                const Spacer(),
                if (sources.length > 3)
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 28),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => setState(() => _allSources = !_allSources),
                    child: Text(_allSources ? '−' : '+${sources.length - 3}'),
                  ),
              ]),
              const SizedBox(height: 8),
              for (final src in shown) ...[
                SourceCard(source: src, strings: s),
                const SizedBox(height: 8),
              ],
            ],
            const SizedBox(height: 4),
            Row(children: [
              _ActionIcon(
                icon: Icons.graphic_eq_rounded,
                tooltip: s.replay,
                onTap: widget.onReplay,
              ),
              _ActionIcon(
                icon: Icons.content_copy_rounded,
                tooltip: s.copy,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: _plainWithSources(m)));
                  messenger.showSnackBar(SnackBar(
                    content: Text(s.copied),
                    duration: const Duration(seconds: 2),
                    width: 260,
                  ));
                },
              ),
            ]),
          ]),
        ),
      ]),
    );
  }

  String _plainWithSources(ChatMessage m) {
    final b = StringBuffer(m.text.replaceAll('**', ''));
    if (m.sources.isNotEmpty) {
      b.writeln('\n');
      for (final src in m.sources) {
        b.writeln('[${src.label}] ${src.title}. ${src.detail} ${src.year}. ${src.url}');
      }
    }
    return b.toString().trim();
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        iconSize: 17,
        icon: Icon(icon, color: Tokens.textFaint),
      );
}

/// Compact source card: label, title, type badge, year and venue.
class SourceCard extends StatefulWidget {
  const SourceCard({super.key, required this.source, required this.strings});
  final SourceRef source;
  final Strings strings;

  @override
  State<SourceCard> createState() => _SourceCardState();
}

class _SourceCardState extends State<SourceCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final src = widget.source;
    final s = widget.strings;
    final (kindLabel, kindColor) = switch (src.kind) {
      SourceKind.review => (s.kindReview, Tokens.accent),
      SourceKind.trial => (s.kindTrial, Tokens.violet),
      SourceKind.preprint => (s.kindPreprint, const Color(0xFFF2C46D)),
      SourceKind.web => (s.kindWeb, Tokens.textMuted),
      SourceKind.paper => (s.kindPaper, const Color(0xFF7FB6FF)),
    };
    final meta = [if (src.year.isNotEmpty) src.year, if (src.detail.isNotEmpty) src.detail].join(' · ');

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: _hover ? Tokens.surfaceHigh : Tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.rMd),
          side: BorderSide(color: _hover ? Tokens.borderStrong : Tokens.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Tokens.rMd),
          onTap: () => openSource(src.url),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _LabelChip(src.label),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(src.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, height: 1.35, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 5),
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: kindColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(kindLabel.toUpperCase(),
                          style: TextStyle(
                              fontFamily: Tokens.mono,
                              fontSize: 9.5,
                              letterSpacing: 0.5,
                              fontWeight: FontWeight.w500,
                              color: kindColor)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Tokens.textFaint)),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(width: 8),
              Icon(Icons.north_east_rounded, size: 15, color: _hover ? Tokens.accent : Tokens.textFaint),
            ]),
          ),
        ),
      ),
    );
  }
}

class _LabelChip extends StatelessWidget {
  const _LabelChip(this.label, {this.small = false});
  final String label;
  final bool small;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 5 : 6, vertical: small ? 0.5 : 2),
        decoration: BoxDecoration(
          color: Tokens.accentDim,
          borderRadius: BorderRadius.circular(small ? 4 : 5),
        ),
        child: Text(label,
            style: TextStyle(
                fontFamily: Tokens.mono,
                fontSize: small ? 10 : 11,
                fontWeight: FontWeight.w500,
                color: Tokens.accent,
                height: small ? 1.35 : null)),
      );
}

/// Renders the answer format: paragraphs, "- " bullets, **bold**, and
/// citation labels like [S2] as tappable chips.
class RichAnswer extends StatelessWidget {
  const RichAnswer({super.key, required this.text, this.sources = const {}});

  final String text;
  final Map<String, SourceRef> sources;

  static final _inline = RegExp(r'\*\*(.+?)\*\*|\[((?:[SW]\d+[,;\s]*)+)\]');
  static const _base = TextStyle(fontSize: 15.5, height: 1.62, color: Tokens.text);

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    var pendingGap = false;
    for (final raw in text.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        pendingGap = children.isNotEmpty;
        continue;
      }
      if (pendingGap) {
        children.add(const SizedBox(height: 12));
        pendingGap = false;
      }
      final bullet = RegExp(r'^\s*[-•*]\s+').firstMatch(line);
      final content = bullet == null ? line : line.substring(bullet.end);
      final span = TextSpan(style: _base, children: _spans(content));
      children.add(bullet == null
          ? Text.rich(span)
          : Padding(
              padding: const EdgeInsets.only(top: 3, bottom: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 5,
                  height: 5,
                  margin: const EdgeInsets.only(top: 11, right: 12, left: 2),
                  decoration: const BoxDecoration(color: Tokens.accent, shape: BoxShape.circle),
                ),
                Expanded(child: Text.rich(span)),
              ]),
            ));
    }
    return SelectionArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  List<InlineSpan> _spans(String s) {
    final out = <InlineSpan>[];
    var last = 0;
    for (final m in _inline.allMatches(s)) {
      if (m.start > last) out.add(TextSpan(text: s.substring(last, m.start)));
      if (m.group(1) != null) {
        out.add(TextSpan(
            text: m.group(1),
            style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white)));
      } else {
        final labels = m.group(2)!.split(RegExp(r'[,;\s]+')).where((e) => e.isNotEmpty);
        for (final l in labels) {
          final src = sources[l];
          out.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.only(left: 3),
              child: Tooltip(
                message: src?.title ?? l,
                child: MouseRegion(
                  cursor: src == null ? MouseCursor.defer : SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: src == null ? null : () => openSource(src.url),
                    child: _LabelChip(l, small: true),
                  ),
                ),
              ),
            ),
          ));
        }
      }
      last = m.end;
    }
    if (last < s.length) out.add(TextSpan(text: s.substring(last)));
    return out;
  }
}

/// List of searches performed for an answer.
class StepList extends StatelessWidget {
  const StepList({
    super.key,
    required this.steps,
    required this.strings,
    this.activeLast = false,
  });

  final List<AgentStep> steps;
  final Strings strings;
  final bool activeLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Tokens.bgRaised,
        borderRadius: BorderRadius.circular(Tokens.rMd),
        border: Border.all(color: Tokens.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < steps.length; i++)
          Padding(
            padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 9),
            child: StepRow(
              step: steps[i],
              strings: strings,
              active: activeLast && i == steps.length - 1,
            ),
          ),
      ]),
    );
  }
}

class StepRow extends StatelessWidget {
  const StepRow({super.key, required this.step, required this.strings, this.active = false});
  final AgentStep step;
  final Strings strings;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final (icon, label) = switch (step.kind) {
      AgentStepKind.literature => (Icons.menu_book_rounded, strings.stepLit),
      AgentStepKind.trials => (Icons.biotech_rounded, strings.stepTrials),
      AgentStepKind.web => (Icons.travel_explore_rounded, strings.stepWeb),
      _ => (Icons.edit_note_rounded, strings.stepWriting),
    };
    return Row(children: [
      SizedBox(
        width: 16,
        height: 16,
        child: active
            ? const CircularProgressIndicator(strokeWidth: 1.6, color: Tokens.accent)
            : const Icon(Icons.check_rounded, size: 16, color: Tokens.accent),
      ),
      const SizedBox(width: 10),
      Icon(icon, size: 15, color: Tokens.textFaint),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 12.5, color: Tokens.textMuted)),
      if (step.query.isNotEmpty) ...[
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            step.query,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: Tokens.mono, fontSize: 11.5, color: Tokens.text),
          ),
        ),
      ] else
        const Spacer(),
    ]);
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.message,
    required this.strings,
    required this.onOpenSettings,
  });

  final ChatMessage message;
  final Strings strings;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: Tokens.dangerDim,
          borderRadius: BorderRadius.circular(Tokens.rMd),
          border: Border.all(color: Tokens.danger.withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          const Icon(Icons.error_outline_rounded, size: 18, color: Tokens.danger),
          const SizedBox(width: 12),
          Expanded(child: Text(message.text, style: const TextStyle(fontSize: 13.5, height: 1.4))),
          if (message.offerSettings)
            TextButton(
              onPressed: onOpenSettings,
              child: Text(strings.openSettings, style: const TextStyle(color: Tokens.text)),
            ),
        ]),
      ),
    );
  }
}
