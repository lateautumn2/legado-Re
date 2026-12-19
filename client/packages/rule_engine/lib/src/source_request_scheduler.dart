import 'dart:async';

import 'package:core_network/core_network.dart';

/// Limits source-rule work across search, discovery, TOC and chapter operations.
class SourceRequestScheduler {
  SourceRequestScheduler({
    this.maxRunning = 16,
    this.maxWebView = 2,
    this.maxQueued = 48,
  }) : assert(maxRunning > 0 && maxWebView > 0 && maxQueued >= 0);

  final int maxRunning;
  final int maxWebView;
  final int maxQueued;
  final _queue = <_SourceJob>[];
  final _exclusiveRunning = <String>{};
  int _running = 0;
  int _webViews = 0;

  Future<T> run<T>({
    required bool usesWebView,
    String? exclusiveKey,
    bool Function()? canStart,
    required Duration timeout,
    required Future<T> Function() execute,
  }) {
    if (canStart?.call() == false) {
      return Future<T>.error(const SourceRequestSupersededException());
    }
    _pruneCancelled();
    final deadline = SourceRequestDeadline(timeout, canContinue: canStart);
    final callerZone = Zone.current;
    final completer = Completer<T>();
    late final _SourceJob job;
    final timer = Timer(timeout, () {
      deadline.expire();
      if (completer.isCompleted) return;
      // A waiting request must never start after the caller has timed out.
      _queue.remove(job);
      completer.completeError(TimeoutException('书源请求超时', timeout));
      _drain();
    });

    job = _SourceJob(
      usesWebView,
      exclusiveKey,
      canStart,
      () {
        timer.cancel();
        completer.completeError(const SourceRequestSupersededException());
      },
      () async {
        try {
          final result = await callerZone.run(() => deadline.run(execute));
          if (!completer.isCompleted) completer.complete(result);
        } on SourceRequestDiscardedException catch (_, stack) {
          if (!completer.isCompleted) {
            completer.completeError(
              const SourceRequestSupersededException(),
              stack,
            );
          }
        } catch (error, stack) {
          if (!completer.isCompleted) completer.completeError(error, stack);
        } finally {
          timer.cancel();
          // Do not free this slot at the public timeout: the network or
          // WebView can still be running and would otherwise exceed the cap.
          _running--;
          if (usesWebView) _webViews--;
          if (exclusiveKey != null) _exclusiveRunning.remove(exclusiveKey);
          _drain();
        }
      },
    );

    if (_eligible(job) && _queue.isEmpty) {
      _start(job);
    } else if (_queue.length >= maxQueued) {
      // Eligible ordinary HTTP work need not wait behind a saturated WebView lane.
      if (_eligible(job)) {
        _start(job);
      } else {
        timer.cancel();
        completer.completeError(const SourceRequestQueueFullException());
      }
    } else {
      _queue.add(job);
      _drain();
    }
    return completer.future;
  }

  bool _eligible(_SourceJob job) =>
      _running < maxRunning &&
      (!job.usesWebView || _webViews < maxWebView) &&
      !_exclusiveRunning.contains(job.exclusiveKey);

  void _start(_SourceJob job) {
    _running++;
    if (job.usesWebView) _webViews++;
    final key = job.exclusiveKey;
    if (key != null) _exclusiveRunning.add(key);
    unawaited(job.start());
  }

  void _pruneCancelled() {
    for (var i = _queue.length - 1; i >= 0; i--) {
      final check = _queue[i].canStart;
      if (check == null) continue;
      bool keep;
      try {
        keep = check();
      } catch (_) {
        keep = false;
      }
      if (!keep) {
        _queue.removeAt(i).cancel();
      }
    }
  }

  void _drain() {
    _pruneCancelled();
    while (_running < maxRunning) {
      final index = _queue.indexWhere(_eligible);
      if (index < 0) return;
      _start(_queue.removeAt(index));
    }
  }
}

class _SourceJob {
  const _SourceJob(
    this.usesWebView,
    this.exclusiveKey,
    this.canStart,
    this.cancel,
    this.start,
  );

  final bool usesWebView;
  final String? exclusiveKey;
  final bool Function()? canStart;
  final void Function() cancel;
  final Future<void> Function() start;
}

class SourceRequestSupersededException implements Exception {
  const SourceRequestSupersededException();
}

class SourceRequestQueueFullException implements Exception {
  const SourceRequestQueueFullException();

  @override
  String toString() => '书源请求过多，请稍后重试';
}
