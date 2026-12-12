import 'dart:async';

/// Whole source operations can span many HTTP, script and WebView requests.
/// A timed-out operation keeps its scheduler slot until the current transport
/// settles, but may not start any further transport work in the meantime.
class SourceRequestDeadline {
  SourceRequestDeadline(this.timeout, {this.canContinue});

  static final Object _key = Object();

  final Duration timeout;
  final bool Function()? canContinue;
  final Stopwatch _elapsed = Stopwatch()..start();
  bool _expired = false;

  void expire() => _expired = true;

  Future<T> run<T>(Future<T> Function() execute) =>
      runZoned(execute, zoneValues: {_key: this});

  static bool get isActive => Zone.current[_key] != null;

  static void check() => limitTransportTimeout(null);

  /// Clip an individual, non-shared transport to the operation's remaining time.
  static Duration? limitTransportTimeout(Duration? requested) {
    final deadline = Zone.current[_key] as SourceRequestDeadline?;
    if (deadline == null) return requested;
    final remaining = deadline.timeout - deadline._elapsed.elapsed;
    if (deadline._expired || remaining <= Duration.zero) {
      throw TimeoutException(
        'Source request deadline exceeded',
        deadline.timeout,
      );
    }
    if (deadline.canContinue?.call() == false) {
      throw const SourceRequestDiscardedException();
    }
    return requested == null || remaining < requested ? remaining : requested;
  }
}

class SourceRequestDiscardedException implements Exception {
  const SourceRequestDiscardedException();
}

/// Counts transport starts for one diagnostic operation without logging URLs,
/// headers or bodies. Browser redirects and subresources are not counted.
class SourceTransportMetrics {
  static final Object _key = Object();

  int _http = 0;
  int _webView = 0;
  int get http => _http;
  int get webView => _webView;

  Future<T> run<T>(Future<T> Function() execute) =>
      runZoned(execute, zoneValues: {_key: this});

  static void recordHttp() {
    final metrics = Zone.current[_key] as SourceTransportMetrics?;
    if (metrics != null) metrics._http++;
  }

  static void recordWebView() {
    final metrics = Zone.current[_key] as SourceTransportMetrics?;
    if (metrics != null) metrics._webView++;
  }
}
