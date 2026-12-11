import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('WebDAV actions show floating results, not inline status', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
        home: BackupConfigScreen(
          settings: const AppSettings(),
          onUpdateSettings: (_) async {},
          onTestWebDav: () async => true,
          onPushWebDav: () async => '上传完成',
          onPullWebDav: () async => throw StateError('恢复失败'),
        ),
      ),
    );

    Future<void> check(String action, String message) async {
      final button = find.text(action);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final tip = find.byType(SnackBar);
      expect(tip, findsOneWidget);
      expect(tester.widget<SnackBar>(tip).behavior, SnackBarBehavior.floating);
      expect(
        find.descendant(of: tip, matching: find.textContaining(message)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.textContaining(message),
        ),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(tip, findsNothing);
    }

    await check('测试连接', 'WebDAV 连接测试通过');
    await check('上传到 WebDAV', '上传完成');
    await check('从 WebDAV 恢复', '恢复失败');
  });
}
