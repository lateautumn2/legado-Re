import 'dart:async';

import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

void main() {
  test(
    'a newer search discards superseded queued work even before timeout',
    () async {
      final scheduler = SourceRequestScheduler(maxRunning: 1, maxQueued: 1);
      final hold = Completer<void>();
      var current = true;
      final started = <String>[];
      const timeout = Duration(seconds: 1);
      final active = scheduler.run(
        usesWebView: false,
        timeout: timeout,
        execute: () {
          started.add('active');
          return hold.future;
        },
      );
      final old = scheduler.run(
        usesWebView: false,
        timeout: timeout,
        canStart: () => current,
        execute: () async {
          started.add('old');
        },
      );
      final cancelled = expectLater(
        old,
        throwsA(isA<SourceRequestSupersededException>()),
      );
      current = false;
      final next = scheduler.run(
        usesWebView: false,
        timeout: timeout,
        execute: () async {
          started.add('new');
        },
      );
      await cancelled;
      expect(started, ['active']);
      hold.complete();
      await Future.wait([active, next]);
      expect(started, ['active', 'new']);
    },
  );

  test(
    'a timed out running request keeps its permit and stale queued work never runs',
    () async {
      final scheduler = SourceRequestScheduler(maxRunning: 1, maxQueued: 1);
      final hold = Completer<void>();
      final started = <String>[];

      final active = scheduler.run(
        usesWebView: false,
        timeout: const Duration(milliseconds: 15),
        execute: () {
          started.add('active');
          return hold.future;
        },
      );
      final waiting = scheduler.run(
        usesWebView: false,
        timeout: const Duration(milliseconds: 35),
        execute: () async {
          started.add('expired');
        },
      );
      final firstTimeout = expectLater(
        active,
        throwsA(isA<TimeoutException>()),
      );
      final secondTimeout = expectLater(
        waiting,
        throwsA(isA<TimeoutException>()),
      );

      await expectLater(
        scheduler.run(
          usesWebView: false,
          timeout: const Duration(seconds: 1),
          execute: () async {
            started.add('overflow');
          },
        ),
        throwsA(isA<SourceRequestQueueFullException>()),
      );

      await firstTimeout;
      await secondTimeout;
      final retry = scheduler.run(
        usesWebView: false,
        timeout: const Duration(seconds: 1),
        execute: () async {
          started.add('retry');
        },
      );
      expect(started, ['active']);
      hold.complete();
      await retry;
      expect(started, ['active', 'retry']);
    },
  );

  test(
    'ordinary requests can proceed while a job waits for the same QYSG session',
    () async {
      final scheduler = SourceRequestScheduler(maxRunning: 2, maxWebView: 2);
      final started = <String>[];
      final hold = Completer<void>();
      const timeout = Duration(seconds: 1);
      final first = scheduler.run(
        usesWebView: true,
        exclusiveKey: 'same-session',
        timeout: timeout,
        execute: () {
          started.add('view-1');
          return hold.future;
        },
      );
      final second = scheduler.run(
        usesWebView: true,
        exclusiveKey: 'same-session',
        timeout: timeout,
        execute: () async {
          started.add('view-2');
        },
      );
      final plain = scheduler.run(
        usesWebView: false,
        timeout: timeout,
        execute: () async {
          started.add('http');
        },
      );
      await plain;
      expect(started, ['view-1', 'http']);
      hold.complete();
      await Future.wait([first, second]);
      expect(started, ['view-1', 'http', 'view-2']);
    },
  );
}
