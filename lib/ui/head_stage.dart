import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../head/head_controller.dart';
import '../head/molecule_head.dart';
import '../l10n/strings.dart';
import '../services/settings_store.dart';
import '../state/chat_controller.dart';
import 'theme.dart';

/// The framed "instrument" the molecular head lives in: dot-grid backdrop,
/// live status, and quick voice controls.
class HeadStage extends StatelessWidget {
  const HeadStage({
    super.key,
    required this.head,
    required this.chat,
    required this.settings,
    required this.strings,
    this.compact = false,
  });

  final HeadController head;
  final ChatController chat;
  final SettingsStore settings;
  final Strings strings;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final mood = head.mood;
    final status = chat.status ?? strings.statusReady;
    final dotColor = switch (mood) {
      HeadMood.thinking => Tokens.accent,
      HeadMood.speaking => Tokens.violet,
      HeadMood.idle => Tokens.textFaint,
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(Tokens.rXl),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const RadialGradient(
            center: Alignment(0, -0.1),
            radius: 1.0,
            colors: [Color(0xFF121A26), Tokens.bgRaised],
          ),
          border: Border.all(color: Tokens.border),
          borderRadius: BorderRadius.circular(Tokens.rXl),
        ),
        child: Stack(children: [
          const Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _DotGrid()))),
          Positioned.fill(child: MoleculeHead(controller: head, compact: compact)),
          // status
          Positioned(
            left: 14,
            top: 14,
            right: 110,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _StatusPill(text: status, color: dotColor, active: mood != HeadMood.idle),
            ),
          ),
          // controls
          Positioned(
            right: 10,
            top: 10,
            child: Row(children: [
              if (mood == HeadMood.speaking)
                _StageButton(
                  icon: Icons.stop_rounded,
                  tooltip: strings.stop,
                  onTap: chat.stopSpeaking,
                  highlighted: true,
                ),
              const SizedBox(width: 6),
              _StageButton(
                icon: settings.voice ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                tooltip: settings.voice ? strings.voiceOn : strings.voiceOff,
                onTap: () {
                  if (settings.voice) chat.stopSpeaking();
                  settings.setVoice(!settings.voice);
                },
              ),
            ]),
          ),
          if (!compact)
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Row(children: [
                Eyebrow(strings.liveSources),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Europe PMC · PubMed · ClinicalTrials.gov',
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Tokens.textMuted),
                  ),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _StatusPill extends StatefulWidget {
  const _StatusPill({required this.text, required this.color, required this.active});
  final String text;
  final Color color;
  final bool active;

  @override
  State<_StatusPill> createState() => _StatusPillState();
}

class _StatusPillState extends State<_StatusPill> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _StatusPill old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Only animate while the head is busy; idle costs nothing.
  void _sync() {
    if (widget.active && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!widget.active && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Container(
        key: ValueKey(widget.text),
        padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
        decoration: BoxDecoration(
          color: Tokens.bg.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: Tokens.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final v = widget.active ? 0.5 + 0.5 * math.sin(_pulse.value * math.pi * 2) : 1.0;
              return Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.45 + 0.55 * v),
                  shape: BoxShape.circle,
                  boxShadow: widget.active
                      ? [BoxShadow(color: widget.color.withValues(alpha: 0.5 * v), blurRadius: 8)]
                      : null,
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              widget.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: Tokens.text, fontWeight: FontWeight.w500),
            ),
          ),
        ]),
      ),
    );
  }
}

class _StageButton extends StatelessWidget {
  const _StageButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: highlighted ? Tokens.violetDim : Tokens.bg.withValues(alpha: 0.72),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tokens.rMd),
          side: BorderSide(color: highlighted ? Tokens.violet.withValues(alpha: 0.4) : Tokens.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Tokens.rMd),
          onTap: onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 18, color: highlighted ? Tokens.violet : Tokens.textMuted),
          ),
        ),
      ),
    );
  }
}

class _DotGrid extends CustomPainter {
  const _DotGrid();

  @override
  void paint(Canvas canvas, Size size) {
    const step = 22.0;
    final c = size.center(Offset.zero);
    final maxD = size.longestSide * 0.62;
    final p = Paint();
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        final d = (Offset(x, y) - c).distance / maxD;
        final a = (0.09 * (1 - d)).clamp(0.0, 0.09);
        if (a <= 0.005) continue;
        p.color = Colors.white.withValues(alpha: a);
        canvas.drawCircle(Offset(x, y), 0.9, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
