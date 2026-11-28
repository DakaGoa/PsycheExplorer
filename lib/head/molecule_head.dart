import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'head_controller.dart';
import 'head_model.dart';
import 'head_painter.dart';

/// Animated 3D talking head built from atoms and bonds.
/// Drag to rotate; on desktop the eyes follow the pointer.
class MoleculeHead extends StatefulWidget {
  const MoleculeHead({super.key, required this.controller, this.compact = false});

  final HeadController controller;
  final bool compact;

  @override
  State<MoleculeHead> createState() => _MoleculeHeadState();
}

/// The model and renderer are shared by every MoleculeHead (built once).
Future<HeadRenderer>? _rendererFuture;
Future<HeadRenderer> _loadRenderer() =>
    _rendererFuture ??= HeadModel.load().then(HeadRenderer.new);

class _MoleculeHeadState extends State<MoleculeHead>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  HeadRenderer? _renderer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1e6;
      _last = elapsed;
      widget.controller.tick(dt.clamp(0.0, 0.05));
    })
      ..start();
    _loadRenderer().then((r) {
      if (mounted) setState(() => _renderer = r);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Stop animating (and drawing) only while the app is actually hidden.
    // "inactive" just means unfocused (e.g. another desktop window is on top)
    // and the head is still on screen.
    _ticker.muted = state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return Semantics(
      label: 'Animated molecular head',
      image: true,
      child: LayoutBuilder(builder: (context, box) {
        void look(Offset p) => c.lookAt(
              (p.dx / box.maxWidth * 2 - 1).clamp(-1.0, 1.0),
              (p.dy / box.maxHeight * 2 - 1).clamp(-1.0, 1.0),
            );
        return MouseRegion(
          onHover: (e) => look(e.localPosition),
          onExit: (_) => c.lookAt(null, null),
          child: GestureDetector(
            onPanStart: (_) => c.dragging = true,
            onPanUpdate: (d) {
              c.yawDrag = (c.yawDrag + d.delta.dx * 0.01).clamp(-1.2, 1.2);
              c.pitchDrag = (c.pitchDrag + d.delta.dy * 0.006).clamp(-0.45, 0.45);
            },
            onPanEnd: (_) => c.dragging = false,
            onPanCancel: () => c.dragging = false,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: HeadPainter(c, _renderer, labels: !widget.compact, compact: widget.compact),
                size: Size.infinite,
              ),
            ),
          ),
        );
      }),
    );
  }
}
