import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

Future<T?> showFloatingSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  List<Widget>? titleActions,
  EdgeInsetsGeometry? contentPadding,
}) {
  final resolvedTitle = title?.trim();
  final hasTitle = resolvedTitle != null && resolvedTitle.isNotEmpty;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle: AppMotion.reduced(context)
        ? AnimationStyle.noAnimation
        : AppMotion.sheet,
    // Only the inset panel should draw a frame, never the modal host.
    shape: const RoundedRectangleBorder(),
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    builder: (sheetContext) {
      final tokens = sheetContext.tokens;
      final finish = AppComponentStyle.of(sheetContext);
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;

      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            finish.sheetInset,
            12,
            finish.sheetInset,
            12 + bottomInset,
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: DecoratedBox(
                decoration: finish.decoration(tokens, AppSurfaceRole.sheet),
                child: Material(
                  type: MaterialType.transparency,
                  shape: RoundedRectangleBorder(
                    borderRadius: finish.radius(tokens, AppSurfaceRole.sheet),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: finish.adorn(
                    tokens,
                    AppSurfaceRole.sheet,
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        const SizedBox(height: 10),
                        Center(
                          child: Container(
                            width: finish.ruled ? 30 : 42,
                            height: finish.ruled ? 2 : 4,
                            decoration: BoxDecoration(
                              color: tokens.inkMuted.withValues(alpha: .4),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                        if (hasTitle) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 10, 10, 4),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    resolvedTitle,
                                    style: TextStyle(
                                      color: tokens.inkPrimary,
                                      fontSize: 18,
                                      fontFamily: finish.serif ? 'serif' : null,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (titleActions != null) ...titleActions,
                                IconButton(
                                  tooltip: '关闭',
                                  onPressed: () =>
                                      Navigator.of(sheetContext).pop(),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: tokens.inkMuted,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                          ),
                          const HairlineDivider(),
                        ],
                        Flexible(
                          child: SingleChildScrollView(
                            padding:
                                contentPadding ??
                                const EdgeInsets.fromLTRB(20, 16, 20, 20),
                            child: builder(sheetContext),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
