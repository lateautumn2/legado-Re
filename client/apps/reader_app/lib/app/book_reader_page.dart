import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The reader stays mounted at its full layout size throughout the motion.
/// Only its paint is transformed, so the chapter is not paginated repeatedly.
class BookReaderPage extends Page<void> {
  const BookReaderPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    required this.book,
    required this.child,
  });

  static const openDuration = Duration(milliseconds: 680);
  static const closeDuration = Duration(milliseconds: 520);

  final Book book;
  final Widget child;

  @override
  PageRoute<void> createRoute(BuildContext context) => _BookReaderRoute(this);
}

class _BookReaderRoute extends PageRoute<void> {
  _BookReaderRoute(BookReaderPage page)
    : super(settings: page, allowSnapshotting: false);

  bool _opened = false;

  BookReaderPage get _page => settings as BookReaderPage;

  @override
  Duration get transitionDuration => BookReaderPage.openDuration;

  @override
  Duration get reverseTransitionDuration => BookReaderPage.closeDuration;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  // The origin stays still. In particular, don't trigger an overlapping
  // Material transition on the detail screen or on the bookshelf shell.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) => false;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Semantics(
    scopesRoute: true,
    explicitChildNodes: true,
    child: _page.child,
  );

  @override
  void handleCommitBackGesture() {
    final nav = navigator;
    final anim = controller;
    if (nav == null || anim == null) return;
    // Finish from the frame at the user's finger. Flutter's default shared
    // element transition instead restarts from fully open after committing.
    if (isCurrent) {
      nav.pop();
      if (isCurrent) {
        handleCancelBackGesture();
        return;
      }
    }
    if (!anim.isAnimating) {
      nav.didStopUserGesture();
      return;
    }
    void finish(AnimationStatus status) {
      if (status.isAnimating) return;
      anim.removeStatusListener(finish);
      if (nav.mounted) nav.didStopUserGesture();
    }

    anim.addStatusListener(finish);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final platform = Theme.of(context).platform;
    final cover = _page.book;
    Widget surface = AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, content) {
        final settled = animation.value == 1;
        if (!offstage && controller?.isCompleted == true) _opened = true;
        final reduced = AppMotion.reduced(context);
        final frame = settled || reduced
            ? const _BookFrame.open()
            : _opened
            ? _BookFrame.closing(1 - animation.value)
            : _BookFrame.opening(animation.value);
        return _BookSurface(
          frame: frame,
          interactive: settled || reduced,
          cover: cover,
          child: content!,
        );
      },
    );
    if (platform == TargetPlatform.android) {
      surface = _PredictiveBookBack(route: this, child: surface);
    } else if (platform == TargetPlatform.iOS) {
      // Keep iOS's standard leading-edge detector; the book transition owns
      // the paint and reads the controller driven by that detector.
      surface = const PageTransitionsTheme().builders[TargetPlatform.iOS]!
          .buildTransitions(
            this,
            context,
            kAlwaysCompleteAnimation,
            kAlwaysDismissedAnimation,
            surface,
          );
    }
    return surface;
  }
}

class _BookFrame {
  const _BookFrame({
    required this.size,
    required this.hinge,
    required this.backdrop,
    required this.readerVisible,
    required this.coverOpacity,
  });

  const _BookFrame.open()
    : this(
        size: 1,
        hinge: 1,
        backdrop: 0,
        readerVisible: true,
        coverOpacity: 0,
      );

  factory _BookFrame.opening(double t) {
    final growth = _phase(t, 0, .58);
    final turn = _phase(t, .58, .94);
    return _BookFrame(
      size: .85 * growth + .15 * _phase(t, .85, 1),
      hinge: turn,
      backdrop: .38 * _phase(t, 0, .33),
      readerVisible: t >= .58,
      coverOpacity: _phase(t, 0, .13),
    );
  }

  factory _BookFrame.closing(double t) {
    final shrink = _phase(t, 0, .61);
    final fold = _phase(t, .61, .93);
    return _BookFrame(
      size: 1 - shrink,
      hinge: 1 - fold,
      backdrop: .38 * _phase(t, 0, .49) * (1 - _phase(t, .86, 1)),
      readerVisible: true,
      coverOpacity: 1 - _phase(t, .91, 1),
    );
  }

  static double _phase(double t, double start, double end) => Curves
      .easeInOutCubic
      .transform(((t - start) / (end - start)).clamp(0.0, 1.0));

  /// Interpolation from a closed, small hardback to the spread-sized page.
  final double size;

  /// 0 puts the cover on the paper; 1 turns it edge-on around its spine.
  final double hinge;
  final double backdrop;
  final bool readerVisible;
  final double coverOpacity;
}

class _BookSurface extends StatelessWidget {
  const _BookSurface({
    required this.frame,
    required this.interactive,
    required this.cover,
    required this.child,
  });

  final _BookFrame frame;
  final bool interactive;
  final Book cover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        const coverAspect = .68;
        final smallHeight = math.min(size.height * .41, size.width * .62);
        final largeHeight = math.min(
          size.height * .84,
          size.width * .86 / coverAspect,
        );
        final closedGrowth = (frame.size / .85).clamp(0.0, 1.0);
        final coverHeight =
            smallHeight + (largeHeight - smallHeight) * closedGrowth;
        final coverWidth = coverHeight * coverAspect;
        final openGrowth = ((frame.size - .85) / .15).clamp(0.0, 1.0);
        final width = coverWidth + (size.width - coverWidth) * openGrowth;
        final height = coverHeight + (size.height - coverHeight) * openGrowth;
        final book = Rect.fromCenter(
          center: size.center(Offset.zero),
          width: width,
          height: height,
        );
        final coverRect = Rect.fromLTWH(
          book.left,
          book.center.dy - coverHeight / 2,
          coverWidth,
          coverHeight,
        );
        final radius = Radius.circular(10 * (1 - frame.size));
        final scale = size.width > 0 && size.height > 0
            ? math.max(width / size.width, height / size.height)
            : 1.0;
        final paperVisible =
            frame.readerVisible && (frame.hinge > 0 || frame.coverOpacity > 0);
        return AbsorbPointer(
          absorbing: !interactive,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (frame.backdrop > 0)
                ColoredBox(
                  color: palette.scrim.withValues(alpha: frame.backdrop),
                ),
              if (!interactive && (paperVisible || frame.coverOpacity > 0))
                Positioned.fromRect(
                  rect: book,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(radius),
                      boxShadow: [
                        BoxShadow(
                          color: palette.shadow.withValues(
                            alpha: .34 * frame.coverOpacity,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, 9),
                        ),
                      ],
                    ),
                  ),
                ),
              Positioned.fill(
                key: const ValueKey('reader-book-body-layer'),
                child: ExcludeSemantics(
                  excluding: !interactive,
                  child: Opacity(
                    opacity: paperVisible
                        ? frame.hinge == 0
                              ? frame.coverOpacity
                              : 1
                        : 0,
                    child: ClipRRect(
                      clipper: interactive ? null : _BookClip(book, radius),
                      clipBehavior: interactive ? Clip.none : Clip.hardEdge,
                      child: Transform.scale(
                        key: const ValueKey('reader-book-paper'),
                        scale: scale,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
              if (size.width > 0 &&
                  size.height > 0 &&
                  frame.hinge < 1 &&
                  frame.coverOpacity > 0)
                Positioned.fromRect(
                  rect: coverRect,
                  child: ExcludeSemantics(
                    child: Transform(
                      key: const ValueKey('reader-book-hinge'),
                      alignment: Alignment.centerLeft,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, -.0007)
                        ..rotateY(-math.pi / 2 * frame.hinge),
                      child: Opacity(
                        opacity: frame.coverOpacity,
                        child: MinimalBookCover(
                          title: cover.title,
                          author: cover.author,
                          coverUrl: cover.coverUrl,
                          mediaLabel: '',
                          local: cover.isLocal,
                          showMediaBadge: false,
                          borderRadius: 8,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _BookClip extends CustomClipper<RRect> {
  const _BookClip(this.rect, this.radius);

  final Rect rect;
  final Radius radius;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(rect, radius);

  @override
  bool shouldReclip(_BookClip oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}

/// The event API exposed by Flutter for the Android system back gesture.
/// A button back falls through to the existing Navigator/GoRouter handling.
class _PredictiveBookBack extends StatefulWidget {
  const _PredictiveBookBack({required this.route, required this.child});

  final _BookReaderRoute route;
  final Widget child;

  @override
  State<_PredictiveBookBack> createState() => _PredictiveBookBackState();
}

class _PredictiveBookBackState extends State<_PredictiveBookBack>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent event) {
    if (event.isButtonEvent ||
        !widget.route.isCurrent ||
        !widget.route.popGestureEnabled ||
        AppMotion.reduced(context)) {
      return false;
    }
    widget.route.handleStartBackGesture(progress: 1 - event.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent event) => widget
      .route
      .handleUpdateBackGestureProgress(progress: 1 - event.progress);

  @override
  void handleCancelBackGesture() => widget.route.handleCancelBackGesture();

  @override
  void handleCommitBackGesture() => widget.route.handleCommitBackGesture();

  @override
  Widget build(BuildContext context) => widget.child;
}
