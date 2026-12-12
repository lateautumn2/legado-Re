import 'dart:async';

import 'package:core_network/core_network.dart';

/// Platform messages from a cached WebView can arrive in its creation zone.
/// Dispatch them in the zone of the invocation that currently owns the view.
class QysgInvocationScope {
  ({Zone zone, Object token})? _active;

  Object? get token => _active?.token;
  bool owns(Object? token) => token != null && identical(_active?.token, token);

  Future<T> run<T>(Future<T> Function() action) async {
    if (_active != null) throw StateError('QYSG invocation already active');
    _active = (zone: Zone.current, token: Object());
    try {
      return await action();
    } finally {
      _active = null;
    }
  }

  T? dispatch<T>(T Function() callback) => _active?.zone.run(callback);
}

class QysgFindTransportState {
  bool _hasSuccessfulResponse = false;
  Object? _failure;

  void recordResponse(int statusCode) {
    if (statusCode >= 200 && statusCode < 400) {
      _hasSuccessfulResponse = true;
    } else if (statusCode >= 400) {
      _failure = QysgFindTransportException('目标书源返回 HTTP $statusCode');
    }
  }

  void recordFailure(Object error) {
    _failure = switch (error) {
      TimeoutException() || SourceRequestDiscardedException() => error,
      _ => const QysgFindTransportException('连接书源站点失败'),
    };
  }

  void checkEmptyResult() {
    final failure = _failure;
    if (!_hasSuccessfulResponse && failure != null) throw failure;
  }
}

class QysgFindTransportException implements Exception {
  const QysgFindTransportException(this.message);

  final String message;

  @override
  String toString() => message;
}
