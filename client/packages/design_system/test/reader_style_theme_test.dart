import 'dart:ui' as ui;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'frame preference survives reload independent of paper and follow mode',
    () {
      final original = ReaderSettings.fromJson({
        'fontSize': 21,
        'style': 'realistic',
        'styleBrightness': 'dark',
      });
      expect(original.style, ReaderStyle.realistic);
      expect(original.followAppStyle, isTrue);
      expect(original.fontSize, 21);
      expect(original.toJson(), isNot(contains('styleBrightness')));
      for (final style in ReaderStyle.values) {
        final chosen = original.copyWith(style: style);
        expect(ReaderSettings.fromJson(chosen.toJson()), chosen);
      }
      for (final removedStyle in ['classical', 'eink', 'unknown']) {
        final restored = ReaderSettings.fromJson({
          'style': removedStyle,
          'followAppStyle': false,
          'fontSize': 21,
        });
        expect(restored.style, ReaderStyle.paper);
        expect(restored.followAppStyle, isFalse);
        expect(restored.fontSize, 21);
      }
    },
  );

  test(
    'each frame paints distinct lines but leaves the page center transparent',
    () async {
      final results = <int>{};
      const size = ui.Size(180, 240);
      for (final style in ReaderStyle.values) {
        final recorder = ui.PictureRecorder();
        ReaderFramePainter(
          style: style,
          ink: const ui.Color(0xFF312C21),
          accent: const ui.Color(0xFF3B5763),
        ).paint(ui.Canvas(recorder), size);
        final picture = recorder.endRecording();
        final image = await picture.toImage(180, 240);
        final data = (await image.toByteData())!;
        const center = (120 * 180 + 90) * 4;
        expect(data.getUint32(center), 0);
        final pixels = data.buffer.asUint8List();
        expect(pixels.every((byte) => byte == 0), style == ReaderStyle.paper);
        expect(results.add(Object.hashAll(pixels)), isTrue, reason: style.name);
        image.dispose();
        picture.dispose();
      }
    },
  );

  test('status bar overlay brightness follows resolved theme across all 8 styles', () {
    for (final preset in <ThemePreset>[
      ThemePreset.paperLight,
      ThemePreset.warmPaper,
    ]) {
      final classicLight = AppTheme.build(
        preset,
        AccentPreset.slateTeal,
        appStyle: AppStyle.classic,
      );
      expect(classicLight.brightness, ui.Brightness.light);
      expect(
        classicLight.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
        ui.Brightness.dark,
        reason: 'Re 原色 $preset should use dark status bar icons',
      );
    }

    final classicDark = AppTheme.build(
      ThemePreset.inkDark,
      AccentPreset.slateTeal,
      appStyle: AppStyle.classic,
    );
    expect(
      classicDark.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
      ui.Brightness.light,
    );

    for (final style in AppStyle.values) {
      if (style == AppStyle.classic) continue;
      final built = AppTheme.build(
        ThemePreset.paperLight,
        AccentPreset.slateTeal,
        appStyle: style,
      );
      final expectedIconBrightness =
          (style.isDark ?? false) ? ui.Brightness.light : ui.Brightness.dark;
      expect(
        built.appBarTheme.systemOverlayStyle?.statusBarIconBrightness,
        expectedIconBrightness,
        reason: '${style.name} status bar icons should match background brightness',
      );
    }
  });
}
