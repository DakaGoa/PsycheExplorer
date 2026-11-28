import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../services/research_agent.dart';
import 'logo.dart';
import 'message_view.dart';
import 'theme.dart';

/// Live trail of what the assistant is doing while it researches.
class ResearchProgress extends StatelessWidget {
  const ResearchProgress({
    super.key,
    required this.strings,
    required this.steps,
    required this.phase,
  });

  final Strings strings;
  final List<AgentStep> steps;
  final AgentStepKind? phase;

  @override
  Widget build(BuildContext context) {
    final writing = phase == AgentStepKind.composing;
    final all = [
      ...steps,
      if (writing) const AgentStep(AgentStepKind.composing),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const LogoMark(size: 22),
          const SizedBox(width: 10),
          Text(strings.appTitle,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          const SizedBox(width: 10),
          Eyebrow(strings.researching, color: Tokens.accent),
          const SizedBox(width: 6),
          const _Dots(),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 32, top: 12),
          child: all.isEmpty
              ? const _Shimmer()
              : AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  alignment: Alignment.topLeft,
                  child: StepList(steps: all, strings: strings, activeLast: true),
                ),
        ),
      ]),
    );
  }
}

class _Dots extends StatefulWidget {
  const _Dots();
  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 4,
              height: 4,
              margin: const EdgeInsets.only(right: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Tokens.accent.withValues(
                    alpha: 0.25 + 0.75 * (((_c.value * 3 - i) % 3) < 1 ? 1.0 : 0.0)),
              ),
            ),
        ]),
      );
}

/// Placeholder lines while the first search is being planned.
class _Shimmer extends StatefulWidget {
  const _Shimmer();
  @override
  State<_Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<_Shimmer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment(-1 + _c.value * 3, 0),
          end: Alignment(0 + _c.value * 3, 0),
          colors: const [Tokens.surfaceHigh, Tokens.borderStrong, Tokens.surfaceHigh],
        ).createShader(r),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final w in [0.92, 0.78, 0.55])
            FractionallySizedBox(
              widthFactor: w,
              child: Container(
                height: 10,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Tokens.surfaceHigh,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
