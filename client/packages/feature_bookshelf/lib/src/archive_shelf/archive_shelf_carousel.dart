import 'dart:async';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'archive_cover_plane.dart';
import 'archive_scroll_simulation.dart';
import 'archive_shelf_geometry.dart';
import 'archive_spine_title.dart';

/// Generates a compact editorial archive code for a book id.
String archiveFileCode(String id) {
  var hash = 2166136261;
  for (final code in id.codeUnits) {
    hash ^= code;
    hash = (hash * 16777619) & 0xFFFFFFFF;
  }
  final num = hash % 100000;
  return 'LG-${num.toString().padLeft(5, '0')}';
}

/// 3D isometric archive bookshelf row adapted from Wenku8_Flutter.
/// Scroll offset is the single animation clock driving the extraction wave,
/// rail curve, floor shadows, and focus transitions.
class ArchiveShelfCarousel extends StatefulWidget {
  const ArchiveShelfCarousel({
    super.key,
    required this.books,
    required this.onOpenFromCover,
    required this.onOpenBookInfo,
    this.onLongPressBook,
    this.coverBadgeLabel,
    this.repeatFill = true,
    this.initialIndex = 0,
  });

  final List<Book> books;
  final void Function(Book book, ShelfCoverOrigin origin) onOpenFromCover;
  final ValueChanged<Book> onOpenBookInfo;
  final ValueChanged<Book>? onLongPressBook;
  final String Function(Book book)? coverBadgeLabel;
  final bool repeatFill;
  final int initialIndex;

  @override
  State<ArchiveShelfCarousel> createState() => _ArchiveShelfCarouselState();
}

class _ArchiveShelfCarouselState extends State<ArchiveShelfCarousel>
    with SingleTickerProviderStateMixin {
  late final ScrollController _scroll;
  late final _WavePose _pose;
  late final ValueNotifier<int> _active;
  late final AnimationController _entrance;
  final Map<String, ShelfCoverOrigin> _origins = <String, ShelfCoverOrigin>{};
  final Map<int, GlobalKey> _coverKeys = <int, GlobalKey>{};

  int? _targetIndex;
  int _command = 0;
  bool _reduced = false;
  bool _hapticGesture = false;
  int? _lastDetent;

  @override
  void initState() {
    super.initState();
    final initial = widget.books.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.books.length - 1);
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: 0,
    );
    _pose = _WavePose(
      widget.books.length,
      initial.toDouble(),
      _entrance,
      repeatFill: widget.repeatFill && widget.books.length >= 2,
    );
    _entrance.addListener(_pose.entranceTick);
    _active = ValueNotifier<int>(initial);
    _scroll = ScrollController(keepScrollOffset: false)..addListener(_scrolled);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = AppMotion.reduced(context);
    if (_reduced) {
      _entrance.value = 1;
    } else if (!_entrance.isAnimating && !_entrance.isCompleted) {
      _entrance.forward();
    }
  }

  @override
  void didUpdateWidget(covariant ArchiveShelfCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextRepeat = widget.repeatFill && widget.books.length >= 2;
    final oldIndex = oldWidget.books.isEmpty
        ? 0
        : _pose.logicalFocus.round() % oldWidget.books.length;
    final oldBookId =
        oldWidget.books.isEmpty ? null : oldWidget.books[oldIndex].id;

    final repeatChanged = _pose.repeatFill != nextRepeat;
    _pose.repeatFill = nextRepeat;
    _pose.count = widget.books.length;

    if (repeatChanged ||
        widget.books.length != oldWidget.books.length ||
        oldBookId != null) {
      final matched = oldBookId == null
          ? -1
          : widget.books.indexWhere((b) => b.id == oldBookId);
      final target = matched < 0
          ? _pose.logicalFocus
              .round()
              .clamp(0, math.max(0, widget.books.length - 1))
          : matched;
      if (repeatChanged) {
        _pose.move(target.toDouble());
        _command++;
        _targetIndex = null;
        _hapticGesture = false;
        if (_scroll.hasClients) {
          _scroll.jumpTo(_pose.logicalFocus * _pose.pitch);
        }
      } else {
        _pose.move(_pose.logicalFocus);
      }
    }
    final activeIds = widget.books.map((b) => b.id).toSet();
    _origins.removeWhere((id, origin) {
      final remove = !activeIds.contains(id) && !origin.hidden.value;
      if (remove) origin.dispose();
      return remove;
    });
    _active.value = widget.books.isEmpty
        ? 0
        : _pose.logicalFocus.round() % widget.books.length;
    if (_reduced) {
      _entrance.value = 1;
    }
  }

  void _finishEntrance() {
    if (!_entrance.isCompleted) _entrance.value = 1;
  }

  void _scrolled() {
    if (!_scroll.hasClients || widget.books.isEmpty) return;
    _pose.move(_scroll.offset / _pose.pitch);
    final lane = _pose.logicalFocus.round();
    final bookIdx = _positiveMod(lane, widget.books.length);
    if (_active.value != bookIdx) {
      _active.value = bookIdx;
    }
    if (!_hapticGesture || widget.books.length < 2) return;
    final previous = _lastDetent ?? lane;
    final focus = _pose.logicalFocus;
    final crossed = focus > previous
        ? (focus + 0.12).floor()
        : focus < previous
            ? (focus - 0.12).ceil()
            : previous;
    if (crossed == previous) return;
    _lastDetent = crossed;
    unawaited(HapticFeedback.selectionClick());
  }

  int _positiveMod(int value, int modulus) {
    if (modulus <= 0) return 0;
    final r = value % modulus;
    return r < 0 ? r + modulus : r;
  }

  void _tapSlot(int slot) {
    if (widget.books.isEmpty) return;
    final idle =
        !_scroll.hasClients || !_scroll.position.isScrollingNotifier.value;
    if ((_pose.focus - slot).abs() < 0.05 && idle) {
      _openSlot(slot);
    } else {
      unawaited(_centre(_pose.logicalLane(slot)));
    }
  }

  Future<void> _centre(int logicalLane) async {
    if (widget.books.length < 2 || !_scroll.hasClients) return;
    var targetLane = logicalLane;
    if (!_pose.repeatFill) {
      targetLane = targetLane.clamp(0, widget.books.length - 1);
    }
    final targetOffset = targetLane * _pose.pitch;
    if ((_scroll.offset - targetOffset).abs() < 0.5) return;
    _finishEntrance();
    final command = ++_command;
    _targetIndex = targetLane;
    if (!_hapticGesture) _lastDetent = _pose.logicalFocus.round();
    _hapticGesture = true;
    if (_reduced) {
      _scroll.jumpTo(targetOffset);
    } else {
      await _scroll.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 420),
        curve: const Cubic(0.2, 1.06, 0.35, 1),
      );
    }
    if (mounted && command == _command) {
      _targetIndex = null;
      _hapticGesture = false;
    }
  }

  void _step(int delta) {
    if (widget.books.length < 2) return;
    final base = _targetIndex ?? _pose.logicalFocus.round();
    unawaited(_centre(base + delta));
  }

  ShelfCoverOrigin _originForSlot(Book book, int slot) {
    final key = _coverKeys.putIfAbsent(slot, GlobalKey.new);
    return _origins.putIfAbsent(
      book.id,
      () => ShelfCoverOrigin(book.id),
    )..bindExternalKey(key);
  }

  void _openSlot(int slot) {
    if (widget.books.isEmpty) return;
    unawaited(HapticFeedback.lightImpact());
    _finishEntrance();
    _command++;
    _targetIndex = null;
    _hapticGesture = false;
    if (_scroll.hasClients) {
      final pos = _scroll.position;
      if (pos is ScrollPositionWithSingleContext) {
        pos.goIdle();
      }
    }
    final bookIndex = _pose.bookIndex(slot);
    final book = widget.books[bookIndex];
    final origin = _originForSlot(book, slot);
    widget.onOpenFromCover(book, origin);
  }

  void _openFocusedBook() {
    if (widget.books.isEmpty) return;
    _openSlot(_pose.focus.round());
  }

  @override
  void dispose() {
    for (final origin in _origins.values) {
      origin.dispose();
    }
    _origins.clear();
    _scroll.removeListener(_scrolled);
    _scroll.dispose();
    _entrance.removeListener(_pose.entranceTick);
    _entrance.dispose();
    _pose.dispose();
    _active.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.books.isEmpty) return const SizedBox.shrink();

    final tokens = context.tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gridColor = isDark
        ? Colors.white.withValues(alpha: 0.035)
        : const Color(0xFF7B7364).withValues(alpha: 0.075);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final width = maxW;
        final spine = ArchiveShelfGeometry.spineFor(width);
        final pitch = ArchiveShelfGeometry.pitchFor(width);
        final cover = ArchiveShelfGeometry.coverFor(width);
        final height = ArchiveShelfGeometry.bodyHeight(cover);
        final rowHeight = ArchiveShelfGeometry.rowHeight(cover, height);

        _pose.configure(width, pitch);

        return CustomPaint(
          painter: _PaperGridPainter(lineColor: gridColor),
          child: SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                  SizedBox(
                    height: rowHeight,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification &&
                            notification.dragDetails != null) {
                          _finishEntrance();
                          _targetIndex = null;
                          _command++;
                          _hapticGesture = true;
                          _lastDetent = _pose.logicalFocus.round();
                        } else if (notification is ScrollStartNotification &&
                            _targetIndex != null) {
                          _hapticGesture = true;
                        } else if (notification is ScrollEndNotification) {
                          _hapticGesture = false;
                        }
                        return false;
                      },
                      child: Scrollable(
                        key: const ValueKey('archive-shelf-scrollable'),
                        controller: _scroll,
                        axisDirection: AxisDirection.right,
                        physics: widget.books.length == 1
                            ? const NeverScrollableScrollPhysics()
                            : _ArchiveSnapPhysics(pose: _pose),
                        viewportBuilder: (context, offset) => _ShelfRow(
                          offset: offset,
                          pose: _pose,
                          spine: spine,
                          cover: cover,
                          height: height,
                          isDark: isDark,
                          children: <Widget>[
                            for (var i = 0; i < _pose.poolCount; i++)
                              _buildVolume(
                                context,
                                widget.books[_pose.bookIndex(i)],
                                i,
                                spine,
                                cover,
                                height,
                                isDark,
                                tokens,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: ArchiveShelfGeometry.maxViewportWidth + 40,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 6),
                        child: ValueListenableBuilder<int>(
                          valueListenable: _active,
                          builder: (context, activeIndex, _) {
                            final safeIndex = activeIndex.clamp(
                              0,
                              widget.books.length - 1,
                            );
                            final book = widget.books[safeIndex];
                            return _ArchiveShelfFooter(
                              book: book,
                              index: safeIndex,
                              total: widget.books.length,
                              repeatFill: _pose.repeatFill,
                              reduced: _reduced,
                              onOpen: _openFocusedBook,
                              onOpenInfo: () => widget.onOpenBookInfo(book),
                              onLongPress: widget.onLongPressBook == null
                                  ? null
                                  : () => widget.onLongPressBook!(book),
                              onStep: _step,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
      },
    );
  }

  Widget _buildVolume(
    BuildContext context,
    Book book,
    int slot,
    double spine,
    double cover,
    double height,
    bool isDark,
    AppTokens tokens,
  ) {
    final number = _pose.bookIndex(slot) + 1;
    final spineBg = isDark ? const Color(0xFF2B2B2E) : const Color(0xFFF2F0E9);
    final coverBg = isDark ? const Color(0xFF222225) : const Color(0xFFFEFDF8);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : const Color(0xFF9A927F).withValues(alpha: 0.24);
    final inkPrimary = isDark ? const Color(0xFFF2F2F2) : const Color(0xFF1F1D1A);
    final inkMuted = isDark ? const Color(0xFFAEACA6) : const Color(0xFF7B7569);
    final key = _coverKeys.putIfAbsent(slot, GlobalKey.new);
    final origin = _origins.putIfAbsent(book.id, () => ShelfCoverOrigin(book.id));
    final badge = widget.coverBadgeLabel?.call(book) ?? '';
    final coverArt = MinimalBookCover(
      title: book.title,
      author: book.author,
      mediaLabel: badge,
      coverUrl: book.effectiveCoverUrl,
      local: book.isLocal,
      compact: true,
      borderRadius: 0,
      showMediaBadge: false,
      decodeWidth: (cover * 2.4).ceil(),
    );

    void onTap() {
      origin.bindExternalKey(key);
      _tapSlot(slot);
    }

    return _BookVolume(
      key: ValueKey('archive-volume-$slot'),
      pose: _pose,
      slot: slot,
      spine: spine,
      cover: cover,
      height: height,
      isDark: isDark,
      label: book.title,
      direction: Directionality.of(context),
      onTap: onTap,
      onLongPress: widget.onLongPressBook == null
          ? null
          : () => widget.onLongPressBook!(book),
      children: <Widget>[
        // Spine face (left vertical slab)
        ExcludeSemantics(
          child: RepaintBoundary(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              onLongPress: widget.onLongPressBook == null
                  ? null
                  : () => widget.onLongPressBook!(book),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: spineBg,
                  border: Border.all(color: borderColor, width: 0.5),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 1.5,
                    vertical: 9,
                  ),
                  child: MediaQuery.withNoTextScaling(
                    child: Column(
                      children: <Widget>[
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            number.toString().padLeft(2, '0'),
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 8.5,
                              letterSpacing: 0.6,
                              fontWeight: FontWeight.w500,
                              color: inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(height: 9),
                        Expanded(
                          child: Center(
                            child: ArchiveSpineTitle(
                              book.title,
                              color: inkPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 5.5,
                          height: 5.5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: inkMuted, width: 0.7),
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
        // Front cover face (angled right surface)
        ExcludeSemantics(
          child: RepaintBoundary(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              onLongPress: widget.onLongPressBook == null
                  ? null
                  : () => widget.onLongPressBook!(book),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: coverBg,
                  border: Border.all(color: borderColor, width: 0.55),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 8, 9, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      MediaQuery.withNoTextScaling(
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                'NO.${number.toString().padLeft(3, '0')}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 8.5,
                                  letterSpacing: 0.85,
                                  fontWeight: FontWeight.w500,
                                  color: inkMuted,
                                ),
                              ),
                            ),
                            if (book.isLocal)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3.5,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.inkPrimary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                                child: Text(
                                  '本地',
                                  style: TextStyle(
                                    fontSize: 7.5,
                                    fontWeight: FontWeight.w600,
                                    color: inkMuted,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: ValueListenableBuilder<bool>(
                          valueListenable: origin.hidden,
                          child: coverArt,
                          builder: (_, hidden, child) => Opacity(
                            key: key,
                            opacity:
                                hidden && (_pose.focus - slot).abs() < 0.5
                                    ? 0
                                    : 1,
                            child: child,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      MediaQuery.withNoTextScaling(
                        child: Text(
                          archiveFileCode(book.id),
                          textAlign: TextAlign.left,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 8,
                            letterSpacing: 0.9,
                            color: inkMuted.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ArchiveShelfFooter extends StatelessWidget {
  const _ArchiveShelfFooter({
    required this.book,
    required this.index,
    required this.total,
    required this.repeatFill,
    required this.reduced,
    required this.onOpen,
    required this.onOpenInfo,
    required this.onStep,
    this.onLongPress,
  });

  final Book book;
  final int index;
  final int total;
  final bool repeatFill;
  final bool reduced;
  final VoidCallback onOpen;
  final VoidCallback onOpenInfo;
  final VoidCallback? onLongPress;
  final ValueChanged<int> onStep;

  String get _subtitle {
    final author = book.author.trim().isEmpty ? '未知作者' : book.author.trim();
    if (book.totalChapters > 0) {
      final current = (book.currentChapterIndex + 1).clamp(1, book.totalChapters);
      final pct = ((current / book.totalChapters) * 100).round();
      return '$author · $current/${book.totalChapters} 章 ($pct%)';
    }
    return book.isLocal ? '$author · 本地书籍' : '$author · 在线书籍';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final inkPrimary = tokens.inkPrimary;
    final inkMuted = tokens.inkMuted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedSwitcher(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: animation.drive(
                Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero),
              ),
              child: child,
            ),
          ),
          child: InkWell(
            key: ValueKey('archive-footer-${book.id}'),
            borderRadius: BorderRadius.circular(10),
            onTap: onOpen,
            onLongPress: onLongPress,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: inkPrimary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: '书籍详情',
                    child: InkResponse(
                      radius: 18,
                      onTap: onOpenInfo,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 19,
                          color: inkMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.north_east_rounded,
                    size: 21,
                    color: inkPrimary,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (total > 1)
          Row(
            children: <Widget>[
              const Spacer(),
              IconButton(
                tooltip: '上一本',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                color: inkPrimary,
                onPressed: repeatFill || index > 0 ? () => onStep(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '${(index + 1).toString().padLeft(2, '0')} / ${total.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w500,
                    color: inkMuted,
                  ),
                ),
              ),
              IconButton(
                tooltip: '下一本',
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                color: inkPrimary,
                onPressed:
                    repeatFill || index < total - 1 ? () => onStep(1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
      ],
    );
  }
}

class _PaperGridPainter extends CustomPainter {
  const _PaperGridPainter({required this.lineColor});
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.7;
    const step = 44.0;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_PaperGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor;
}

class _ArchiveSnapPhysics extends ScrollPhysics {
  const _ArchiveSnapPhysics({
    required this.pose,
    super.parent = const ClampingScrollPhysics(),
  });

  final _WavePose pose;

  @override
  _ArchiveSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _ArchiveSnapPhysics(pose: pose, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!oldPosition.hasViewportDimension ||
        oldPosition.viewportDimension <= 0) {
      return newPosition.pixels.clamp(
        newPosition.minScrollExtent,
        newPosition.maxScrollExtent,
      );
    }
    final oldPitch =
        ArchiveShelfGeometry.pitchFor(oldPosition.viewportDimension);
    final newPitch =
        ArchiveShelfGeometry.pitchFor(newPosition.viewportDimension);
    final focus = newPosition.pixels / oldPitch;
    if (!isScrolling &&
        oldPosition.viewportDimension != newPosition.viewportDimension) {
      pose.holdLayoutFocus = true;
    }
    return (focus * newPitch).clamp(
      newPosition.minScrollExtent,
      newPosition.maxScrollExtent,
    );
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (pose.holdLayoutFocus && velocity == 0) {
      pose.holdLayoutFocus = false;
      return null;
    }
    pose.holdLayoutFocus = false;
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final pitch = ArchiveShelfGeometry.pitchFor(position.viewportDimension);
    final simulation = ArchiveScrollSimulation(
      position: position.pixels,
      velocity: velocity,
      pitch: pitch,
      minimumVelocity: minFlingVelocity,
      tolerance: toleranceFor(position),
    );
    if ((simulation.target - position.pixels).abs() < 0.01 && velocity == 0) {
      return null;
    }
    return simulation;
  }
}

class _WavePose extends ChangeNotifier {
  _WavePose(
    this._count,
    this.logicalFocus,
    this.entrance, {
    required bool repeatFill,
  }) : _repeatFill = repeatFill;

  final Animation<double> entrance;
  int _count;
  bool _repeatFill;
  int revision = 0;
  double logicalFocus;
  double viewport = 360;
  double pitch = ArchiveShelfGeometry.pitchFor(360);
  bool _configured = false;
  bool _needsInitialOffset = true;
  int edgeSlots = 15;
  bool holdLayoutFocus = false;

  bool consumeInitialOffset() {
    if (!_needsInitialOffset) return false;
    _needsInitialOffset = false;
    return logicalFocus != 0;
  }

  int get count => _count;
  set count(int value) {
    if (_count == value) return;
    _count = value;
    revision++;
  }

  bool get repeatFill => _repeatFill;
  set repeatFill(bool value) {
    if (_repeatFill == value) return;
    _repeatFill = value;
    revision++;
  }

  void entranceTick() {
    revision++;
    notifyListeners();
  }

  double get focus {
    if (count < 2) return 0;
    if (!repeatFill) return logicalFocus;
    final mod = logicalFocus % count;
    return edgeSlots + (mod < 0 ? mod + count : mod);
  }

  int get poolCount => count < 2 || !repeatFill ? count : count + edgeSlots * 2;

  int bookIndex(int slot) {
    if (count < 2) return 0;
    if (!repeatFill) return slot.clamp(0, count - 1);
    final mod = (slot - edgeSlots) % count;
    return mod < 0 ? mod + count : mod;
  }

  int logicalLane(int slot) {
    if (count < 2) return 0;
    if (!repeatFill) return slot.clamp(0, count - 1);
    return (logicalFocus / count).floor() * count + slot - edgeSlots;
  }

  void configure(double width, double nextPitch) {
    if (_configured && viewport == width && pitch == nextPitch) return;
    _configured = true;
    viewport = width;
    pitch = nextPitch;
    final cover = ArchiveShelfGeometry.coverFor(width);
    final spine = ArchiveShelfGeometry.spineFor(width);
    edgeSlots = ((width / 2 +
                    ArchiveShelfGeometry.footprint(spine, cover) +
                    ArchiveShelfGeometry.pullDistance(cover) *
                        ArchiveShelfGeometry.depthX) /
                pitch)
            .ceil() +
        2;
    revision++;
  }

  void move(double next, {bool notify = true}) {
    var value = next;
    if (count < 2) value = 0;
    if (!repeatFill && count > 1) value = value.clamp(0, count - 1).toDouble();
    if ((logicalFocus - value).abs() < 0.000001) return;
    logicalFocus = value;
    revision++;
    if (notify) notifyListeners();
  }

  double railY(int slot) => ArchiveShelfGeometry.railY(slot - focus);

  double entranceOffset(int slot) {
    final t = entrance.value;
    if (t >= 1) return 0;
    final distance = (slot - focus).abs().clamp(0.0, 8.0);
    final start = (distance / 14).clamp(0.0, 0.52);
    final local = Interval(start, start + 0.48, curve: Curves.easeOutCubic)
        .transform(t.clamp(0.0, 1.0));
    return (1 - local) * (24 + distance * 4);
  }

  double weight(int slot) {
    final distance = (slot - focus).abs();
    if (distance >= ArchiveShelfGeometry.waveRadius) return 0;
    final value = math.cos(
      distance / ArchiveShelfGeometry.waveRadius * math.pi / 2,
    );
    return value * value;
  }
}

class _ShelfRow extends MultiChildRenderObjectWidget {
  const _ShelfRow({
    required this.offset,
    required this.pose,
    required this.spine,
    required this.cover,
    required this.height,
    required this.isDark,
    required super.children,
  });

  final ViewportOffset offset;
  final _WavePose pose;
  final double spine;
  final double cover;
  final double height;
  final bool isDark;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      ArchiveShelfSceneRender._(offset, pose, spine, cover, height, isDark);

  @override
  void updateRenderObject(
    BuildContext context,
    ArchiveShelfSceneRender renderObject,
  ) =>
      renderObject._update(offset, pose, spine, cover, height, isDark);
}

class _ShelfParentData extends ContainerBoxParentData<RenderBox> {}

/// Renders volumes in strict left-to-right order so parallel isometric solids
/// never clip or Z-pop during scrolling. Also implements
/// [ShelfCoverOcclusionSource] for accurate cover flight masking.
class ArchiveShelfSceneRender extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ShelfParentData>
    implements ShelfCoverOcclusionSource {
  ArchiveShelfSceneRender._(
    this._scrollOffset,
    this._pose,
    this._spine,
    this._cover,
    this._height,
    this._isDark,
  );

  ViewportOffset _scrollOffset;
  _WavePose _pose;
  double _spine;
  double _cover;
  double _height;
  bool _isDark;

  final List<RenderBox> _boxes = <RenderBox>[];
  final List<double> _x = <double>[];
  final LayerHandle<ClipRectLayer> _clipLayer = LayerHandle<ClipRectLayer>();

  Path? _floorPath;
  Paint? _floorPaint;
  int _visibleRevision = -1;
  List<int> _visibleSlots = const <int>[];

  Rect get _viewport => Offset.zero & size;

  Offset _offset(int i) =>
      Offset(_x[i] - _pose.focus * _pose.pitch, _pose.railY(i));

  List<int> get _visible {
    if (_visibleRevision == _pose.revision) return _visibleSlots;
    _visibleRevision = _pose.revision;
    return _visibleSlots = <int>[
      for (var i = 0; i < _boxes.length; i++)
        if (_viewport.overlaps(_boxes[i].paintBounds.shift(_offset(i)))) i,
    ];
  }

  @override
  Path? coverOcclusion(RenderBox face) {
    RenderObject? volume = face;
    while (volume != null && volume.parent != this) {
      volume = volume.parent;
    }
    if (volume is! RenderBox) return null;
    final slot = _boxes.indexOf(volume);
    if (slot < 0) return null;
    final faceBounds = MatrixUtils.transformRect(
      face.getTransformTo(null),
      Offset.zero & face.size,
    );
    var mask = Path();
    var occluded = false;
    for (final i in _visible.where((index) => index > slot)) {
      final box = _boxes[i] as ArchiveBoxDepthRender;
      final path = box._solidPath.transform(box.getTransformTo(null).storage);
      if (!path.getBounds().overlaps(faceBounds)) continue;
      mask = Path.combine(PathOperation.union, mask, path);
      occluded = true;
    }
    return occluded ? mask : null;
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ShelfParentData) {
      child.parentData = _ShelfParentData();
    }
  }

  void _update(
    ViewportOffset offset,
    _WavePose pose,
    double spine,
    double cover,
    double height,
    bool isDark,
  ) {
    final geometryChanged = _scrollOffset != offset ||
        _pose != pose ||
        _spine != spine ||
        _cover != cover ||
        _height != height;
    final inkChanged = _isDark != isDark;
    final surfaceChanged = _spine != spine || _cover != cover || inkChanged;
    _scrollOffset = offset;
    if (_pose != pose) {
      if (attached) _pose.removeListener(_changed);
      _pose = pose;
      if (attached) _pose.addListener(_changed);
    }
    _spine = spine;
    _cover = cover;
    _height = height;
    _isDark = isDark;
    if (surfaceChanged) {
      _floorPath = null;
      _floorPaint = null;
    }
    if (geometryChanged) {
      _visibleRevision = -1;
      markNeedsLayout();
    } else if (inkChanged) {
      markNeedsPaint();
    }
  }

  void _changed() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pose.addListener(_changed);
  }

  @override
  void detach() {
    _pose.removeListener(_changed);
    super.detach();
  }

  @override
  void performLayout() {
    _visibleRevision = -1;
    size = constraints.biggest;
    _scrollOffset.applyViewportDimension(size.width);
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_scrollOffset.applyContentDimensions(
        _pose.count < 2 || !_pose.repeatFill ? 0 : double.negativeInfinity,
        _pose.count < 2
            ? 0
            : _pose.repeatFill
                ? double.infinity
                : (_pose.count - 1) * _pose.pitch,
      )) {
        break;
      }
    }
    if (_pose.consumeInitialOffset()) {
      final target = _pose.logicalFocus * _pose.pitch;
      if ((_scrollOffset.pixels - target).abs() > 0.001) {
        _scrollOffset.correctBy(target - _scrollOffset.pixels);
      }
    } else {
      _pose.move(_scrollOffset.pixels / _pose.pitch, notify: false);
    }
    _boxes.clear();
    _x.clear();
    final start = _pose.viewport / 2 -
        ArchiveShelfGeometry.footprint(_spine, _cover) / 2 +
        ArchiveShelfGeometry.pullDistance(_cover) *
            ArchiveShelfGeometry.depthX;
    var child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints.tight(Size(_spine + _cover, size.height)));
      _x.add(start + _boxes.length * _pose.pitch);
      _boxes.add(child);
      child = childAfter(child);
    }
  }

  void _paintFloors(Canvas canvas, Offset offset, List<int> visible) {
    if (_floorPath == null) {
      final depth = Offset(
        _cover * ArchiveShelfGeometry.depthX,
        _cover * ArchiveShelfGeometry.depthY,
      );
      const tail = Offset(-10, 10);
      final front = Offset(_spine, 1.4);
      _floorPath = Path()
        ..addPolygon(<Offset>[
          Offset.zero,
          front,
          front + depth,
          depth,
          depth + tail,
          tail,
        ], true);
      final ink = _isDark ? const Color(0xFFFEFDF8) : const Color(0xFF8A806B);
      _floorPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[
            ink.withValues(alpha: _isDark ? 0.08 : 0.11),
            ink.withValues(alpha: 0),
          ],
        ).createShader(_floorPath!.getBounds());
    }
    for (final i in visible) {
      final origin = offset +
          _offset(i) +
          Offset(0, ArchiveShelfGeometry.baseY(_cover, _height) + _height);
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.drawPath(_floorPath!, _floorPaint!);
      canvas.restore();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final visible = _visible;
    _clipLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      _viewport,
      (context, offset) {
        _paintFloors(context.canvas, offset, visible);
        for (final i in visible) {
          context.paintChild(_boxes[i], offset + _offset(i));
        }
      },
      oldLayer: _clipLayer.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final i in _visible.reversed) {
      if (result.addWithPaintOffset(
        offset: _offset(i),
        position: position,
        hitTest: (result, position) =>
            _boxes[i].hitTest(result, position: position),
      )) {
        return true;
      }
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final index = _boxes.indexOf(child);
    if (index < 0) return;
    final offset = _offset(index);
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }

  @override
  Rect describeApproximatePaintClip(RenderObject child) => _viewport;

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }
}

class _BookVolume extends MultiChildRenderObjectWidget {
  const _BookVolume({
    super.key,
    required this.pose,
    required this.slot,
    required this.spine,
    required this.cover,
    required this.height,
    required this.isDark,
    required this.label,
    required this.direction,
    required this.onTap,
    this.onLongPress,
    required super.children,
  });

  final _WavePose pose;
  final int slot;
  final double spine;
  final double cover;
  final double height;
  final bool isDark;
  final String label;
  final TextDirection direction;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      ArchiveBoxDepthRender._(
        pose,
        slot,
        spine,
        cover,
        height,
        isDark,
        label,
        direction,
        onTap,
        onLongPress,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    ArchiveBoxDepthRender renderObject,
  ) =>
      renderObject._update(
        pose,
        slot,
        spine,
        cover,
        height,
        isDark,
        label,
        direction,
        onTap,
        onLongPress,
      );
}

class _ArchiveCapHitEntry extends BoxHitTestEntry {
  _ArchiveCapHitEntry(super.target, super.localPosition);
}

/// Top cap, left spine, and angled cover share the exact same projected vertices.
class ArchiveBoxDepthRender extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ShelfParentData> {
  ArchiveBoxDepthRender._(
    this._pose,
    this._slot,
    this._spine,
    this._cover,
    this._height,
    this._isDark,
    this._label,
    this._direction,
    this._onTap,
    this._onLongPress,
  ) {
    _capTap = TapGestureRecognizer(debugOwner: this)
      ..onTap = () => _onTap();
  }

  _WavePose _pose;
  int _slot;
  double _spine;
  double _cover;
  double _height;
  bool _isDark;
  String _label;
  TextDirection _direction;
  VoidCallback _onTap;
  VoidCallback? _onLongPress;
  late final TapGestureRecognizer _capTap;

  final LayerHandle<TransformLayer> _spineLayer = LayerHandle<TransformLayer>();
  final LayerHandle<TransformLayer> _coverLayer = LayerHandle<TransformLayer>();

  Path? _capPath;
  Paint? _capFill;
  Paint? _capStroke;

  int _geometryRevision = -1;
  Offset _resolvedOrigin = Offset.zero;
  Matrix4? _resolvedSpine;
  Matrix4? _resolvedCover;
  Path? _resolvedTop;

  double get _openWeight => _pose.weight(_slot);
  bool get _selected => _pose.focus.round() == _slot;

  Offset get _origin {
    if (_geometryRevision != _pose.revision) {
      _geometryRevision = _pose.revision;
      _resolvedSpine = null;
      _resolvedCover = null;
      _resolvedTop = null;
      _resolvedOrigin =
          ArchiveShelfGeometry.origin(_cover, _height, _openWeight) +
              Offset(0, _pose.entranceOffset(_slot));
    }
    return _resolvedOrigin;
  }

  Matrix4 get _spineTransform {
    final origin = _origin;
    return _resolvedSpine ??= Matrix4.identity()
      ..setEntry(0, 2, ArchiveShelfGeometry.depthX)
      ..setEntry(1, 2, ArchiveShelfGeometry.depthY)
      ..setEntry(1, 0, ArchiveShelfGeometry.spineTilt)
      ..setEntry(0, 3, origin.dx)
      ..setEntry(1, 3, origin.dy);
  }

  Matrix4 get _coverTransform {
    final origin = _origin;
    return _resolvedCover ??= Matrix4.identity()
      ..setEntry(0, 0, ArchiveShelfGeometry.depthX)
      ..setEntry(1, 0, ArchiveShelfGeometry.depthY)
      ..setEntry(0, 3, origin.dx + _spine)
      ..setEntry(1, 3, origin.dy + _spine * ArchiveShelfGeometry.spineTilt);
  }

  Path get _topPath {
    final origin = _origin;
    final front = Offset(_spine, _spine * ArchiveShelfGeometry.spineTilt);
    final depth = Offset(
      _cover * ArchiveShelfGeometry.depthX,
      _cover * ArchiveShelfGeometry.depthY,
    );
    return _resolvedTop ??= Path()
      ..addPolygon(<Offset>[
        origin,
        origin + front,
        origin + front + depth,
        origin + depth,
      ], true);
  }

  Path get _solidPath {
    List<Offset> face(Matrix4 matrix, double width) => <Offset>[
          for (final point in <Offset>[
            Offset.zero,
            Offset(width, 0),
            Offset(width, _height),
            Offset(0, _height),
          ])
            MatrixUtils.transformPoint(matrix, point),
        ];
    return Path()
      ..addPath(_topPath, Offset.zero)
      ..addPolygon(face(_spineTransform, _spine), true)
      ..addPolygon(face(_coverTransform, _cover), true);
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ShelfParentData) {
      child.parentData = _ShelfParentData();
    }
  }

  void _update(
    _WavePose pose,
    int slot,
    double spine,
    double cover,
    double height,
    bool isDark,
    String label,
    TextDirection direction,
    VoidCallback onTap,
    VoidCallback? onLongPress,
  ) {
    _geometryRevision = -1;
    if (_spine != spine || _cover != cover || _isDark != isDark) {
      _capPath = null;
      _capFill = null;
      _capStroke = null;
    }
    if (_pose != pose) {
      if (attached) _pose.removeListener(_changed);
      _pose = pose;
      if (attached) _pose.addListener(_changed);
    }
    if (_spine != spine || _cover != cover || _height != height) {
      _spine = spine;
      _cover = cover;
      _height = height;
      markNeedsLayout();
    }
    _slot = slot;
    _isDark = isDark;
    _label = label;
    _direction = direction;
    _onTap = onTap;
    _onLongPress = onLongPress;
    _changed();
  }

  void _changed() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pose.addListener(_changed);
  }

  @override
  void detach() {
    _pose.removeListener(_changed);
    _spineLayer.layer = null;
    _coverLayer.layer = null;
    super.detach();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    firstChild!.layout(BoxConstraints.tight(Size(_spine, _height)));
    lastChild!.layout(BoxConstraints.tight(Size(_cover, _height)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _coverLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      _coverTransform,
      (context, offset) => context.paintChild(lastChild!, offset),
      oldLayer: _coverLayer.layer,
    );

    if (_capPath == null) {
      final front = Offset(_spine, _spine * ArchiveShelfGeometry.spineTilt);
      final depth = Offset(
        _cover * ArchiveShelfGeometry.depthX,
        _cover * ArchiveShelfGeometry.depthY,
      );
      _capPath = Path()
        ..addPolygon(<Offset>[Offset.zero, front, front + depth, depth], true);
      _capFill = Paint()
        ..shader = LinearGradient(
          colors: _isDark
              ? const <Color>[Color(0xFF3A3A3D), Color(0xFF2B2B2E)]
              : const <Color>[Color(0xFFE3DFD3), Color(0xFFFEFDF8)],
        ).createShader(_capPath!.getBounds());
      _capStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.45
        ..color = (_isDark ? const Color(0xFFF6F6F6) : const Color(0xFF9A927F))
            .withValues(alpha: 0.25);
    }

    final canvas = context.canvas;
    final origin = offset + _origin;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.drawPath(_capPath!, _capFill!);
    canvas.drawPath(_capPath!, _capStroke!);
    canvas.restore();

    _spineLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      _spineTransform,
      (context, offset) => context.paintChild(firstChild!, offset),
      oldLayer: _spineLayer.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _spineTransform,
        position: position,
        hitTest: (result, position) =>
            firstChild!.hitTest(result, position: position),
      ) ||
      result.addWithPaintTransform(
        transform: _coverTransform,
        position: position,
        hitTest: (result, position) =>
            lastChild!.hitTest(result, position: position),
      );

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!paintBounds.contains(position)) return false;
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    if (_topPath.contains(position)) {
      result.add(_ArchiveCapHitEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  void handleEvent(PointerEvent event, covariant BoxHitTestEntry entry) {
    if (entry is _ArchiveCapHitEntry && event is PointerDownEvent) {
      _capTap.addPointer(event);
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(child == firstChild ? _spineTransform : _coverTransform);

  @override
  Rect get paintBounds => semanticBounds.inflate(0.6);

  @override
  Rect get semanticBounds {
    final origin = _origin;
    return Rect.fromLTRB(
      origin.dx,
      origin.dy + _cover * ArchiveShelfGeometry.depthY,
      origin.dx + ArchiveShelfGeometry.footprint(_spine, _cover),
      origin.dy + _height + _spine * ArchiveShelfGeometry.spineTilt,
    );
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
    config.isButton = true;
    config.isSelected = _selected;
    config.label = _label;
    config.textDirection = _direction;
    config.onTap = _onTap;
    if (_onLongPress != null) {
      config.onLongPress = _onLongPress;
    }
    config.hint = _selected ? '当前选中书籍，点按打开' : '点按滚动到中心';
  }

  @override
  void dispose() {
    _capTap.dispose();
    _spineLayer.layer = null;
    _coverLayer.layer = null;
    super.dispose();
  }
}
