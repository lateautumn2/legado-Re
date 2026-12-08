import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ReaderPlatformController {
  ReaderPlatformController({
    ValueChanged<int>? onVolumeKeyTurn,
  }) : _onVolumeKeyTurn = onVolumeKeyTurn {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const MethodChannel _channel =
      MethodChannel('io.legado.reader_app/reader_platform');

  final ValueChanged<int>? _onVolumeKeyTurn;
  bool _disposed = false;
  bool _statusBarHidden = false;
  bool _keepScreenOn = false;
  bool _volumeKeyIntercepted = false;

  static bool get isMobilePlatform {
    if (kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (_disposed) {
      return null;
    }
    if (call.method == 'volumeKey') {
      final dir = call.arguments;
      if (dir == 'up') {
        _onVolumeKeyTurn?.call(-1);
      } else if (dir == 'down') {
        _onVolumeKeyTurn?.call(1);
      }
    }
    return null;
  }

  Future<void> setHideStatusBar(bool hidden) async {
    if (_disposed || _statusBarHidden == hidden) {
      return;
    }
    _statusBarHidden = hidden;
    if (!isMobilePlatform) {
      return;
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(
        hidden ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } on MissingPluginException {
      // Ignore in headless tests.
    } on PlatformException {
      // Ignore platform UI mode errors.
    }
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    if (_disposed || _keepScreenOn == enabled) {
      return;
    }
    _keepScreenOn = enabled;
    if (!isMobilePlatform) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', enabled);
    } on MissingPluginException {
      // Ignore in headless tests / desktop.
    } on PlatformException {
      // Ignore platform flag errors.
    }
  }

  Future<void> setVolumeKeyIntercept(bool enabled) async {
    if (_disposed || _volumeKeyIntercepted == enabled) {
      return;
    }
    _volumeKeyIntercepted = enabled;
    if (!isMobilePlatform) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('setVolumeKeyIntercept', enabled);
    } on MissingPluginException {
      // Ignore in headless tests / desktop.
    } on PlatformException {
      // Ignore platform key intercept errors.
    }
  }

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _channel.setMethodCallHandler(null);
    if (isMobilePlatform) {
      if (_statusBarHidden) {
        unawaited(
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge).catchError(
            (_) {},
          ),
        );
      }
      if (_keepScreenOn) {
        unawaited(
          _channel
              .invokeMethod<void>('setKeepScreenOn', false)
              .catchError((_) {}),
        );
      }
      if (_volumeKeyIntercepted) {
        unawaited(
          _channel
              .invokeMethod<void>('setVolumeKeyIntercept', false)
              .catchError((_) {}),
        );
      }
    }
    _statusBarHidden = false;
    _keepScreenOn = false;
    _volumeKeyIntercepted = false;
  }
}
