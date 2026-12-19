import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:vol_spotter_android/vol_spotter_android.dart';
import 'package:vol_spotter_platform_interface/vol_spotter_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

class ReaderPlatformController with WidgetsBindingObserver {
  ReaderPlatformController({
    ValueChanged<int>? onVolumeKeyTurn,
    @visibleForTesting Future<void> Function(bool)? toggleWakeLock,
  }) : _onVolumeKeyTurn = onVolumeKeyTurn,
       _toggleWakeLock =
           toggleWakeLock ??
           ((enabled) => WakelockPlus.toggle(enable: enabled)) {
    final binding = WidgetsBinding.instance;
    _readerIsActive =
        binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    binding.addObserver(this);
  }

  static final _volumeButtons = VolSpotterAndroid();
  // Serialize operations on plugins shared by all reader routes.
  static Future<void> _pendingWake = Future.value();
  static Future<void> _pendingVolume = Future.value();
  static ReaderPlatformController? _volumeOwner;
  static ReaderPlatformController? _wakeOwner;

  final ValueChanged<int>? _onVolumeKeyTurn;
  final Future<void> Function(bool) _toggleWakeLock;
  bool _disposed = false;
  bool _statusBarHidden = false;
  bool _keepScreenOn = false;
  late bool _readerIsActive;
  ReaderScreenWakeMode _screenWakeMode = ReaderScreenWakeMode.system;
  Timer? _screenWakeTimer;
  bool _wantsVolumeKeys = false;
  StreamSubscription<ButtonEvent>? _volumeSubscription;

  static bool get supportsVolumeKeys =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isMobilePlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool get supportsScreenWake =>
      isMobilePlatform ||
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows);

  Future<void> setHideStatusBar(bool hidden) async {
    if (_disposed || _statusBarHidden == hidden) return;
    _statusBarHidden = hidden;
    if (!isMobilePlatform) return;
    await _ignorePlatformErrors(
      () => SystemChrome.setEnabledSystemUIMode(
        hidden ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
  }

  void setScreenWakeMode(ReaderScreenWakeMode mode) {
    if (_disposed || mode == _screenWakeMode) return;
    _screenWakeMode = mode;
    _applyScreenWakeMode();
  }

  void noteReaderInteraction() {
    if (_screenWakeMode.duration != null) _applyScreenWakeMode();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_readerIsActive == active) return;
    _readerIsActive = active;
    _applyScreenWakeMode();
    unawaited(_syncVolumeKeys());
  }

  void _applyScreenWakeMode() {
    _screenWakeTimer?.cancel();
    _screenWakeTimer = null;
    if (_disposed || !supportsScreenWake) return;

    final enabled =
        _readerIsActive && _screenWakeMode != ReaderScreenWakeMode.system;
    _setKeepScreenOn(enabled);
    final duration = _screenWakeMode.duration;
    if (enabled && duration != null) {
      _screenWakeTimer = Timer(duration, () {
        _screenWakeTimer = null;
        _setKeepScreenOn(false);
      });
    }
  }

  void _setKeepScreenOn(bool enabled) {
    if (_keepScreenOn == enabled || !supportsScreenWake) return;
    _keepScreenOn = enabled;
    _pendingWake = _pendingWake.then((_) async {
      if (enabled) {
        _wakeOwner = this;
      } else if (_wakeOwner == this) {
        _wakeOwner = null;
      } else {
        return;
      }
      await _ignorePlatformErrors(() => _toggleWakeLock(enabled));
    }).catchError((Object _) {});
  }

  Future<void> setVolumeKeyIntercept(bool enabled) {
    if (_disposed || _wantsVolumeKeys == enabled) return Future.value();
    _wantsVolumeKeys = enabled;
    return _syncVolumeKeys();
  }

  Future<void> _syncVolumeKeys() {
    if (!supportsVolumeKeys) return Future.value();
    return _pendingVolume = _pendingVolume.then((_) async {
      final enable = !_disposed && _readerIsActive && _wantsVolumeKeys;
      if (!enable) {
        if (_volumeOwner == this) await _stopVolumeKeys();
        return;
      }
      if (_volumeOwner == this) return;
      await _volumeOwner?._stopVolumeKeys();

      _volumeOwner = this;
      _volumeSubscription = _volumeButtons.buttonEvents.listen(
        _onVolumeEvent,
        onError: (Object _) {
          // Leave hardware keys working normally if the event stream fails.
          unawaited(setVolumeKeyIntercept(false));
        },
      );
      final started = await _ignorePlatformErrors(
        () => _volumeButtons.startListening(
          config: const VolSpotterConfig(interceptVolumeEvents: true),
        ),
      );
      if (!started) await _stopVolumeKeys();
    }).catchError((Object _) {});
  }

  void _onVolumeEvent(ButtonEvent event) {
    if (_disposed ||
        !_readerIsActive ||
        !_wantsVolumeKeys ||
        _volumeOwner != this ||
        event.action is! ButtonPressed) {
      return;
    }
    switch (event.button) {
      case VolumeUpButton():
        _onVolumeKeyTurn?.call(-1);
      case VolumeDownButton():
        _onVolumeKeyTurn?.call(1);
      default:
        break;
    }
  }

  Future<void> _stopVolumeKeys() async {
    _volumeOwner = null;
    await _ignorePlatformErrors(_volumeButtons.stopListening);
    await _ignorePlatformErrors(() async {
      await _volumeSubscription?.cancel();
    });
    _volumeSubscription = null;
  }

  static Future<bool> _ignorePlatformErrors(
    Future<void> Function() operation,
  ) async {
    try {
      await operation();
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _screenWakeTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _setKeepScreenOn(false);
    unawaited(_syncVolumeKeys());
    if (isMobilePlatform && _statusBarHidden) {
      unawaited(
        _ignorePlatformErrors(
          () => SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
        ),
      );
    }
  }
}
