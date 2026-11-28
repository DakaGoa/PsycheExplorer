// Regenerates the app icons for Android, iOS and Windows from LogoPainter.
//
// Run with:  flutter test tool/generate_icons_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:psyche_explorer/ui/logo.dart';

Future<Uint8List> renderPng(int size) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  const LogoPainter(background: true)
      .paint(canvas, ui.Size(size.toDouble(), size.toDouble()));
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// ICO container holding PNG-compressed entries (supported since Vista).
Uint8List buildIco(List<(int, Uint8List)> entries) {
  final header = BytesBuilder();
  final dir = ByteData(6)
    ..setUint16(0, 0, Endian.little)
    ..setUint16(2, 1, Endian.little)
    ..setUint16(4, entries.length, Endian.little);
  header.add(dir.buffer.asUint8List());
  var offset = 6 + 16 * entries.length;
  for (final (size, png) in entries) {
    final e = ByteData(16)
      ..setUint8(0, size >= 256 ? 0 : size)
      ..setUint8(1, size >= 256 ? 0 : size)
      ..setUint8(2, 0)
      ..setUint8(3, 0)
      ..setUint16(4, 1, Endian.little)
      ..setUint16(6, 32, Endian.little)
      ..setUint32(8, png.length, Endian.little)
      ..setUint32(12, offset, Endian.little);
    header.add(e.buffer.asUint8List());
    offset += png.length;
  }
  for (final (_, png) in entries) {
    header.add(png);
  }
  return header.toBytes();
}

void main() {
  testWidgets('generate app icons', (tester) async {
    await tester.runAsync(() async {
      // Android launcher icons
      const android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
      for (final e in android.entries) {
        File('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png')
            .writeAsBytesSync(await renderPng(e.value));
      }

      // iOS: sizes come from the asset catalog's Contents.json
      const iosDir = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      final contents =
          jsonDecode(File('$iosDir/Contents.json').readAsStringSync()) as Map<String, dynamic>;
      for (final img in (contents['images'] as List).cast<Map<String, dynamic>>()) {
        final pt = double.parse((img['size'] as String).split('x').first);
        final scale = int.parse((img['scale'] as String).replaceAll('x', ''));
        final file = img['filename'] as String?;
        if (file == null) continue;
        File('$iosDir/$file').writeAsBytesSync(await renderPng((pt * scale).round()));
      }

      // Windows .ico
      final ico = <(int, Uint8List)>[];
      for (final s in [16, 24, 32, 48, 64, 128, 256]) {
        ico.add((s, await renderPng(s)));
      }
      File('windows/runner/resources/app_icon.ico').writeAsBytesSync(buildIco(ico));

      // Store / README artwork
      Directory('docs').createSync(recursive: true);
      File('docs/icon-1024.png').writeAsBytesSync(await renderPng(1024));
    });
  });
}
