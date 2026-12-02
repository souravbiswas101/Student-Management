// Draws the app logo into the Android launcher icons.
//
//   flutter test tool/launcher_icons_test.dart
//
// (A "test" only so it can use Flutter's renderer; it is not part of the
// normal test run in test/.)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:student_management_app/core/widgets/app_logo.dart';

const _sizes = {
  'mipmap-mdpi': 48,
  'mipmap-hdpi': 72,
  'mipmap-xhdpi': 96,
  'mipmap-xxhdpi': 144,
  'mipmap-xxxhdpi': 192,
};

Future<List<int>> _png(int px) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  // Launchers apply their own mask on most phones: a small corner radius
  // looks right both masked and unmasked.
  const LogoPainter(
    cornerRadius: 0.18,
  ).paint(canvas, Size.square(px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  test('write launcher icons', () async {
    for (final MapEntry(key: dir, value: px) in _sizes.entries) {
      final bytes = await _png(px);
      File(
        'android/app/src/main/res/$dir/ic_launcher.png',
      ).writeAsBytesSync(bytes);
    }
    // A big preview to look at.
    File('build/logo_preview.png').writeAsBytesSync(await _png(512));
  });
}
