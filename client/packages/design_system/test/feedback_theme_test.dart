import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final preset in [
    ThemePreset.paperLight,
    ThemePreset.warmPaper,
    ThemePreset.inkDark,
  ]) {
    testWidgets('feedback surfaces use the $preset palette', (tester) async {
      final theme = AppTheme.build(preset, AccentPreset.terracotta);
      final tokens = theme.extension<AppTokens>()!;
      final tooltip = GlobalKey<TooltipState>();
      var actionUsed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () =>
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('操作完成提示'),
                              action: SnackBarAction(
                                label: '撤销',
                                onPressed: () => actionUsed = true,
                              ),
                            ),
                          ),
                      child: const Text('显示提示'),
                    ),
                    Tooltip(
                      key: tooltip,
                      message: '按钮使用说明',
                      child: const Icon(Icons.info_outline),
                    ),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('确认操作'),
                          content: const Text('提示内容'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('取消'),
                            ),
                          ],
                        ),
                      ),
                      child: const Text('打开确认框'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('显示提示'));
      await tester.pumpAndSettle();
      final snackbar = find.byType(SnackBar);
      final snackSurface = tester.widget<Material>(
        find.descendant(
          of: snackbar,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material && widget.color == tokens.cardSurface,
          ),
        ),
      );
      final snackShape = snackSurface.shape! as RoundedRectangleBorder;
      expect(snackShape.borderRadius, BorderRadius.circular(tokens.radiusPill));
      expect(snackShape.side.color, tokens.hairlineBorder);
      expect(
        DefaultTextStyle.of(tester.element(find.text('操作完成提示'))).style.color,
        tokens.inkPrimary,
      );
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(actionUsed, isTrue);

      expect(tooltip.currentState!.ensureTooltipVisible(), isTrue);
      await tester.pumpAndSettle();
      final tip = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('按钮使用说明', findRichText: true),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((widget) => widget.decoration)
          .whereType<BoxDecoration>()
          .singleWhere((decoration) => decoration.color == tokens.cardSurface);
      expect(tip.borderRadius, BorderRadius.circular(tokens.radiusPill));
      expect((tip.border! as Border).top.color, tokens.hairlineBorder);

      Tooltip.dismissAllToolTips();
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开确认框'));
      await tester.pumpAndSettle();
      final dialogSurface = tester.widget<Material>(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material && widget.color == tokens.cardSurface,
          ),
        ),
      );
      final dialogShape = dialogSurface.shape! as RoundedRectangleBorder;
      expect(
        dialogShape.borderRadius,
        BorderRadius.circular(tokens.radiusCard),
      );
      expect(dialogShape.side.color, tokens.hairlineBorder);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
    });
  }
}
