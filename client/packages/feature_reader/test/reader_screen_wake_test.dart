import 'package:core_domain/core_domain.dart';
import 'package:feature_reader/src/reader_platform_controller.dart';
import 'package:feature_reader/src/reader_sheets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('timed reading wake resets on interaction and clears on exit', (
    tester,
  ) async {
    const channel = MethodChannel('io.legado.reader_app/reader_platform');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setKeepScreenOn') calls.add(call.arguments);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final controller = ReaderPlatformController();

    controller.setScreenWakeMode(ReaderScreenWakeMode.oneMinute);
    await tester.pump(const Duration(seconds: 45));
    expect(calls, [true]);
    controller.noteReaderInteraction();
    await tester.pump(const Duration(seconds: 45));
    expect(calls, [true]);
    await tester.pump(const Duration(seconds: 15));
    expect(calls, [true, false]);

    controller.noteReaderInteraction();
    await tester.pump();
    expect(calls, [true, false, true]);
    controller.didChangeAppLifecycleState(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 2));
    expect(calls, [true, false, true, false]);
    controller.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, [true, false, true, false, true]);

    controller.setScreenWakeMode(ReaderScreenWakeMode.always);
    await tester.pump(const Duration(minutes: 10));
    expect(calls, [true, false, true, false, true]);
    controller.setScreenWakeMode(ReaderScreenWakeMode.system);
    await tester.pump();
    expect(calls, [true, false, true, false, true, false]);

    controller.setScreenWakeMode(ReaderScreenWakeMode.tenMinutes);
    await tester.pump();
    controller.dispose();
    await tester.pump(const Duration(minutes: 11));
    expect(calls, [true, false, true, false, true, false, true, false]);
  });

  testWidgets('reading settings expose six screen wake choices', (
    tester,
  ) async {
    final updates = <ReaderSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showReaderSettingsSheet(
                  context: context,
                  initialSettings: const ReaderSettings(),
                  onUpdateSettings: updates.add,
                  onLockScreen: () {},
                ),
                child: const Text('Open reader settings'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open reader settings'));
    await tester.pumpAndSettle();
    final chooser = find.byType(PopupMenuButton<ReaderScreenWakeMode>);
    await tester.ensureVisible(chooser);
    await tester.tap(chooser);
    await tester.pumpAndSettle();
    for (final label in ['跟随系统', '1 分钟', '2 分钟', '5 分钟', '10 分钟', '常亮']) {
      expect(find.text(label), findsWidgets);
    }
    await tester.tap(find.text('5 分钟'));
    await tester.pumpAndSettle();
    expect(updates.single.screenWakeMode, ReaderScreenWakeMode.fiveMinutes);
    expect(find.text('5 分钟'), findsOneWidget);
  });
}
