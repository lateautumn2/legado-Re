import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

Future<T?> showFloatingSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  String? title,
  EdgeInsetsGeometry? contentPadding,
}) {
  final resolvedTitle = title?.trim();
  final hasTitle = resolvedTitle != null && resolvedTitle.isNotEmpty;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    sheetAnimationStyle:
        (MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.reduceMotionOf(context))
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 290),
            reverseDuration: Duration(milliseconds: 220),
          ),
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    builder: (sheetContext) {
      final tokens = sheetContext.tokens;
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;

      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + bottomInset),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Material(
                color: tokens.cardSurface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(
                    color: tokens.hairlineBorder,
                    width: tokens.hairlineWidth,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 34,
                        height: 3.5,
                        decoration: BoxDecoration(
                          color: tokens.hairlineBorder,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    if (hasTitle) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 14, 10),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                resolvedTitle,
                                style: TextStyle(
                                  color: tokens.inkPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(sheetContext).pop(),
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
      );
    },
  );
}
