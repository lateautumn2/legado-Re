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

  test('corner folds expose or reveal only the grabbed corner at first', () {
    Path cornerClip(double progress, int direction, SimulationCurlCorner corner) =>
        SimulationCurlClipper(
          progress: progress,
          direction: direction,
          touchYRatio: corner == SimulationCurlCorner.top ? 0.1 : 0.9,
          corner: corner,
        ).getClip(size);

    const topRight = Offset(390, 14);
    const bottomRight = Offset(390, 686);
    const topLeft = Offset(10, 14);
    const bottomLeft = Offset(10, 686);
    const middle = Offset(200, 350);

    final topForward = cornerClip(0.12, 1, SimulationCurlCorner.top);
    expect(topForward.contains(topRight), isFalse);
    expect(topForward.contains(bottomRight), isTrue);
    expect(topForward.contains(middle), isTrue);
    final bottomForward = cornerClip(0.12, 1, SimulationCurlCorner.bottom);
    expect(bottomForward.contains(topRight), isTrue);
    expect(bottomForward.contains(bottomRight), isFalse);
    final topBackward = cornerClip(0.12, -1, SimulationCurlCorner.top);
    expect(topBackward.contains(topLeft), isTrue);
    expect(topBackward.contains(bottomLeft), isFalse);
    expect(topBackward.contains(middle), isFalse);
    final bottomBackward = cornerClip(0.12, -1, SimulationCurlCorner.bottom);
    expect(bottomBackward.contains(topLeft), isFalse);
    expect(bottomBackward.contains(bottomLeft), isTrue);
    expect(cornerClip(0.999, 1, SimulationCurlCorner.top).contains(middle), isFalse);
    expect(cornerClip(0.999, -1, SimulationCurlCorner.top).contains(middle), isTrue);
  });

  test('bottom curl starts compact, grows upward and mirrors the reflected flap',
      () {
    SimulationCurlGeometry at(double progress, double y, int direction) =>
        SimulationCurlGeometry.compute(
          size: size,
          progress: progress,
          direction: direction,
          touchYRatio: y,
          corner: SimulationCurlCorner.bottom,
        );

    final first = at(0.06, 1.0, 1);
    final raised = at(0.06, 0.93, 1);
    final advanced = at(0.45, 0.78, 1);
    expect(first.visibleCrease.$1.dy, greaterThan(size.height - 50));
    expect(raised.visibleCrease.$1.dy, lessThan(first.visibleCrease.$1.dy));
    expect(advanced.visibleCrease.$1.dy, lessThan(size.height * 0.50));

    final (front, frontWidth) = raised.cornerFlap();
    final (back, backWidth) = at(0.06, 0.93, -1).cornerFlap();
    final frontRect = front.getBounds();
    final backRect = back.getBounds();
    expect(frontWidth, greaterThan(4));
    expect(frontWidth, closeTo(backWidth, 0.001));
    expect(frontRect.left, closeTo(size.width - backRect.right, 0.01));
    expect(frontRect.right, closeTo(size.width - backRect.left, 0.01));
    expect(frontRect.top, closeTo(backRect.top, 0.01));
    expect(frontRect.bottom, closeTo(backRect.bottom, 0.01));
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
