import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_source/feature_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.build(ThemePreset.paperLight, AccentPreset.pureWhite),
        home: child,
      );

  testWidgets('QYSG remote URL source opens dedicated QYSG editor without Legado rule tabs', (tester) async {
    final jsonText = jsonEncode(<String, Object?>{
      'bookSourceUrl': 'https://www.mowan.lol#',
      'bookSourceName': '魔丸小说',
      'enabledExplore': true,
      'enabled': true,
      'bookSourceGroup': '',
      'author': '魔丸',
      'help': false,
      'html': 'https://www.mowan.lol/api/qreadSource',
      'login': true,
      'customButton': false,
      'eventListener': false,
    });
    final source = BookSource.parseSources(jsonText).single;
    BookSource? saved;

    await tester.pumpWidget(
      wrap(
        BookSourceEditScreen(
          initialSource: source,
          onSave: (s) async => saved = s,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('轻悦时光 · 远程'), findsOneWidget);
    expect(find.text('基本配置'), findsOneWidget);
    expect(find.text('HTML / 网址'), findsOneWidget);
    expect(find.text('需要登录'), findsOneWidget);
    expect(find.text('启用帮助'), findsOneWidget);
    expect(find.text('定制按钮'), findsOneWidget);
    expect(find.text('事件监听'), findsOneWidget);
    expect(find.text('搜索'), findsNothing);
    expect(find.text('目录'), findsNothing);
    expect(find.text('正文'), findsNothing);
    expect(find.text('html（html 代码或者网址）'), findsNothing);

    await tester.tap(find.text('HTML / 网址'));
    await tester.pumpAndSettle();
    expect(find.textContaining('远程脚本 URL'), findsOneWidget);
    expect(find.text('https://www.mowan.lol/api/qreadSource'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.isQysg, isTrue);
    expect(saved!.qysgHtml, 'https://www.mowan.lol/api/qreadSource');
    final savedRaw = jsonDecode(saved!.rawJson) as Map<String, dynamic>;
    expect(savedRaw['author'], '魔丸');
    expect(savedRaw['login'], isTrue);
    expect(savedRaw['help'], isFalse);
    expect(savedRaw['customButton'], isFalse);
    expect(savedRaw['eventListener'], isFalse);
    expect(savedRaw['html'], 'https://www.mowan.lol/api/qreadSource');
  });

  testWidgets('Legado source opens dedicated Legado tabs without QYSG switches', (tester) async {
    const source = BookSource(
      url: 'https://example.com',
      name: '测试阅读源',
      searchUrl: 'https://example.com/search?k={{key}}',
    );

    await tester.pumpWidget(
      wrap(
        BookSourceEditScreen(
          initialSource: source,
          onSave: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('阅读'), findsOneWidget);
    expect(find.text('基本'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);
    expect(find.text('详情'), findsOneWidget);
    expect(find.text('目录'), findsOneWidget);
    expect(find.text('正文'), findsOneWidget);
    expect(find.text('JSON'), findsOneWidget);
    expect(find.text('启用帮助'), findsNothing);
    expect(find.text('定制按钮'), findsNothing);
    expect(find.text('事件监听'), findsNothing);
  });

  testWidgets('New source can switch cleanly between Legado and QYSG editor views', (tester) async {
    await tester.pumpWidget(
      wrap(
        BookSourceEditScreen(
          onSave: (_) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('阅读'), findsOneWidget);
    expect(find.text('目录'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('source-format-qysg')));
    await tester.pumpAndSettle();

    expect(find.text('轻悦时光'), findsOneWidget);
    expect(find.text('需要登录'), findsOneWidget);
    expect(find.text('目录'), findsNothing);
  });
}
