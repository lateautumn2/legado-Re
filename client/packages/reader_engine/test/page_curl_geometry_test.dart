import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:reader_engine/src/page_curl_painter.dart';

void main() {
  const size = Size(400, 700);
  Path clip(double progress, int direction) => SimulationCurlClipper(
    progress: progress,
    direction: direction,
    touchYRatio: 0.7,
  ).getClip(size);

  test('forward shrinks outgoing sheet; backward grows incoming sheet', () {
    const center = Offset(200, 350);
    expect(clip(0, 1).contains(center), isTrue);
    expect(clip(1, 1).contains(center), isFalse);
    expect(clip(0, -1).contains(center), isFalse);
    expect(clip(1, -1).contains(center), isTrue);
    expect(clip(0.001, -1).getBounds().width, lessThan(2));
    expect(clip(0.999, -1).getBounds().width, greaterThan(398));
    expect(clip(0.25, -1).contains(const Offset(35, 350)), isTrue);
    expect(clip(0.25, -1).contains(center), isFalse);
  });

  test(
    'crease follows top and bottom contact with a visible opposing tilt',
    () {
      SimulationCurlGeometry at(double y) => SimulationCurlGeometry.compute(
        size: size,
        progress: 0.5,
        direction: 1,
        touchYRatio: y,
      );

      final upper = at(0.2);
      final lower = at(0.8);
      expect(upper.topX - upper.botX, greaterThan(40));
      expect(lower.botX - lower.topX, greaterThan(40));
      expect(at(0.5).topX, at(0.5).botX);
      for (final y in [0.2, 0.5, 0.8]) {
        final g = at(y);
        expect(g.topX + (g.botX - g.topX) * y, closeTo(200, 0.01));
      }
    },
  );
}
