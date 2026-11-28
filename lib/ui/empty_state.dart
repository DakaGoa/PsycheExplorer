import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import 'theme.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.strings,
    required this.hasKey,
    required this.onAsk,
    required this.onOpenSettings,
  });

  final Strings strings;
  final bool hasKey;
  final ValueChanged<String> onAsk;
  final VoidCallback onOpenSettings;

  static const _icons = [
    Icons.science_outlined,
    Icons.healing_outlined,
    Icons.psychology_outlined,
    Icons.self_improvement_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return LayoutBuilder(builder: (context, box) {
      final twoCol = box.maxWidth >= 560;
      final cards = [
        for (var i = 0; i < 4; i++)
          _SuggestionCard(
            icon: _icons[i],
            topic: strings.starterTopics[i],
            question: strings.starters[i],
            onTap: () => onAsk(strings.starters[i]),
          ),
      ];
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: twoCol ? 32 : 18, vertical: twoCol ? 40 : 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Eyebrow(strings.scope, color: Tokens.accent),
              const SizedBox(height: 12),
              Text(strings.heroTitle,
                  style: twoCol ? t.displaySmall : t.displaySmall?.copyWith(fontSize: 28)),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(strings.heroBody,
                    style: t.bodyLarge?.copyWith(color: Tokens.textMuted, height: 1.55)),
              ),
              if (!hasKey) ...[
                const SizedBox(height: 20),
                _KeyNotice(strings: strings, onOpen: onOpenSettings),
              ],
              SizedBox(height: twoCol ? 32 : 22),
              if (twoCol)
                Column(children: [
                  for (var r = 0; r < 2; r++) ...[
                    IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(child: cards[r * 2]),
                        const SizedBox(width: 12),
                        Expanded(child: cards[r * 2 + 1]),
                      ]),
                    ),
                    if (r == 0) const SizedBox(height: 12),
                  ],
                ])
              else
                Column(children: [
                  for (final c in cards) ...[c, const SizedBox(height: 10)],
                ]),
            ]),
          ),
        ),
      );
    });
  }
}

class _SuggestionCard extends StatefulWidget {
  const _SuggestionCard({
    required this.icon,
    required this.topic,
    required this.question,
    required this.onTap,
  });

  final IconData icon;
  final String topic;
  final String question;
  final VoidCallback onTap;

  @override
  State<_SuggestionCard> createState() => _SuggestionCardState();
}

class _SuggestionCardState extends State<_SuggestionCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: _hover ? Tokens.surfaceHigh : Tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.rLg),
          side: BorderSide(color: _hover ? Tokens.borderStrong : Tokens.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Tokens.rLg),
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Tokens.accentDim,
                  borderRadius: BorderRadius.circular(Tokens.rSm + 2),
                ),
                child: Icon(widget.icon, size: 18, color: Tokens.accent),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Eyebrow(widget.topic),
                  const SizedBox(height: 6),
                  Text(widget.question,
                      style: const TextStyle(fontSize: 14.5, height: 1.4, fontWeight: FontWeight.w500)),
                ]),
              ),
              const SizedBox(width: 8),
              AnimatedSlide(
                duration: const Duration(milliseconds: 180),
                offset: Offset(_hover ? 0.15 : 0, 0),
                child: Icon(Icons.arrow_forward_rounded,
                    size: 18, color: _hover ? Tokens.accent : Tokens.textFaint),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _KeyNotice extends StatelessWidget {
  const _KeyNotice({required this.strings, required this.onOpen});
  final Strings strings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      decoration: BoxDecoration(
        color: Tokens.violetDim,
        borderRadius: BorderRadius.circular(Tokens.rLg),
        border: Border.all(color: Tokens.violet.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.key_rounded, size: 18, color: Tokens.violet),
        const SizedBox(width: 12),
        Expanded(child: Text(strings.needKey, style: const TextStyle(fontSize: 13.5))),
        const SizedBox(width: 8),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Tokens.violet,
            foregroundColor: const Color(0xFF140E33),
            minimumSize: const Size(0, 36),
          ),
          onPressed: onOpen,
          child: Text(strings.openSettings),
        ),
      ]),
    );
  }
}
