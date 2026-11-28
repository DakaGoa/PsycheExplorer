// Renders the molecular head to PNGs for visual review.
// Run with:  flutter test tool/render_head_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:psyche_explorer/head/head_controller.dart';
import 'package:psyche_explorer/head/head_model.dart';
import 'package:psyche_explorer/head/head_painter.dart';

void main() {
  testWidgets('render head poses', (tester) async {
    await tester.runAsync(() async {
      final renderer = HeadRenderer(HeadModel.build());
      // Let the assemble-in animation finish before taking shots.
      final warm = HeadController();
      renderer.paint(ui.Canvas(ui.PictureRecorder()), const ui.Size(10, 10), warm);
      for (var i = 0; i < 180; i++) {
        warm.tick(1 / 60);
      }
      renderer.paint(ui.Canvas(ui.PictureRecorder()), const ui.Size(10, 10), warm);
      Future<void> shot(String name, void Function(HeadController c) setup) async {
        final c = HeadController()..time = warm.time;
        setup(c);
        // settle eased values and let the neural spikes build up
        for (var i = 0; i < 120; i++) {
          c.tick(1 / 60);
          renderer.paint(ui.Canvas(ui.PictureRecorder()), const ui.Size(900, 900), c);
        }
        final rec = ui.PictureRecorder();
        final canvas = ui.Canvas(rec);
        const size = ui.Size(900, 900);
        canvas.drawRect(ui.Offset.zero & size, ui.Paint()..color = const ui.Color(0xFF0E1118));
        renderer.paint(canvas, size, c);
        final img = await rec.endRecording().toImage(900, 900);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory('build/head').createSync(recursive: true);
        File('build/head/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      }

      await shot('idle', (c) {});
      await shot('thinking', (c) => c.mood = HeadMood.thinking);
      await shot('speaking', (c) {
        c.mood = HeadMood.speaking;
        c.onWord('wonderful');
      });
      await shot('turned', (c) => c.yawDrag = 0.7);

      // CPU cost of building one frame (projection, lighting, sorting, batching)
      final c = HeadController()..mood = HeadMood.speaking;
      const frames = 600;
      final sw = Stopwatch()..start();
      for (var i = 0; i < frames; i++) {
        c.tick(1 / 60);
        final rec = ui.PictureRecorder();
        renderer.paint(ui.Canvas(rec), const ui.Size(420, 420), c);
        rec.endRecording().dispose();
      }
      // ignore: avoid_print
      print('frame build: ${(sw.elapsedMicroseconds / frames / 1000).toStringAsFixed(2)} ms '
          '(${renderer.model.count} atoms, ${renderer.model.bondCount} bonds, JIT debug mode)');
    });
  });
}
