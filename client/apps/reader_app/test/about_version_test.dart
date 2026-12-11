import 'package:feature_settings/feature_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('about renders the installed app version, not an online tag', (
    tester,
  ) async {
    const channel = MethodChannel('io.legado.reader_app/reader_platform');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getAppVersion');
      return '3.27.10101';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: AboutScreen(onOpenAgreement: () {}, onOpenPrivacy: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('版本 3.27.010101'), findsOneWidget);
  });
}
