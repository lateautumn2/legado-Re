import 'package:material_ui/material_ui.dart';

/// Shared timing for surfaces that move together. Keep theme changes on the
/// same widget tree, even when the OS requests instant transitions.
abstract final class AppMotion {
  static const Curve settle = Cubic(.22, .78, .22, 1);
  static const Duration tab = Duration(milliseconds: 260);
  static const Duration theme = Duration(milliseconds: 310);
  static const Duration menu = Duration(milliseconds: 190);
  static const AnimationStyle sheet = AnimationStyle(
    duration: Duration(milliseconds: 310),
    reverseDuration: Duration(milliseconds: 215),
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

  @override
  Duration get transitionDuration => const Duration(milliseconds: 310);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 235);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final position = Tween<Offset>(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).chain(CurveTween(curve: AppMotion.settle)).animate(animation);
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
              : SlideTransition(
                  textDirection: Directionality.of(context),
                  position: position,
                  child: surface,
                ),
        );
      },
    );
  }
}

class _LiftPageTransitions extends PageTransitionsBuilder {
  const _LiftPageTransitions();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 185);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final progress = animation.drive(CurveTween(curve: AppMotion.settle));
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
