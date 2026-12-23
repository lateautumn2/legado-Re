import 'dart:ui' show ImageFilter;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/floating_sheet.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

const double kTocWideDrawerBreakpoint = 600.0;
const double _kTocDrawerRadius = 22.0;

bool isTocWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kTocWideDrawerBreakpoint;

double resolveTocListHeight(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  if (isTocWideLayout(context)) {
    return (size.height - MediaQuery.paddingOf(context).vertical - 150.0).clamp(
      380.0,
      760.0,
    );
  }
  return (size.height * 0.56).clamp(320.0, 520.0);
}

Future<T?> showTocAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  if (!isTocWideLayout(context)) {
    return showFloatingSheet<T>(
      context: context,
      contentPadding: const EdgeInsets.only(top: 2, bottom: 14),
      builder: builder,
    );
  }

  final tokens = context.tokens;
  final isDark =
      ThemeData.estimateBrightnessForColor(tokens.canvasBg) == Brightness.dark;
  final reduced = AppMotion.reduced(context);

  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭目录',
    barrierColor: Colors.black.withValues(alpha: isDark ? 0.34 : 0.16),
    transitionDuration: reduced
        ? Duration.zero
        : (AppMotion.sheet.duration ?? AppMotion.dialog),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final dialogTokens = dialogContext.tokens;
      final finish = AppComponentStyle.of(dialogContext);
      final screenSize = MediaQuery.sizeOf(dialogContext);
      final padding = MediaQuery.paddingOf(dialogContext);
      final viewInsets = MediaQuery.viewInsetsOf(dialogContext);
      final drawerWidth = (screenSize.width * 0.44).clamp(360.0, 440.0);
      final borderRadius = BorderRadius.circular(_kTocDrawerRadius);

      final content = SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: builder(dialogContext),
        ),
      );

      final Widget panel;
      if (finish.style == AppStyle.liquidGlass) {
        // Use a single 16px frosted blur inside ClipRRect, and apply card-role
        // adornment outside so shadow and specular rim frame the blurred glass
        // without double-stacking BackdropFilter.
        panel = finish.adorn(
          dialogTokens,
          AppSurfaceRole.card,
          RepaintBoundary(
            child: ClipRRect(
              borderRadius: borderRadius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: DecoratedBox(
                  decoration: finish.decoration(
                    dialogTokens,
                    AppSurfaceRole.sheet,
                    radius: _kTocDrawerRadius,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    shape: RoundedRectangleBorder(borderRadius: borderRadius),
                    clipBehavior: Clip.antiAlias,
                    child: content,
                  ),
                ),
              ),
            ),
          ),
          borderRadius: _kTocDrawerRadius,
        );
      } else {
        panel = DecoratedBox(
          decoration: finish.decoration(
            dialogTokens,
            AppSurfaceRole.sheet,
            radius: _kTocDrawerRadius,
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: RoundedRectangleBorder(borderRadius: borderRadius),
            clipBehavior: Clip.antiAlias,
            child: finish.adorn(
              dialogTokens,
              AppSurfaceRole.sheet,
              content,
              borderRadius: _kTocDrawerRadius,
            ),
          ),
        );
      }

      return Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            padding.top + 14,
            padding.right + 14,
            padding.bottom + viewInsets.bottom + 14,
          ),
          child: SizedBox(
            width: drawerWidth,
            height: double.infinity,
            child: panel,
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      if (reduced) return child;
      final progress = animation.drive(CurveTween(curve: AppMotion.settle));
      return FadeTransition(
        opacity: progress,
        child: SlideTransition(
          position: progress.drive(
            Tween<Offset>(begin: const Offset(0.14, 0), end: Offset.zero),
          ),
          child: child,
        ),
      );
    },
  );
}
