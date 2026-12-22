import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reader_app/app/webview/qysg_invocation_scope.dart';
import 'package:rule_engine/rule_engine.dart';

void main() {
  test(
    'a transport which settles during a later invocation loses ownership',
    () async {
      final scope = QysgInvocationScope();
      final network = Completer<void>();
      Future<bool>? staleCompletion;
      await scope.run(() async {
        staleCompletion = scope.dispatch(() async {
          final token = scope.token;
          await network.future;
          return scope.owns(token);
        });
      });
      await scope.run(() async {
        expect(scope.owns(scope.token), isTrue);
        network.complete();
        expect(await staleCompletion, isFalse);
      });
    },
  );

  test(
    'cached discovery callbacks use the current book-source deadline',
    () async {
      final scope = QysgInvocationScope();
      final initial = SourceRequestDeadline(const Duration(seconds: 45));
      final firstTransport = SourceTransportMetrics();
      final secondTransport = SourceTransportMetrics();
      var started = 0;
      late Future<List<String>> Function() platformCallback;
      Future<List<String>> request() async {
        try {
          SourceRequestDeadline.check();
          SourceTransportMetrics.recordHttp();
          started++;
          return ['category book'];
        } catch (_) {
          // Many real QYSG scripts convert null/network failures to an empty list.
          return [];
        }
      }

      late Future<List<String>> Function() originalPlatformCallback;
      await firstTransport.run(
        () => initial.run(
          () => scope.run(() async {
            // A cached platform channel retains its registration zone.
            platformCallback = Zone.current.bindCallback(
              () async => await scope.dispatch(request) ?? const <String>[],
            );
            originalPlatformCallback = Zone.current.bindCallback(request);
            expect(await platformCallback(), ['category book']);
          }),
        ),
      );
      initial.expire();

      final next = SourceRequestDeadline(const Duration(seconds: 45));
      await secondTransport.run(
        () => next.run(
          () => scope.run(() async {
            expect(await originalPlatformCallback(), isEmpty);
            expect(await platformCallback(), ['category book']);
          }),
        ),
      );
      expect(await platformCallback(), isEmpty, reason: 'idle callbacks drop');
      expect(firstTransport.http, 1);
      expect(secondTransport.http, 1);
      expect(started, 2);
    },
  );

  test('superseded future still refuses transport in its own zone', () async {
    final scope = QysgInvocationScope();
    var active = true;
    final deadline = SourceRequestDeadline(
      const Duration(seconds: 45),
      canContinue: () => active,
    );
    await deadline.run(
      () => scope.run(() async {
        active = false;
        expect(
          () => scope.dispatch(SourceRequestDeadline.check),
          throwsA(isA<SourceRequestDiscardedException>()),
        );
      }),
    );
    await scope.run(() async => expect(scope.dispatch(() => 1), 1));
  });

  test(
    'empty discovery only surfaces a transport failure when appropriate',
    () {
      final ok = QysgFindTransportState()..recordResponse(200);
      ok.recordResponse(404); // an auxiliary request failed after the feed
      expect(ok.checkEmptyResult, returnsNormally);

      final refused = QysgFindTransportState()..recordResponse(503);
      expect(
        refused.checkEmptyResult,
        throwsA(
          isA<QysgFindTransportException>().having(
            (error) => error.message,
            'message',
            contains('503'),
          ),
        ),
      );
      final timedOut = QysgFindTransportState()
        ..recordFailure(TimeoutException('network'));
      expect(timedOut.checkEmptyResult, throwsA(isA<TimeoutException>()));
      expect(QysgFindTransportState().checkEmptyResult, returnsNormally);
    },
  );

  test('a queued source preserves latest discovery request context', () async {
    final scheduler = SourceRequestScheduler(maxRunning: 1);
    final hold = Completer<void>();
    final metrics = SourceTransportMetrics();
    final pending = scheduler.run(
      usesWebView: false,
      timeout: const Duration(seconds: 2),
      execute: () => hold.future,
    );
    final work = metrics.run(
      () => scheduler.run(
        usesWebView: true,
        timeout: const Duration(seconds: 2),
        execute: () async {
          SourceRequestDeadline.check();
          SourceTransportMetrics.recordHttp();
        },
      ),
    );
    hold.complete();
    await Future.wait([pending, work]);
    expect(metrics.http, 1);
  });

  test('awaitWithPausableTimeout throws when idle and pauses during user interaction', () async {
    // 1. Fails with TimeoutException when idle past timeout.
    final never = Completer<int>();
    await expectLater(
      awaitWithPausableTimeout(
        never.future,
        const Duration(milliseconds: 60),
        isPaused: () => false,
        pollInterval: const Duration(milliseconds: 20),
      ),
      throwsA(isA<TimeoutException>()),
    );

    // 2. Pauses while interactive, then completes cleanly when task finishes.
    final delayed = Completer<String>();
    var paused = true;
    final future = awaitWithPausableTimeout(
      delayed.future,
      const Duration(milliseconds: 60),
      isPaused: () => paused,
      pollInterval: const Duration(milliseconds: 20),
    );
    await Future<void>.delayed(const Duration(milliseconds: 120));
    paused = false;
    delayed.complete('ok');
    expect(await future, 'ok');
  });
}
