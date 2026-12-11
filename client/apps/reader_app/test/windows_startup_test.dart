import 'dart:async';

import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/windows_startup.dart';

void main() {
  testWidgets('Windows shows Re until app initialization resolves', (
    tester,
  ) async {
    final pending = Completer<Widget>();
    await tester.pumpWidget(WindowsStartup(application: pending.future));
    expect(find.byType(ReadingReLogo), findsOneWidget);
    expect(find.text('阅读 Re'), findsOneWidget);
    pending.complete(const SizedBox(key: ValueKey('first-app-frame')));
    await tester.pump();
    expect(find.byType(ReadingReLogo), findsNothing);
    expect(find.byKey(const ValueKey('first-app-frame')), findsOneWidget);
  });
}
