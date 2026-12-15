import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/feature_settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void _mockPackageInfoVersion(String version) {
  const channel = MethodChannel('dev.fluttercommunity.plus/package_info');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, 'getAll');
    return <String, Object?>{'version': version};
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

Widget _wrapApp(Widget child) {
  return MaterialApp(
    theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.slateTeal),
    home: child,
  );
}

void main() {
  test('version comparison and GitHub release parsing handle tag formats', () {
    expect(hasNewerReleaseVersion('3.26.121401', '3.26.121501'), isTrue);
    expect(hasNewerReleaseVersion('3.27.010101', '3.27.10101'), isFalse);
    expect(hasNewerReleaseVersion('3.26.121401', 'v3.27.010101'), isTrue);
    expect(hasNewerReleaseVersion('3.26.121401', '3.26.121301'), isFalse);

    final parsed = AppReleaseInfo.fromGitHubJson(<String, Object?>{
      'tag_name': 'v3.26.121501',
      'body': '## 主要改动\n- 新增版本更新检查',
      'html_url': 'https://github.com/lateautumn2/legado-Re/releases/tag/3.26.121501',
      'published_at': '2026-12-15T06:00:00Z',
    });
    expect(parsed.version, '3.26.121501');
    expect(parsed.releaseNotes, contains('新增版本更新检查'));
    expect(parsed.releaseUrl, contains('releases/tag/3.26.121501'));
    expect(parsed.publishedAt, isNotNull);
  });

  testWidgets(
    'AboutScreen shows top-right red dot on newer version and opens release notes dialog on tap',
    (tester) async {
      _mockPackageInfoVersion('3.26.121401');
      String? openedUrl;

      await tester.pumpWidget(
        _wrapApp(
          AboutScreen(
            onOpenAgreement: () {},
            onOpenPrivacy: () {},
            onCheckUpdate: (_) async => const AppReleaseInfo(
              version: '3.26.121501',
              releaseNotes: '- 优化关于页版本检测\n- 修复若干体验问题',
              releaseUrl: 'https://github.com/lateautumn2/legado-Re/releases/tag/3.26.121501',
            ),
            onOpenReleasePage: (url) => openedUrl = url,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pill = find.text('版本 3.26.121401');
      final badge = find.byKey(const ValueKey<String>('about-update-badge'));
      expect(pill, findsOneWidget);
      expect(badge, findsOneWidget);

      // Badge is positioned near the top-right corner of the version pill.
      final pillRect = tester.getRect(find.byType(MinimalPill));
      final badgeCenter = tester.getCenter(badge);
      expect(badgeCenter.dx, greaterThan(pillRect.center.dx));
      expect(badgeCenter.dy, lessThan(pillRect.center.dy));

      await tester.tap(pill);
      await tester.pumpAndSettle();

      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.text('3.26.121401'), findsOneWidget);
      expect(find.text('3.26.121501'), findsOneWidget);
      expect(find.textContaining('优化关于页版本检测'), findsOneWidget);

      await tester.tap(find.text('前往下载'));
      await tester.pumpAndSettle();
      expect(
        openedUrl,
        'https://github.com/lateautumn2/legado-Re/releases/tag/3.26.121501',
      );
    },
  );

  testWidgets(
    'AboutScreen manual check reports up-to-date and handles errors gracefully',
    (tester) async {
      _mockPackageInfoVersion('3.26.121401');
      var checkCalls = 0;
      var shouldFail = true;
      var returnNewer = false;

      await tester.pumpWidget(
        _wrapApp(
          AboutScreen(
            onOpenAgreement: () {},
            onOpenPrivacy: () {},
            onCheckUpdate: (_) async {
              checkCalls++;
              if (shouldFail) {
                throw StateError('offline');
              }
              return AppReleaseInfo(
                version: returnNewer ? '3.26.121501' : '3.26.121401',
                releaseNotes: '更新说明正文',
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Background auto-check fails silently without snackbar or red dot.
      expect(checkCalls, 1);
      expect(find.byKey(const ValueKey<String>('about-update-badge')), findsNothing);
      expect(find.textContaining('检查更新失败'), findsNothing);

      // Manual tap when failing surfaces snackbar.
      await tester.tap(find.text('版本 3.26.121401'));
      await tester.pumpAndSettle();
      expect(checkCalls, 2);
      expect(find.text('检查更新失败，请检查网络后重试'), findsOneWidget);

      // Manual tap when up-to-date shows latest-version snackbar.
      shouldFail = false;
      await tester.tap(find.text('版本 3.26.121401'));
      await tester.pumpAndSettle();
      expect(checkCalls, 3);
      expect(find.text('当前已是最新版本 (3.26.121401)'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('about-update-badge')), findsNothing);

      // Subsequent manual tap discovers newer version, shows red dot and dialog.
      returnNewer = true;
      await tester.tap(find.text('版本 3.26.121401'));
      await tester.pumpAndSettle();
      expect(checkCalls, 4);
      expect(find.byKey(const ValueKey<String>('about-update-badge')), findsOneWidget);
      expect(find.text('发现新版本'), findsOneWidget);
      expect(find.text('更新说明正文'), findsOneWidget);
    },
  );
}
