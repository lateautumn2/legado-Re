import 'package:feature_reader/feature_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const methods = MethodChannel('vol_spotter_android');
  const events = MethodChannel('vol_spotter_android/events');

  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('Android intercepts only while requested and foregrounded', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger = binding.defaultBinaryMessenger;
    final log = <String>[];
    messenger.setMockMethodCallHandler(methods, (call) async {
      log.add(call.method);
      if (call.method == 'startListening') {
        expect(call.arguments, {
          'interceptVolumeEvents': true,
          'interceptPowerEvents': false,
        });
      }
      return null;
    });
    final eventLog = <String>[];
    messenger.setMockMethodCallHandler(events, (call) async {
      eventLog.add(call.method);
      return null;
    });
    Future<void> send(String button, String action) async {
      await messenger.handlePlatformMessage(
        events.name,
        const StandardMethodCodec().encodeSuccessEnvelope({
          'button': button,
          'action': action,
        }),
        null,
      );
      await Future<void>.delayed(Duration.zero);
    }

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final turns = <int>[];
    final controller = ReaderPlatformController(onVolumeKeyTurn: turns.add);
    await controller.setVolumeKeyIntercept(true);
    await controller.setVolumeKeyIntercept(true);
    expect(log, ['startListening']);
    await send('volumeUp', 'pressed');
    await send('volumeUp', 'released');
    await send('power', 'pressed');
    await send('volumeDown', 'pressed');
    expect(turns, [-1, 1]);

    controller.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await Future<void>.delayed(Duration.zero);
    expect(log.last, 'stopListening');
    expect(turns, [-1, 1]);

    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(log.last, 'startListening', reason: 'native event calls: $eventLog');
    await send('volumeDown', 'pressed');
    expect(turns, [-1, 1, 1]);
    await controller.setVolumeKeyIntercept(false); // Sheet, lock or TTS.
    expect(log.last, 'stopListening');

    await controller.setVolumeKeyIntercept(true);
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(log, [
      'startListening',
      'stopListening',
      'startListening',
      'stopListening',
      'startListening',
      'stopListening',
    ]);
  });

  test('iOS does not try to intercept system volume', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(ReaderPlatformController.supportsVolumeKeys, isFalse);
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      methods,
      (call) async => fail('Unexpected volume call: ${call.method}'),
    );
    final controller = ReaderPlatformController();
    await controller.setVolumeKeyIntercept(true);
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
  });
}
