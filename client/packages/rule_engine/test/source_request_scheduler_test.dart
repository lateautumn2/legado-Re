import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:rule_engine/rule_engine.dart';
import 'package:test/test.dart';

void main() {
  test('queued transport counts remain attached to the submitting book', () async {
    final scheduler = SourceRequestScheduler(maxRunning: 1);
    final release = Completer<void>();
    final first = SourceTransportMetrics();
    final second = SourceTransportMetrics();
    const timeout = Duration(seconds: 2);
    final active = first.run(() => scheduler.run(
      usesWebView: false,
      timeout: timeout,
      execute: () async {
        SourceTransportMetrics.recordHttp();
        await release.future;
      },
    ));
    final queued = second.run(() => scheduler.run(
      usesWebView: false,
      timeout: timeout,
      execute: () async {
        SourceTransportMetrics.recordHttp();
        SourceTransportMetrics.recordWebView();
      },
    ));
    release.complete();
    await Future.wait([active, queued]);
    expect((first.http, first.webView), (1, 0));
    expect((second.http, second.webView), (1, 1));
  });
  test(
    'a job cannot start another transport after its public deadline',
    () async {
      final scheduler = SourceRequestScheduler(maxRunning: 1);
      final firstTransport = Completer<void>();
      final drained = Completer<void>();
      var transportStarts = 0;
      final timed = scheduler.run(
        usesWebView: false,
        timeout: const Duration(milliseconds: 15),
        execute: () async {
          transportStarts++;
          await firstTransport.future;
          SourceRequestDeadline.check();
          transportStarts++;
        },
      );
      final next = scheduler.run(
        usesWebView: false,
        timeout: const Duration(seconds: 1),
        execute: () async => drained.complete(),
      );
      await expectLater(timed, throwsA(isA<TimeoutException>()));
      expect(drained.isCompleted, isFalse);
      firstTransport.complete();
      await next;
      expect(drained.isCompleted, isTrue);
      expect(transportStarts, 1);
    },
  );

  test('a running superseded job drops its second transport', () async {
    final scheduler = SourceRequestScheduler(maxRunning: 1);
    final firstTransport = Completer<void>();
    var current = true;
    var transportStarts = 0;
    final superseded = scheduler.run(
      usesWebView: false,
      timeout: const Duration(seconds: 1),
      canStart: () => current,
      execute: () async {
        transportStarts++;
        await firstTransport.future;
        SourceRequestDeadline.check();
        transportStarts++;
      },
    );
    final finished = expectLater(
      superseded,
      throwsA(isA<SourceRequestSupersededException>()),
    );
    current = false;
    firstTransport.complete();
    await finished;
    expect(transportStarts, 1);
  });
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
