import 'dart:io';
import 'dart:ui' as ui;

import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Re logo paints as a vector at small and large sizes', (
    tester,
  ) async {
    for (final size in [32.0, 128.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: ReadingReLogo(size: size)),
        ),
      );
      final logo = find.byType(ReadingReLogo);
      expect(
        tester.getSize(logo),
        Size(size, size / ReadingReLogo.aspectRatio),
      );
      final canvas = find.descendant(
        of: logo,
        matching: find.byType(CustomPaint),
      );
      expect(
        tester.widget<CustomPaint>(canvas).painter,
        isA<ReadingReLogoPainter>(),
      );
      expect(tester.takeException(), isNull);
    }
  });

  test('e has a paper counter and joins the lower cutout of R', () async {
    const size = ui.Size(264, 154);
    final recorder = ui.PictureRecorder();
    const ReadingReLogoPainter().paint(ui.Canvas(recorder), size);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(264, 154);
      try {
        final bytes = (await image.toByteData())!;
        int alphaAt(int x, int y) => bytes.getUint8((y * 264 + x) * 4 + 3);

        expect(alphaAt(154, 105), 0); // The lowered e stroke.
        expect(alphaAt(164, 98), 255); // The counter above the bar is paper.
        expect(alphaAt(164, 102), 0); // The e crossbar is transparent.
        expect(alphaAt(164, 112), 0); // The lower arc blends into R.
        expect(alphaAt(216, 92), 255); // No separate letter at the far edge.
        expect(alphaAt(196, 100), 255); // No long connecting tail.
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  });

  final preview = Platform.environment['READING_RE_LOGO_PREVIEW'];
  if (preview != null) {
    test('exports the actual Flutter drawing as a PNG preview', () async {
      const size = ui.Size(1056, 616);
      final recorder = ui.PictureRecorder();
      const ReadingReLogoPainter().paint(ui.Canvas(recorder), size);
      final picture = recorder.endRecording();
      try {
        final raster = await picture.toImage(
          size.width.toInt(),
          size.height.toInt(),
        );
        try {
          final png = await raster.toByteData(format: ui.ImageByteFormat.png);
          await File(preview).writeAsBytes(png!.buffer.asUint8List());
        } finally {
          raster.dispose();
        }
      } finally {
        picture.dispose();
      }
    });
  }
}
