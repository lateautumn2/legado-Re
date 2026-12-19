import 'package:material_ui/material_ui.dart';

/// Shared timing for surfaces that move together. Keep theme changes on the
/// same widget tree, even when the OS requests instant transitions.
abstract final class AppMotion {
  static const Curve settle = Cubic(.18, .88, .24, 1);
  static const Duration tab = Duration(milliseconds: 210);
  static const Duration theme = Duration(milliseconds: 300);
  static const readerTop = Duration(milliseconds: 180);
  static const readerBottom = Duration(milliseconds: 200);
  static const readerScrim = Duration(milliseconds: 150);
  static const Duration menu = Duration(milliseconds: 195);
  static const Duration pressIn = Duration(milliseconds: 75);
  static const Duration pressOut = Duration(milliseconds: 150);
  static const Duration dialog = Duration(milliseconds: 215);
  static const AnimationStyle sheet = AnimationStyle(
    duration: Duration(milliseconds: 270),
    reverseDuration: Duration(milliseconds: 210),
  );

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.reduceMotionOf(context);

  static final pageTransitions = PageTransitionsTheme(
    builders: {
      ...const PageTransitionsTheme().builders,
      TargetPlatform.android: const _AndroidPageTransitions(),
      TargetPlatform.fuchsia: const _LiftPageTransitions(),
      TargetPlatform.linux: const _LiftPageTransitions(),
      TargetPlatform.macOS: const _LiftPageTransitions(),
      TargetPlatform.windows: const _LiftPageTransitions(),
    },
  );
}

/// Keep Android's predictive back detector mounted, including when a drag
/// is cancelled. For taps we slide an opaque page instead of cross-fading
/// text over a GoRouter shell that has no outgoing animation of its own.
class _AndroidPageTransitions extends PredictiveBackPageTransitionsBuilder {
  const _AndroidPageTransitions();

  static const Curve _routeCurve = Cubic(.22, .86, .30, 1);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 320);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final position = Tween<Offset>(
      begin: const Offset(.18, 0),
      end: Offset.zero,
    ).chain(CurveTween(curve: _routeCurve)).animate(animation);
    return ValueListenableBuilder<bool>(
      valueListenable: route.navigator!.userGestureInProgressNotifier,
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor.withAlpha(255),
        child: child,
      ),
      builder: (context, dragging, surface) {
        return super.buildTransitions(
          route,
          context,
          dragging ? animation : kAlwaysCompleteAnimation,
          dragging ? secondaryAnimation : kAlwaysDismissedAnimation,
          dragging
              ? surface!
              : ColoredBox(
                  color: Theme.of(
                    context,
                  ).scaffoldBackgroundColor.withAlpha(255),
                  child: ClipRect(
                    child: SlideTransition(
                      textDirection: Directionality.of(context),
                      position: position,
                      child: surface,
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _LiftPageTransitions extends PageTransitionsBuilder {
  const _LiftPageTransitions();

  static const Curve _liftCurve = Cubic(.22, .86, .30, 1);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 200);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final progress = animation.drive(CurveTween(curve: _liftCurve));
    // The backing must stay fixed: moving it with the page exposes a strip
    // of the previous header on desktop.
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor.withAlpha(255),
      child: ClipRect(
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, .06),
            end: Offset.zero,
          ).animate(progress),
          child: child,
        ),
      ),
    );
  }
}

/// Presses the visual content, not its hit target. InkWell remains responsible
/// for gesture arbitration, focus, keyboard activation, and semantics.
class AppPressInkWell extends StatefulWidget {
  const AppPressInkWell({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onHover,
    this.borderRadius,
    this.customBorder,
    this.splashColor,
    this.highlightColor,
    this.hoverColor,
    this.focusColor,
    this.focusNode,
    this.mouseCursor,
    this.autofocus = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;
  final Color? splashColor;
  final Color? highlightColor;
  final Color? hoverColor;
  final Color? focusColor;
  final FocusNode? focusNode;
  final MouseCursor? mouseCursor;
  final bool autofocus;

  @override
  State<AppPressInkWell> createState() => _AppPressInkWellState();
}

class _AppPressInkWellState extends State<AppPressInkWell> {
  bool _pressed = false;

  bool get _enabled =>
      widget.onTap != null ||
      widget.onDoubleTap != null ||
      widget.onLongPress != null;

  @override
  void didUpdateWidget(covariant AppPressInkWell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) _pressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return InkWell(
      onTap: widget.onTap,
      onDoubleTap: widget.onDoubleTap,
      onLongPress: widget.onLongPress,
      onHover: widget.onHover,
      borderRadius: widget.borderRadius,
      customBorder: widget.customBorder,
      splashColor: widget.splashColor,
      highlightColor: widget.highlightColor,
      hoverColor: widget.hoverColor,
      focusColor: widget.focusColor,
      splashFactory: reduced ? NoSplash.splashFactory : null,
      focusNode: widget.focusNode,
      mouseCursor: widget.mouseCursor,
      autofocus: widget.autofocus,
      onHighlightChanged: (pressed) {
        // InkWell may emit false synchronously while it rebuilds disabled.
        if (_enabled && _pressed != pressed && mounted) {
          setState(() => _pressed = pressed);
        }
      },
      child: AnimatedScale(
        scale: _pressed && _enabled && !reduced ? .97 : 1,
        duration: reduced
            ? Duration.zero
            : (_pressed ? AppMotion.pressIn : AppMotion.pressOut),
        curve: AppMotion.settle,
        child: widget.child,
      ),
    );
  }
}

/// A shared modal entrance. Keep the standard dialog route for focus trapping,
/// safe areas, keyboard traversal, and explicit navigation results.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  bool useRootNavigator = true,
}) {
  final reduced = AppMotion.reduced(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    useRootNavigator: useRootNavigator,
    animationStyle: reduced
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: AppMotion.dialog,
            curve: AppMotion.settle,
            reverseCurve: Curves.easeIn,
          ),
    builder: (context) {
      final child = builder(context);
      final animation = ModalRoute.of(context)?.animation;
      if (animation == null || reduced) return child;
      final progress = animation.drive(CurveTween(curve: AppMotion.settle));
      return FadeTransition(
        opacity: progress,
        child: ScaleTransition(
          scale: progress.drive(Tween<double>(begin: .94, end: 1)),
          child: SlideTransition(
            position: progress.drive(
              Tween<Offset>(begin: const Offset(0, .025), end: Offset.zero),
            ),
            child: child,
          ),
        ),
      );
    },
  );
}
