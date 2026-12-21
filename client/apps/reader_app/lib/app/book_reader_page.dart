import 'dart:async';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_bookshelf/feature_bookshelf.dart'
    show ShelfCoverOrigin, ShelfCoverPlane;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_app/app/paper_book_flight.dart';

/// The reader stays mounted at its full layout size throughout the motion.
/// Only its paint is transformed, so the chapter is not paginated repeatedly.
class BookReaderPage extends Page<void> {
  const BookReaderPage({
    super.key,
    super.name,
    super.arguments,
    super.restorationId,
    required this.book,
    this.origin,
    required this.child,
  });

  static const openDuration = Duration(milliseconds: 460);
  static const closeDuration = Duration(milliseconds: 360);
  static const shelfOpenDuration = Duration(milliseconds: 680);
  static const shelfCloseDuration = Duration(milliseconds: 520);

  final ShelfCoverOrigin? origin;
  final Book book;
  final Widget child;

  @override
  PageRoute<void> createRoute(BuildContext context) => _BookReaderRoute(this);
}

class _BookReaderRoute extends PageRoute<void> {
  _BookReaderRoute(BookReaderPage page)
    : super(settings: page, allowSnapshotting: false);

  BookReaderPage get _page => settings as BookReaderPage;

  ImageStream? _coverImageStream;
  ImageStreamListener? _coverImageListener;
  bool _coverWarmed = false;
  bool _disposed = false;

  bool get _hasShelfPlane => _plane != null;

  @override
  Duration get transitionDuration => _hasShelfPlane
      ? BookReaderPage.shelfOpenDuration
      : BookReaderPage.openDuration;

  @override
  Duration get reverseTransitionDuration => _hasShelfPlane
      ? BookReaderPage.shelfCloseDuration
      : BookReaderPage.closeDuration;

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
  TickerFuture didPush() {
    _source = _page.origin;
    _anchor = _source?.bounds;
    _art = _source?.cover;
    _plane = _source?.plane;
    _faceSize = _source?.faceSize;
    _occlusion = _source?.occlusion;
    if (_anchor != null && _art != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) _source!.hidden.value = true;
      });
    } else {
      _source = null;
      _plane = null;
      _faceSize = null;
      _occlusion = null;
      _warmCoverImage();
    }
    animation!.addStatusListener(_trackReturn);
    return super.didPush();
  }

  // Let the underlying route lay out once before reading its new position.
  // Never move the anchor in the middle of a drag or its cancellation.
  void _trackReturn(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) {
      _source?.hidden.value = false;
    }
    if (status != AnimationStatus.reverse || _source == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || animation!.status != AnimationStatus.reverse) return;
      _anchor = _source!.bounds;
      _art = _source!.cover;
      _plane = _source!.plane;
      _faceSize = _source!.faceSize;
      _occlusion = _source!.occlusion;
    });
  }

  ShelfCoverOrigin? _source;
  Rect? _anchor;
  Widget? _art;
  ShelfCoverPlane? _plane;
  Size? _faceSize;
  Path? _occlusion;

  @override
  void dispose() {
    _disposed = true;
    animation?.removeStatusListener(_trackReturn);
    final source = _source;
    if (source != null && source.hidden.value) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => source.hidden.value = false,
      );
    }
    final stream = _coverImageStream;
    final listener = _coverImageListener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    _coverImageStream = null;
    _coverImageListener = null;
    super.dispose();
  }

  void _warmCoverImage() {
    if (_coverWarmed || _disposed) return;
    _coverWarmed = true;
    final url = _page.book.coverUrl?.trim() ?? '';
    if (!hasRemoteBookCover(url)) return;
    final ctx = navigator?.context;
    if (ctx == null) return;
    final scope = ctx.getInheritedWidgetOfExactType<BookCoverImageScope>();
    final cache = scope?.notifier;
    if (cache == null) return;

    void pinBytes(Uint8List? bytes) {
      if (bytes == null || _disposed) return;
      final provider = ResizeImage.resizeIfNeeded(
        _BookSurface.coverDecodeWidth,
        null,
        MemoryImage(bytes),
      );
      final stream = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((_, _) {}, onError: (_, _) {});
      _coverImageStream = stream;
      _coverImageListener = listener;
      stream.addListener(listener);
    }

    final hot = cache.peek(url);
    if (hot != null) {
      pinBytes(hot);
    } else {
      unawaited(cache.load(url).then(pinBytes));
    }
  }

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
    final theme = Theme.of(context);
    final platform = theme.platform;
    final shadowColor = theme.colorScheme.shadow;
    final scrimColor = theme.colorScheme.scrim;
    final cover = _page.book;
    final cachedChild = RepaintBoundary(child: child);
    final fallbackCover = SizedBox(
      width: _BookSurface.coverRefWidth,
      height: _BookSurface.coverRefHeight,
      child: RepaintBoundary(
        child: MinimalBookCover(
          title: cover.title,
          author: cover.author,
          coverUrl: cover.coverUrl,
          mediaLabel: '',
          local: cover.isLocal,
          showMediaBadge: false,
          decodeWidth: _BookSurface.coverDecodeWidth,
          borderRadius: 8,
        ),
      ),
    );
    final shadowWidget = SizedBox(
      width: _BookSurface.shadowRefWidth + _BookSurface.shadowPad * 2,
      height: _BookSurface.shadowRefHeight + _BookSurface.shadowPad * 2,
      child: RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.all(_BookSurface.shadowPad),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(10)),
              boxShadow: [
                BoxShadow(
                  color: shadowColor.withValues(alpha: .34),
                  blurRadius: 24,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Widget surface = LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return AnimatedBuilder(
          animation: animation,
          child: cachedChild,
          builder: (context, content) {
            final settled = animation.value == 1;
            final reduced = AppMotion.reduced(context);
            final frame = _BookFrame.at(reduced ? 1 : animation.value);
            return _BookSurface(
              size: size,
              scrimColor: scrimColor,
              inkColor: theme.colorScheme.onSurface,
              paperColor: theme.colorScheme.surface,
              frame: frame,
              rawProgress: reduced ? 1 : animation.value,
              interactive: settled || reduced,
              anchor: _anchor,
              plane: _plane,
              faceSize: _faceSize,
              occlusion: _occlusion,
              coverWidget: DefaultTextStyle(
                style: theme.textTheme.bodyMedium!,
                child: _anchor == null || _art == null
                    ? fallbackCover
                    : SizedBox.fromSize(
                        size: _plane != null && _faceSize != null
                            ? _faceSize!
                            : _anchor!.size,
                        child: RepaintBoundary(child: _art!),
                      ),
              ),
              shadowWidget: shadowWidget,
              child: content!,
            );
          },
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
    required this.appearance,
    required this.coverOpacity,
  });

  /// Both scale and hinge follow a single position on the book's path.
  /// Reversing, including when a gesture is canceled, never changes geometry
  /// at the same controller value.
  factory _BookFrame.at(double t) {
    final motion = Curves.easeInOutSine.transform(t);
    final fadeIn = Curves.easeOut.transform((t / .15).clamp(0.0, 1.0));
    final fadeCover = Curves.easeIn.transform(
      ((t - .78) / .22).clamp(0.0, 1.0),
    );
    return _BookFrame(
      size: motion,
      hinge: motion,
      backdrop: .32 * 4 * motion * (1 - motion),
      appearance: fadeIn,
      coverOpacity: 1 - fadeCover,
    );
  }

  /// Interpolation from a closed, small hardback to the spread-sized page.
  final double size;

  /// 0 puts the cover on the paper; 1 turns it edge-on around its spine.
  final double hinge;
  final double backdrop;
  final double appearance;
  final double coverOpacity;
}

class _BookSurface extends StatelessWidget {
  const _BookSurface({
    required this.size,
    required this.scrimColor,
    required this.inkColor,
    required this.paperColor,
    required this.frame,
    required this.rawProgress,
    required this.interactive,
    required this.anchor,
    required this.plane,
    required this.faceSize,
    required this.occlusion,
    required this.coverWidget,
    required this.shadowWidget,
    required this.child,
  });

  static const double coverAspect = .68;
  static const double coverRefHeight = 420.0;
  static const double coverRefWidth = coverRefHeight * coverAspect;
  static const int coverDecodeWidth = 480;
  static const double shadowRefWidth = 240.0;
  static const double shadowRefHeight = 360.0;
  static const double shadowPad = 48.0;

  final Size size;
  final Color scrimColor;
  final Color inkColor;
  final Color paperColor;
  final _BookFrame frame;
  final double rawProgress;
  final bool interactive;
  final Rect? anchor;
  final ShelfCoverPlane? plane;
  final Size? faceSize;
  final Path? occlusion;
  final Widget coverWidget;
  final Widget shadowWidget;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final smallHeight = math.min(size.height * .41, size.width * .62);
    final smallWidth = smallHeight * coverAspect;
    final start =
        anchor ??
        Rect.fromCenter(
          center: size.center(Offset.zero),
          width: smallWidth,
          height: smallHeight,
        );
    final travel = plane != null
        ? PaperFlightPose.travel(rawProgress)
        : frame.size;
    final book = Rect.lerp(start, Offset.zero & size, travel)!;
    final width = book.width;
    final height = book.height;
    final aspect = plane != null && faceSize != null && faceSize!.height > 0
        ? faceSize!.width / faceSize!.height
        : start.width / start.height;
    final coverHeight = math.min(height, width / aspect);
    final coverWidth = coverHeight * aspect;
    final coverRect = plane != null && rawProgress < 0.25
        ? Rect.lerp(
            start,
            Rect.fromLTWH(
              book.left,
              book.center.dy - coverHeight / 2,
              coverWidth,
              coverHeight,
            ),
            (rawProgress / 0.25).clamp(0.0, 1.0),
          )!
        : Rect.fromLTWH(
            book.left,
            book.center.dy - coverHeight / 2,
            coverWidth,
            coverHeight,
          );
    final radius = Radius.circular(10 * (1 - travel));
    final initialScale = size.isEmpty
        ? 1.0
        : math.max(start.width / size.width, start.height / size.height);
    final pivot = initialScale >= 1
        ? Offset.zero
        : (start.center - size.center(Offset.zero)) / (1 - initialScale);
    final scale = size.width > 0 && size.height > 0
        ? math.max(width / size.width, height / size.height)
        : 1.0;
    final appearance = anchor == null
        ? frame.appearance
        : plane != null
            ? Curves.easeOut.transform(((rawProgress - 0.12) / 0.22).clamp(0.0, 1.0))
            : 1.0;
    final shadowOpacity = (frame.coverOpacity * appearance).clamp(0.0, 1.0);
    final coverOpacity = plane != null
        ? (1 - Curves.easeIn.transform(((rawProgress - 0.72) / 0.28).clamp(0.0, 1.0)))
        : shadowOpacity;
    final padX = book.width * (shadowPad / shadowRefWidth);
    final padY = book.height * (shadowPad / shadowRefHeight);
    final shadowRect = Rect.fromLTRB(
      book.left - padX,
      book.top - padY,
      book.right + padX,
      book.bottom + padY,
    );

    final hingeBody = Opacity(
      opacity: coverOpacity.clamp(0.0, 1.0),
      child: FittedBox(
        fit: BoxFit.fill,
        child: coverWidget,
      ),
    );

    final hingeAngle = plane != null
        ? -math.pi /
            2 *
            Curves.easeInOutCubic.transform(
              ((rawProgress - 0.22) / 0.66).clamp(0.0, 1.0),
            )
        : -math.pi / 2 * frame.hinge;
    final useBendMesh = plane != null;

    return AbsorbPointer(
      absorbing: !interactive,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (frame.backdrop > 0)
            ColoredBox(color: scrimColor.withValues(alpha: frame.backdrop)),
          KeyedSubtree(
            key: const ValueKey('reader-book'),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (!interactive && shadowOpacity > 0)
                  Positioned.fromRect(
                    rect: shadowRect,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: shadowOpacity,
                        child: FittedBox(fit: BoxFit.fill, child: shadowWidget),
                      ),
                    ),
                  ),
                Positioned.fill(
                  key: const ValueKey('reader-book-body-layer'),
                  child: ExcludeSemantics(
                    excluding: !interactive,
                    child: Opacity(
                      opacity: appearance,
                      child: ClipRRect(
                        clipper: interactive ? null : _BookClip(book, radius),
                        clipBehavior: interactive ? Clip.none : Clip.hardEdge,
                        child: Transform.scale(
                          key: const ValueKey('reader-book-paper'),
                          origin: pivot,
                          scale: scale,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
                if (!interactive)
                  Positioned.fill(
                    child: InkParticleVeil(
                      progress: rawProgress,
                      originRect: coverRect,
                      color: inkColor,
                      paperColor: paperColor,
                    ),
                  ),
                if (size.width > 0 &&
                    size.height > 0 &&
                    hingeAngle.abs() < math.pi / 2 &&
                    coverOpacity > 0)
                  Positioned.fromRect(
                    rect: coverRect,
                    child: ExcludeSemantics(
                      child: Transform(
                        key: const ValueKey('reader-book-hinge'),
                        alignment: Alignment.centerLeft,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, -.0007)
                          ..rotateY(hingeAngle),
                        child: useBendMesh
                            ? PaperCoverBendSurface(
                                progress: rawProgress,
                                faceSize: faceSize ?? coverRect.size,
                                beginPlane: plane!,
                                backingColor: paperColor,
                                occlusion: occlusion,
                                child: hingeBody,
                              )
                            : hingeBody,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
