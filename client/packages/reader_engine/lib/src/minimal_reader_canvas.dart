import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/src/layout_contract.dart';
import 'package:reader_engine/src/page_curl_painter.dart';
import 'package:reader_engine/src/text_paginator.dart';

// Flutter can report an accepted drag's PointerCancelEvent as onEnd.
class _CancelablePageDrag extends HorizontalDragGestureRecognizer {
  VoidCallback? onPointerCanceled;

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) onPointerCanceled?.call();
    super.handleEvent(event);
  }
}

class _CancelableBookmarkDrag extends VerticalDragGestureRecognizer {
  VoidCallback? onPointerCanceled;
  bool Function(Offset)? canStartAt;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      (canStartAt?.call(event.position) ?? true) && super.isPointerAllowed(event);

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) onPointerCanceled?.call();
    super.handleEvent(event);
  }
}

class _SweepPageClipper extends CustomClipper<Rect> {
  const _SweepPageClipper(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width, size.height * progress.clamp(0.0, 1.0));

  @override
  bool shouldReclip(_SweepPageClipper oldClipper) =>
      oldClipper.progress != progress;
}

class ReaderSelectionInfo {
  const ReaderSelectionInfo({
    required this.startOffset,
    required this.endOffset,
    required this.selectedText,
    required this.selectionRect,
    this.isDragging = false,
  });

  final int startOffset;
  final int endOffset;
  final String selectedText;
  final Rect selectionRect;
  final bool isDragging;
}

class _CanvasPageSnapshot {
  const _CanvasPageSnapshot({
    required this.chapterIndex,
    required this.pageIndex,
    required this.leftPage,
    required this.rightPage,
    required this.twoColumns,
    required this.chapterTitle,
    required this.totalPages,
    required this.progressLabel,
    required this.isBookmarked,
  });

  final int chapterIndex;
  final int pageIndex;
  final TextPageData leftPage;
  final TextPageData? rightPage;
  final bool twoColumns;
  final String chapterTitle;
  final int totalPages;
  final String progressLabel;
  final bool isBookmarked;

  String get uniqueKey => 'reader-page-$chapterIndex:$pageIndex';
}

class _ResolvedHighlightSpan {
  const _ResolvedHighlightSpan({
    required this.highlight,
    required this.start,
    required this.end,
  });

  final ReadingHighlight highlight;
  final int start;
  final int end;
}

class _RenderedParagraphEntry {
  const _RenderedParagraphEntry({
    required this.paragraph,
    required this.key,
  });

  final TextPageParagraph paragraph;
  final GlobalKey key;
}

class _LruCache<K, V> {
  _LruCache(this.maxEntries);

  final int maxEntries;
  final LinkedHashMap<K, V> _entries = LinkedHashMap<K, V>();

  bool containsKey(K key) => _entries.containsKey(key);

  V? get(K key) {
    if (!_entries.containsKey(key)) {
      return null;
    }
    final value = _entries.remove(key) as V;
    _entries[key] = value;
    return value;
  }

  void put(K key, V value) {
    _entries.remove(key);
    _entries[key] = value;
    while (_entries.length > maxEntries) {
      _entries.remove(_entries.keys.first);
    }
  }

  void clear() => _entries.clear();
}

class _ActiveTextSelection {
  const _ActiveTextSelection({
    required this.startOffset,
    required this.endOffset,
  });

  final int startOffset;
  final int endOffset;
}

class MinimalReaderCanvas extends StatefulWidget {
  const MinimalReaderCanvas({
    super.key,
    required this.pages,
    required this.currentPageIndex,
    required this.chapterTitle,
    required this.scrollParagraphs,
    required this.settings,
    required this.bookTitle,
    this.chapterIndex = 0,
    this.turnDirection = 1,
    this.pageRevision = 0,
    this.isLoadingChapter = false,
    this.isLocked = false,
    this.progressLabel = '0.0%',
    this.isBookmarked = false,
    this.totalChapters = 1,
    this.onSwipeDownBookmark,
    this.autoTurnSweepProgress,
    this.autoTurnSweepCommitRevision,
    this.hasPreviousPage = false,
    this.hasNextPage = false,
    this.previewPreviousChapterTitle,
    this.previewNextChapterTitle,
    this.highlights = const <ReadingHighlight>[],
    this.normalizedChapterBody = '',
    this.flashingHighlightId,
    this.clearSelectionNonce = 0,
    this.onSelectionChanged,
    this.onTapHighlight,
    this.onTapParagraphComment,
    this.onTapCenter,
    this.onTapPrevious,
    this.onTapNext,
    this.onPreviousChapter,
    this.onNextChapter,
    this.initialScrollOffset = 0.0,
    this.onScrollOffsetChanged,
  });

  final List<TextPageData> pages;
  final int currentPageIndex;
  final String chapterTitle;
  final List<TextPageParagraph> scrollParagraphs;
  final ReaderSettings settings;
  final String bookTitle;
  final int chapterIndex;
  final int turnDirection;
  final int pageRevision;
  final bool isLoadingChapter;
  final bool isLocked;
  final String progressLabel;
  final bool isBookmarked;
  final int totalChapters;
  final VoidCallback? onSwipeDownBookmark;
  final ValueListenable<double>? autoTurnSweepProgress;
  final int? autoTurnSweepCommitRevision;
  final bool hasPreviousPage;
  final bool hasNextPage;
  final String? previewPreviousChapterTitle;
  final String? previewNextChapterTitle;
  final List<ReadingHighlight> highlights;
  final String normalizedChapterBody;
  final String? flashingHighlightId;
  final int clearSelectionNonce;
  final ValueChanged<ReaderSelectionInfo?>? onSelectionChanged;
  final void Function(ReadingHighlight highlight, Rect anchorRect)?
      onTapHighlight;
  final void Function(String paragraphText, ParagraphCommentMarker marker)?
      onTapParagraphComment;
  final VoidCallback? onTapCenter;
  final VoidCallback? onTapPrevious;
  final VoidCallback? onTapNext;
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;
  final double initialScrollOffset;
  final ValueChanged<double>? onScrollOffsetChanged;

  @override
  State<MinimalReaderCanvas> createState() => MinimalReaderCanvasState();
}

class MinimalReaderCanvasState extends State<MinimalReaderCanvas>
    with TickerProviderStateMixin {
  final GlobalKey _canvasStackKey = GlobalKey();
  final GlobalKey _scrollViewportKey = GlobalKey();

  /// Resolve only when reading starts, not on every scroll notification.
  int? firstVisibleBodyOffset() {
    if (widget.settings.pageTurnMode != PageTurnMode.scroll) {
      for (final page in widget.pages.skip(widget.currentPageIndex)) {
        if (page.firstBodyOffset >= 0) return page.firstBodyOffset;
      }
      return null;
    }
    final viewport = _scrollViewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return null;
    final top = viewport.localToGlobal(Offset.zero).dy;
    final bottom = top + viewport.size.height;
    int? first;
    for (final entry in _activeParagraphs.values) {
      final box = _findRenderParagraph(entry.key);
      if (box == null || !box.attached || !box.hasSize) continue;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y >= bottom || y + box.size.height <= top) continue;
      final offset =
          entry.paragraph.startOffset +
          box.getPositionForOffset(Offset(0, math.max(0.0, top - y))).offset;
      if (first == null || offset < first) first = offset;
    }
    return first;
  }

  final GlobalKey _paginatedAreaKey = GlobalKey();
  final Map<int, _RenderedParagraphEntry> _activeParagraphs =
      <int, _RenderedParagraphEntry>{};
  final Map<String, GlobalKey> _paragraphKeyPool = <String, GlobalKey>{};

  late final AnimationController _turnController;
  late final AnimationController _dragController;
  late final AnimationController _flashController;
  late final ScrollController _scrollController;

  // Bounded instance-level LRU caches so page turns/drags avoid repeating
  // base64 decoding, SVG text extraction, and synchronous disk existence checks.
  static const int _maxCachedDataImageBytes = 12 * 1024 * 1024;
  final _LruCache<String, Uint8List?> _decodedDataImageCache =
      _LruCache<String, Uint8List?>(16);
  final _LruCache<String, String?> _svgTextCache =
      _LruCache<String, String?>(32);
  final _LruCache<String, bool> _fileExistsCache =
      _LruCache<String, bool>(128);

  // Memoized highlight resolution cache.
  int? _cachedHighlightsChapterIndex;
  String? _cachedHighlightsBody;
  List<ReadingHighlight>? _cachedHighlightsSource;
  List<_ResolvedHighlightSpan> _cachedResolvedHighlights =
      const <_ResolvedHighlightSpan>[];

  _CanvasPageSnapshot? _outgoingSnapshot;
  int _activeTurnDirection = 1;
  bool _suppressNextDidUpdateTransition = false;
  bool _waitingCrossChapterPlaceholder = false;

  // Interactive drag state
  bool _isDraggingTurn = false;
  int _dragDirection = 0; // +1 next, -1 prev
  double _dragDeltaX = 0.0;
  double _dragProgress = 0.0;
  double _edgeOffset = 0;
  double _touchYRatio = 0.72;
  Offset? _pageDragOrigin;
  SimulationCurlCorner? _dragCorner;
  bool _dragSettling = false;

  // Selection state
  _ActiveTextSelection? _activeSelection;
  bool _isDraggingHandle = false;
  bool _scrollSelectionSyncScheduled = false;
  Rect? _startHandleRect;
  Rect? _endHandleRect;
  int? _selectionAnchorOffset;

  double _viewportWidth = 400.0;
  double _contentWidth = 400.0;

  @override
  void initState() {
    super.initState();
    _turnController = AnimationController(vsync: this)
      ..addListener(() {
        if (mounted) {
          setState(() {});
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          if (mounted) {
            setState(() {
              _outgoingSnapshot = null;
            });
          }
        }
      });

    _dragController = AnimationController(vsync: this)
      ..addListener(() {
        if (mounted && _dragSettling) {
          setState(() {
            _dragProgress = _dragController.value;
          });
        }
      });

    _flashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..addListener(() {
        if (mounted) {
          setState(() {});
        }
      });

    _scrollController = ScrollController(
      initialScrollOffset: widget.initialScrollOffset,
    );

    if (widget.flashingHighlightId != null) {
      unawaited(_triggerFlash());
    }
  }

  Future<void> _triggerFlash() async {
    try {
      await _flashController.forward(from: 0.0);
    } catch (_) {
      // Ignore if disposed during animation.
    }
  }

  @override
  void dispose() {
    _turnController.dispose();
    _dragController.dispose();
    _flashController.dispose();
    _scrollController.dispose();
    _decodedDataImageCache.clear();
    _svgTextCache.clear();
    _fileExistsCache.clear();
    super.dispose();
  }

  List<TextPageData> _safePages(
    List<TextPageData> raw,
    String title,
    int chapterIndex,
  ) {
    if (raw.isNotEmpty) {
      return raw;
    }
    return <TextPageData>[
      TextPageData(
        pageIndex: 0,
        totalPages: 1,
        chapterTitle: title,
        chapterIndex: chapterIndex,
        paragraphs: const <TextPageParagraph>[
          TextPageParagraph(text: '正在加载章节内容...'),
        ],
      ),
    ];
  }

  _CanvasPageSnapshot _buildSnapshot({
    required List<TextPageData> pages,
    required int pageIndex,
    required String chapterTitle,
    required int chapterIndex,
    required double viewportWidth,
    required ReaderSettings settings,
    required String progressLabel,
    required bool isBookmarked,
  }) {
    final safe = _safePages(pages, chapterTitle, chapterIndex);
    final clamped = pageIndex.clamp(0, safe.length - 1);
    final isScrollMode = settings.pageTurnMode == PageTurnMode.scroll;
    final twoCol =
        !isScrollMode && TextPaginator.isTwoColumnLayout(viewportWidth, settings);
    final second = (twoCol && clamped + 1 < safe.length) ? safe[clamped + 1] : null;
    return _CanvasPageSnapshot(
      chapterIndex: chapterIndex,
      pageIndex: clamped,
      leftPage: safe[clamped],
      rightPage: second,
      twoColumns: twoCol,
      chapterTitle: chapterTitle,
      totalPages: safe.length,
      progressLabel: progressLabel,
      isBookmarked: isBookmarked,
    );
  }

  @override
  void didUpdateWidget(covariant MinimalReaderCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);

    final nonceChanged =
        widget.clearSelectionNonce != oldWidget.clearSelectionNonce;
    final mustClearSelection = nonceChanged ||
        widget.chapterIndex != oldWidget.chapterIndex ||
        (widget.isLocked && !oldWidget.isLocked) ||
        widget.currentPageIndex != oldWidget.currentPageIndex;

    if (mustClearSelection) {
      final hadSelection = _resetSelectionState();
      // Never notify parent synchronously inside didUpdateWidget (e.g. under LayoutBuilder).
      if (hadSelection && !nonceChanged) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _activeSelection == null) {
            widget.onSelectionChanged?.call(null);
          }
        });
      }
    }

    if (widget.flashingHighlightId != null &&
        widget.flashingHighlightId != oldWidget.flashingHighlightId) {
      unawaited(_triggerFlash());
    }

    final isScrollMode = widget.settings.pageTurnMode == PageTurnMode.scroll;
    final pageIdentityChanged =
        widget.chapterIndex != oldWidget.chapterIndex ||
            widget.currentPageIndex != oldWidget.currentPageIndex;

    final dragInvalidated = pageIdentityChanged ||
        (widget.isLocked && !oldWidget.isLocked) ||
        (widget.isLoadingChapter && !oldWidget.isLoadingChapter) ||
        widget.settings.pageTurnMode != oldWidget.settings.pageTurnMode ||
        widget.settings.showPageDividers != oldWidget.settings.showPageDividers;
    final placeholderInvalidated = pageIdentityChanged ||
        (widget.isLocked && !oldWidget.isLocked) ||
        (oldWidget.isLoadingChapter && !widget.isLoadingChapter) ||
        widget.settings.pageTurnMode != oldWidget.settings.pageTurnMode ||
        widget.settings.showPageDividers != oldWidget.settings.showPageDividers;
    if (dragInvalidated && (_isDraggingTurn || _dragSettling)) {
      _dragController.stop();
      _edgeOffset = 0;
      _isDraggingTurn = false;
      _dragSettling = false;
      _dragDirection = 0;
      _dragProgress = 0.0;
    }
    final wasWaitingPlaceholder = _waitingCrossChapterPlaceholder;
    if (placeholderInvalidated && _waitingCrossChapterPlaceholder) {
      _waitingCrossChapterPlaceholder = false;
      _isDraggingTurn = false;
      _dragSettling = false;
      _dragDirection = 0;
      _dragProgress = 0.0;
    }

    if (pageIdentityChanged) {
      _paragraphKeyPool.clear();
      if (wasWaitingPlaceholder) {
        _outgoingSnapshot = null;
        return;
      }
      if (_suppressNextDidUpdateTransition) {
        _suppressNextDidUpdateTransition = false;
        _outgoingSnapshot = null;
        return;
      }
      if (widget.autoTurnSweepCommitRevision == widget.pageRevision) {
        _turnController.stop();
        _outgoingSnapshot = null;
        return;
      }
      final reduceMotion = AppMotion.reduced(context);
      final mode = widget.settings.pageTurnMode;
      if (!isScrollMode && mode != PageTurnMode.none && !reduceMotion) {
        _turnController.reset();
        _outgoingSnapshot = _buildSnapshot(
          pages: oldWidget.pages,
          pageIndex: oldWidget.currentPageIndex,
          chapterTitle: oldWidget.chapterTitle,
          chapterIndex: oldWidget.chapterIndex,
          viewportWidth: _contentWidth,
          settings: oldWidget.settings,
          progressLabel: oldWidget.progressLabel,
          isBookmarked: oldWidget.isBookmarked,
        );
        _activeTurnDirection = widget.turnDirection >= 0 ? 1 : -1;
        _turnController.duration = mode == PageTurnMode.simulation
            ? const Duration(milliseconds: 310)
            : const Duration(milliseconds: 240);
        unawaited(_turnController.forward());
      } else {
        _turnController.stop();
        _outgoingSnapshot = null;
      }
    }
  }

  List<_ResolvedHighlightSpan> _resolveHighlightsForChapter() {
    final highlights = widget.highlights;
    final body = widget.normalizedChapterBody;
    final chapterIndex = widget.chapterIndex;
    if (_cachedHighlightsChapterIndex == chapterIndex &&
        _cachedHighlightsBody == body &&
        identical(_cachedHighlightsSource, highlights)) {
      return _cachedResolvedHighlights;
    }

    _cachedHighlightsChapterIndex = chapterIndex;
    _cachedHighlightsBody = body;
    _cachedHighlightsSource = highlights;

    if (highlights.isEmpty) {
      _cachedResolvedHighlights = const <_ResolvedHighlightSpan>[];
      return _cachedResolvedHighlights;
    }

    final result = <_ResolvedHighlightSpan>[];
    for (final hl in highlights) {
      if (hl.chapterIndex != chapterIndex) {
        continue;
      }
      final range = body.isEmpty
          ? (start: hl.startOffset, end: hl.endOffset)
          : TextPaginator.resolveHighlightRange(
              normalizedBodyText: body,
              highlight: hl,
            );
      if (range != null && range.end > range.start) {
        result.add(
          _ResolvedHighlightSpan(
            highlight: hl,
            start: range.start,
            end: range.end,
          ),
        );
      }
    }
    _cachedResolvedHighlights = result;
    return result;
  }

  bool _resetSelectionState() {
    if (_activeSelection == null && !_isDraggingHandle) {
      return false;
    }
    _activeSelection = null;
    _isDraggingHandle = false;
    _startHandleRect = null;
    _endHandleRect = null;
    _selectionAnchorOffset = null;
    return true;
  }

  void _clearSelection({bool notify = true}) {
    if (!_resetSelectionState()) {
      return;
    }
    setState(() {});
    if (notify) {
      widget.onSelectionChanged?.call(null);
    }
  }

  RenderParagraph? _findRenderParagraph(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) {
      return null;
    }
    final direct = ctx.findRenderObject();
    if (direct is RenderParagraph && direct.attached) {
      return direct;
    }
    RenderParagraph? found;
    void visit(Element element) {
      if (found != null) {
        return;
      }
      final ro = element.renderObject;
      if (ro is RenderParagraph && ro.attached) {
        found = ro;
        return;
      }
      element.visitChildren(visit);
    }

    if (ctx is Element) {
      ctx.visitChildren(visit);
    }
    return found;
  }

  void _scheduleSelectionGeometryUpdate({required bool isDragging}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activeSelection == null) {
        return;
      }
      _computeAndEmitSelectionGeometry(isDragging: isDragging);
    });
  }

  void _computeAndEmitSelectionGeometry({required bool isDragging}) {
    final sel = _activeSelection;
    final canvasBox =
        _canvasStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (sel == null || canvasBox == null || !canvasBox.attached) {
      return;
    }

    final boxes = <Rect>[];
    final sortedEntries = _activeParagraphs.values.toList()
      ..sort((a, b) => a.paragraph.startOffset.compareTo(b.paragraph.startOffset));

    for (final entry in sortedEntries) {
      final p = entry.paragraph;
      if (p.endOffset <= sel.startOffset || p.startOffset >= sel.endOffset) {
        continue;
      }
      final ro = _findRenderParagraph(entry.key);
      if (ro == null) {
        continue;
      }
      final localStart =
          (sel.startOffset - p.startOffset).clamp(0, p.text.length);
      final localEnd = (sel.endOffset - p.startOffset).clamp(0, p.text.length);
      if (localEnd <= localStart) {
        continue;
      }
      final textBoxes = ro.getBoxesForSelection(
        TextSelection(baseOffset: localStart, extentOffset: localEnd),
      );
      for (final tb in textBoxes) {
        final topLeft = canvasBox.globalToLocal(
          ro.localToGlobal(Offset(tb.left, tb.top)),
        );
        final bottomRight = canvasBox.globalToLocal(
          ro.localToGlobal(Offset(tb.right, tb.bottom)),
        );
        boxes.add(Rect.fromPoints(topLeft, bottomRight));
      }
    }

    if (boxes.isEmpty) {
      if (_startHandleRect != null || _endHandleRect != null) {
        setState(() {
          _startHandleRect = null;
          _endHandleRect = null;
        });
      }
      widget.onSelectionChanged?.call(null);
      return;
    }

    var union = boxes.first;
    for (var i = 1; i < boxes.length; i++) {
      union = union.expandToInclude(boxes[i]);
    }
    if (union.bottom < 0 || union.top > canvasBox.size.height) {
      if (_startHandleRect != null || _endHandleRect != null) {
        setState(() {
          _startHandleRect = null;
          _endHandleRect = null;
        });
      }
      widget.onSelectionChanged?.call(null);
      return;
    }
    final first = boxes.first;
    final last = boxes.last;
    final selectedText = _extractSelectedText(sel.startOffset, sel.endOffset);

    setState(() {
      _startHandleRect = Rect.fromLTWH(first.left, first.top, 2, first.height);
      _endHandleRect = Rect.fromLTWH(last.right, last.top, 2, last.height);
    });

    widget.onSelectionChanged?.call(
      ReaderSelectionInfo(
        startOffset: sel.startOffset,
        endOffset: sel.endOffset,
        selectedText: selectedText,
        selectionRect: union,
        isDragging: isDragging,
      ),
    );
  }

  String _extractSelectedText(int start, int end) {
    final body = widget.normalizedChapterBody;
    if (body.isNotEmpty && start >= 0 && end <= body.length && end > start) {
      return body.substring(start, end);
    }
    final buffer = StringBuffer();
    final sorted = _activeParagraphs.values.toList()
      ..sort((a, b) => a.paragraph.startOffset.compareTo(b.paragraph.startOffset));
    for (final entry in sorted) {
      final p = entry.paragraph;
      if (p.endOffset <= start || p.startOffset >= end) {
        continue;
      }
      final s = (start - p.startOffset).clamp(0, p.text.length);
      final e = (end - p.startOffset).clamp(0, p.text.length);
      if (e > s) {
        if (buffer.isNotEmpty && !p.isContinuation) {
          buffer.write('\n');
        }
        buffer.write(p.text.substring(s, e));
      }
    }
    return buffer.toString();
  }

  ({TextPageParagraph paragraph, int globalOffset})? _hitTestParagraphOffset(
    Offset globalPosition, {
    bool allowNearest = false,
  }) {
    _RenderedParagraphEntry? exactEntry;
    _RenderedParagraphEntry? nearestEntry;
    var bestDistance = double.infinity;

    for (final entry in _activeParagraphs.values) {
      final ro = _findRenderParagraph(entry.key);
      if (ro == null) {
        continue;
      }
      final topLeft = ro.localToGlobal(Offset.zero);
      final rect = topLeft & ro.size;
      if (rect.contains(globalPosition)) {
        exactEntry = entry;
        break;
      }
      if (allowNearest) {
        final dx = globalPosition.dx < rect.left
            ? rect.left - globalPosition.dx
            : (globalPosition.dx > rect.right
                ? globalPosition.dx - rect.right
                : 0.0);
        final dy = globalPosition.dy < rect.top
            ? rect.top - globalPosition.dy
            : (globalPosition.dy > rect.bottom
                ? globalPosition.dy - rect.bottom
                : 0.0);
        final dist = dx * dx + dy * dy;
        if (dist < bestDistance) {
          bestDistance = dist;
          nearestEntry = entry;
        }
      }
    }

    final chosen = exactEntry ?? (allowNearest ? nearestEntry : null);
    if (chosen == null) {
      return null;
    }
    final ro = _findRenderParagraph(chosen.key);
    if (ro == null) {
      return null;
    }
    final local = ro.globalToLocal(globalPosition);
    final clampedLocal = Offset(
      local.dx.clamp(0.0, ro.size.width),
      local.dy.clamp(0.0, ro.size.height),
    );
    final pos = ro.getPositionForOffset(clampedLocal);
    final localOffset = pos.offset.clamp(0, chosen.paragraph.text.length);
    return (
      paragraph: chosen.paragraph,
      globalOffset: chosen.paragraph.startOffset + localOffset,
    );
  }

  _ResolvedHighlightSpan? _hitTestExistingHighlight(Offset globalPosition) {
    final resolved = _resolveHighlightsForChapter();
    if (resolved.isEmpty) {
      return null;
    }
    final hit = _hitTestParagraphOffset(globalPosition);
    if (hit == null) {
      return null;
    }
    for (final item in resolved) {
      if (hit.globalOffset >= item.start && hit.globalOffset <= item.end) {
        return item;
      }
    }
    return null;
  }

  Rect? _computeHighlightGlobalToLocalRect(_ResolvedHighlightSpan span) {
    final canvasBox =
        _canvasStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (canvasBox == null || !canvasBox.attached) {
      return null;
    }
    final rects = <Rect>[];
    for (final entry in _activeParagraphs.values) {
      final p = entry.paragraph;
      if (p.endOffset <= span.start || p.startOffset >= span.end) {
        continue;
      }
      final ro = _findRenderParagraph(entry.key);
      if (ro == null) {
        continue;
      }
      final ls = (span.start - p.startOffset).clamp(0, p.text.length);
      final le = (span.end - p.startOffset).clamp(0, p.text.length);
      if (le <= ls) {
        continue;
      }
      for (final tb in ro.getBoxesForSelection(
        TextSelection(baseOffset: ls, extentOffset: le),
      )) {
        final tl = canvasBox.globalToLocal(
          ro.localToGlobal(Offset(tb.left, tb.top)),
        );
        final br = canvasBox.globalToLocal(
          ro.localToGlobal(Offset(tb.right, tb.bottom)),
        );
        rects.add(Rect.fromPoints(tl, br));
      }
    }
    if (rects.isEmpty) {
      return null;
    }
    var union = rects.first;
    for (var i = 1; i < rects.length; i++) {
      union = union.expandToInclude(rects[i]);
    }
    return union;
  }

  static bool _isBoundaryChar(String ch) {
    return ch == '\u3000' ||
        ch == ' ' ||
        ch == '\n' ||
        ch == '，' ||
        ch == '。' ||
        ch == '！' ||
        ch == '？' ||
        ch == '；' ||
        ch == '：' ||
        ch == '、' ||
        ch == '“' ||
        ch == '”' ||
        ch == '‘' ||
        ch == '’' ||
        ch == '（' ||
        ch == '）' ||
        ch == ',' ||
        ch == '.' ||
        ch == '!' ||
        ch == '?' ||
        ch == ';';
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    if (widget.isLocked || widget.isLoadingChapter) {
      return;
    }
    final hit = _hitTestParagraphOffset(details.globalPosition);
    if (hit == null) {
      return;
    }
    final p = hit.paragraph;
    if (!p.isSelectableBody || p.text.isEmpty) {
      return;
    }
    var localIdx = (hit.globalOffset - p.startOffset).clamp(0, p.text.length - 1);
    while (localIdx < p.text.length && p.text[localIdx] == '\u3000') {
      localIdx++;
    }
    if (localIdx >= p.text.length) {
      localIdx = p.text.length - 1;
    }
    while (localIdx > 0 && p.text[localIdx] == '\u3000') {
      localIdx--;
    }

    var startLocal = localIdx;
    var endLocal = (localIdx + 1).clamp(1, p.text.length);

    // Expand up to 2..6 non-boundary characters around tap point
    while (startLocal > 0 &&
        (endLocal - startLocal) < 3 &&
        !_isBoundaryChar(p.text[startLocal - 1])) {
      startLocal--;
    }
    while (endLocal < p.text.length &&
        (endLocal - startLocal) < 5 &&
        !_isBoundaryChar(p.text[endLocal])) {
      endLocal++;
    }

    final globalStart = p.startOffset + startLocal;
    final globalEnd = math.max(globalStart + 1, p.startOffset + endLocal);

    setState(() {
      _selectionAnchorOffset = globalStart;
      _activeSelection = _ActiveTextSelection(
        startOffset: globalStart,
        endOffset: globalEnd,
      );
      _isDraggingHandle = false;
    });
    _scheduleSelectionGeometryUpdate(isDragging: true);
  }

  void _handleLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_activeSelection == null || _selectionAnchorOffset == null) {
      return;
    }
    final hit =
        _hitTestParagraphOffset(details.globalPosition, allowNearest: true);
    if (hit == null) {
      return;
    }
    final anchor = _selectionAnchorOffset!;
    final nextOffset = hit.globalOffset;
    final start = math.min(anchor, nextOffset);
    final end = math.max(anchor + 1, nextOffset);
    if (start == _activeSelection!.startOffset &&
        end == _activeSelection!.endOffset) {
      return;
    }
    setState(() {
      _activeSelection = _ActiveTextSelection(startOffset: start, endOffset: end);
    });
    _scheduleSelectionGeometryUpdate(isDragging: true);
  }

  void _handleLongPressEnd(LongPressEndDetails details) {
    if (_activeSelection == null) {
      return;
    }
    _selectionAnchorOffset = null;
    _computeAndEmitSelectionGeometry(isDragging: false);
    _scheduleSelectionGeometryUpdate(isDragging: false);
  }

  void _updateSelectionFromHandleDrag({
    required bool isStartHandle,
    required Offset globalPosition,
  }) {
    final sel = _activeSelection;
    if (sel == null) {
      return;
    }
    final hit = _hitTestParagraphOffset(globalPosition, allowNearest: true);
    if (hit == null) {
      return;
    }
    var newStart = sel.startOffset;
    var newEnd = sel.endOffset;
    if (isStartHandle) {
      if (hit.globalOffset < newEnd) {
        newStart = hit.globalOffset;
      } else if (hit.globalOffset > newEnd) {
        newStart = newEnd;
        newEnd = hit.globalOffset;
      }
    } else {
      if (hit.globalOffset > newStart) {
        newEnd = hit.globalOffset;
      } else if (hit.globalOffset < newStart) {
        newEnd = newStart;
        newStart = hit.globalOffset;
      }
    }
    if (newEnd <= newStart) {
      newEnd = newStart + 1;
    }
    setState(() {
      _activeSelection =
          _ActiveTextSelection(startOffset: newStart, endOffset: newEnd);
    });
    _scheduleSelectionGeometryUpdate(isDragging: true);
  }

  void _handleTapUp(TapUpDetails details, double width, bool isScrollMode) {
    if (widget.isLocked) {
      return;
    }
    if (_activeSelection != null) {
      _clearSelection();
      return;
    }

    final hitHighlight = _hitTestExistingHighlight(details.globalPosition);
    if (hitHighlight != null && widget.onTapHighlight != null) {
      final anchorRect = _computeHighlightGlobalToLocalRect(hitHighlight) ??
          Rect.fromCenter(
            center: details.localPosition,
            width: 80,
            height: 24,
          );
      widget.onTapHighlight!(hitHighlight.highlight, anchorRect);
      return;
    }

    if (isScrollMode) {
      widget.onTapCenter?.call();
      return;
    }
    final dx = details.localPosition.dx;
    if (dx < width * 0.28) {
      widget.onTapPrevious?.call();
    } else if (dx > width * 0.72) {
      widget.onTapNext?.call();
    } else {
      widget.onTapCenter?.call();
    }
  }

  (Offset, Size)? _pageTouch(Offset globalPosition) {
    final target = _paginatedAreaKey.currentContext?.findRenderObject();
    if (target is! RenderBox || !target.hasSize) return null;
    return (target.globalToLocal(globalPosition), target.size);
  }

  SimulationCurlCorner? _detectCurlCorner(
    Offset position,
    int direction, {
    bool includeFooterCenter = true,
  }) {
    if (widget.settings.pageTurnMode != PageTurnMode.simulation) return null;
    final start = _pageTouch(position);
    if (start == null) return null;
    final (point, area) = start;
    // The footer itself can grab the lower corner from anywhere across
    // its width. In split mode it is below the moving sheet.
    final footerTop = widget.settings.showPageDividers
        ? area.height
        : area.height - 44.0;
    if (includeFooterCenter && point.dy >= footerTop) {
      return SimulationCurlCorner.bottom;
    }
    final edgeWidth = (area.width * 0.20).clamp(36.0, 96.0);
    final cornerHeight = (area.height * 0.20).clamp(44.0, 150.0);
    final startsAtEdge = direction > 0
        ? point.dx >= area.width - edgeWidth
        : point.dx <= edgeWidth;
    if (!startsAtEdge) return null;
    if (point.dy <= cornerHeight) return SimulationCurlCorner.top;
    if (point.dy >= area.height - cornerHeight) return SimulationCurlCorner.bottom;
    return null;
  }

  void _handleHorizontalDragStart(DragStartDetails details) {
    if (widget.isLocked ||
        widget.isLoadingChapter ||
        _isDraggingHandle ||
        _activeSelection != null ||
        _waitingCrossChapterPlaceholder ||
        _dragSettling) {
      return;
    }
    final mode = widget.settings.pageTurnMode;
    if (mode == PageTurnMode.scroll || mode == PageTurnMode.none) {
      return;
    }
    // A tap has already committed its page. A new drag can take over its paint.
    if (_turnController.isAnimating) _turnController.value = 1;
    _isDraggingTurn = true;
    _dragDirection = 0;
    _dragDeltaX = 0.0;
    _dragProgress = 0.0;
    _dragCorner = null;
    final hit = _pageTouch(_pageDragOrigin ?? details.globalPosition);
    _touchYRatio = hit == null
        ? 0.72
        : (hit.$1.dy / math.max(1.0, hit.$2.height)).clamp(0.0, 1.0);
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_isDraggingTurn) {
      return;
    }
    _dragDeltaX += details.delta.dx;
    final safePages = _safePages(
      widget.pages,
      widget.chapterTitle,
      widget.chapterIndex,
    );
    final clampedIndex = widget.currentPageIndex.clamp(0, safePages.length - 1);
    final step = TextPaginator.isTwoColumnLayout(_contentWidth, widget.settings)
        ? 2
        : 1;

    if (_dragDirection == 0) {
      final atEdge = _dragDeltaX < 0
          ? clampedIndex + step >= safePages.length && !widget.hasNextPage
          : clampedIndex == 0 && !widget.hasPreviousPage;
      if (atEdge && !AppMotion.reduced(context)) {
        setState(
          () => _edgeOffset = 12 * _dragDeltaX / (80 + _dragDeltaX.abs()),
        );
        return;
      }
      if (_edgeOffset != 0) setState(() => _edgeOffset = 0);
      if (atEdge || _dragDeltaX.abs() <= 4) return;
      _dragDirection = _dragDeltaX < 0 ? 1 : -1;
    }

    final origin = _pageDragOrigin;
    if (origin != null) {
      _dragCorner ??= _detectCurlCorner(origin, _dragDirection);
    }

    final effectiveDelta = _dragDirection == 1
        ? (-_dragDeltaX).clamp(0.0, _viewportWidth)
        : _dragDeltaX.clamp(0.0, _viewportWidth);
    setState(() {
      _dragProgress = (effectiveDelta / math.max(1.0, _viewportWidth)).clamp(0.0, 1.0);
      final hit = _pageTouch(details.globalPosition);
      if (hit != null) {
        final (point, area) = hit;
        final height = math.max(1.0, area.height);
        final lift = details.globalPosition.dy -
            (origin?.dy ?? details.globalPosition.dy);
        // A split footer can sit outside the painted sheet. Measure motion
        // from touch-down so the curl reacts before crossing the divider.
        _touchYRatio = switch (_dragCorner) {
          SimulationCurlCorner.top => (lift / height).clamp(0.0, 1.0),
          SimulationCurlCorner.bottom => (1 + lift / height).clamp(0.0, 1.0),
          null => (point.dy / height).clamp(0.0, 1.0),
        };
      }
    });
  }

  Future<void> _handleHorizontalDragEnd(DragEndDetails details) =>
      _settleHorizontalDrag(details.primaryVelocity ?? 0.0);

  Future<void> _settleHorizontalDrag(
    double velocity, {
    bool canceled = false,
  }) async {
    if (!_isDraggingTurn || _dragSettling) {
      return;
    }
    if (_dragDirection == 0) {
      if (_edgeOffset != 0) setState(() => _edgeOffset = 0);
      _isDraggingTurn = false;
      return;
    }

    final mode = widget.settings.pageTurnMode;
    final forwardSpeed = -_dragDirection * velocity;
    final width = math.max(1.0, _viewportWidth);
    final momentum = forwardSpeed.clamp(-1800.0, 1800.0) * 0.10 / width;
    final shouldTurn = !canceled &&
        (mode == PageTurnMode.simulation
            ? _dragProgress >= 0.04 &&
                _dragProgress + momentum.clamp(-0.15, 0.15) >= 0.25
            : _dragProgress >= 0.25 || forwardSpeed > 220.0);
    final reduceMotion = AppMotion.reduced(context);
    final direction = _dragDirection;
    final safePages = _safePages(
      widget.pages,
      widget.chapterTitle,
      widget.chapterIndex,
    );
    final clampedIndex = widget.currentPageIndex.clamp(0, safePages.length - 1);
    final step =
        TextPaginator.isTwoColumnLayout(_contentWidth, widget.settings) ? 2 : 1;
    final isSameChapterTurn = direction == 1
        ? clampedIndex + step < safePages.length
        : clampedIndex > 0;

    if (shouldTurn) {
      if (!reduceMotion && _dragProgress < 0.99) {
        _dragSettling = true;
        final speedBonus = forwardSpeed.clamp(0.0, 1600.0) / 24;
        final duration = mode == PageTurnMode.simulation
            ? Duration(
                milliseconds:
                    (140 + (1.0 - _dragProgress) * 145 - speedBonus).round(),
              )
            : Duration(milliseconds: (90 + (1 - _dragProgress) * 150 - speedBonus)
                .clamp(75, 240).round());
        try {
          _dragController.value = _dragProgress;
          await _dragController.animateTo(
            1.0,
            duration: duration,
            curve: Curves.easeOutCubic,
          ).orCancel;
        } on TickerCanceled {
          return;
        }
      }
      if (!mounted) {
        return;
      }
      if (isSameChapterTurn) {
        setState(() {
          _isDraggingTurn = false;
          _dragSettling = false;
          _dragDirection = 0;
          _dragProgress = 0.0;
          _suppressNextDidUpdateTransition = true;
        });
      } else {
        setState(() {
          _isDraggingTurn = false;
          _dragSettling = false;
          _dragProgress = 1.0;
          _waitingCrossChapterPlaceholder = true;
        });
      }
      if (direction == 1) {
        widget.onTapNext?.call();
      } else {
        widget.onTapPrevious?.call();
      }
      if (!isSameChapterTurn) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_waitingCrossChapterPlaceholder) {
            return;
          }
          if (!widget.isLoadingChapter) {
            setState(() {
              _waitingCrossChapterPlaceholder = false;
              _isDraggingTurn = false;
              _dragSettling = false;
              _dragDirection = 0;
              _dragProgress = 0.0;
            });
          }
        });
      }
    } else {
      if (!reduceMotion && _dragProgress > 0.01) {
        _dragSettling = true;
        final duration = mode == PageTurnMode.simulation
            ? Duration(
                milliseconds: (115 + 180 * _dragProgress).clamp(115, 230).round(),
              )
            : Duration(milliseconds: (95 + 150 * _dragProgress +
                forwardSpeed.clamp(-1200, 0) / 32).clamp(75, 220).round());
        try {
          // The controller is idle during the drag; seed it before rebounding.
          _dragController.value = _dragProgress;
          await _dragController.animateBack(
            0.0,
            duration: duration,
            curve: Curves.easeOutCubic,
          ).orCancel;
        } on TickerCanceled {
          return;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _isDraggingTurn = false;
        _dragSettling = false;
        _dragDirection = 0;
        _dragProgress = 0.0;
      });
    }
  }

  void _handleHorizontalDragCancel() {
    if (_isDraggingTurn && !_dragSettling) {
      unawaited(_settleHorizontalDrag(0.0, canceled: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final safePages = _safePages(
      widget.pages,
      widget.chapterTitle,
      widget.chapterIndex,
    );
    final clampedIndex = widget.currentPageIndex.clamp(0, safePages.length - 1);
    final currentPage = safePages[clampedIndex];
    final resolvedHighlights = _resolveHighlightsForChapter();

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (widget.isLocked || event is! KeyDownEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.pageDown ||
            key == LogicalKeyboardKey.space) {
          widget.onTapNext?.call();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.pageUp) {
          widget.onTapPrevious?.call();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          _viewportWidth = constraints.maxWidth;
          final safeHorizontal = MediaQuery.paddingOf(context).horizontal;
          final contentWidth =
              (constraints.maxWidth - safeHorizontal).clamp(160.0, 4000.0);
          _contentWidth = contentWidth;
          final isScrollMode =
              widget.settings.pageTurnMode == PageTurnMode.scroll;
          final useTwoColumns = !isScrollMode &&
              TextPaginator.isTwoColumnLayout(
                contentWidth,
                widget.settings,
              );
          final secondPage = (useTwoColumns && clampedIndex + 1 < safePages.length)
              ? safePages[clampedIndex + 1]
              : null;

          final currentSnapshot = _CanvasPageSnapshot(
            chapterIndex: widget.chapterIndex,
            pageIndex: clampedIndex,
            leftPage: currentPage,
            rightPage: secondPage,
            twoColumns: useTwoColumns,
            chapterTitle: widget.chapterTitle,
            totalPages: safePages.length,
            progressLabel: widget.progressLabel,
            isBookmarked: widget.isBookmarked,
          );

          _activeParagraphs.clear();

          return RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: <Type, GestureRecognizerFactory>{
              TapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                () => TapGestureRecognizer(),
                (instance) {
                  instance.onTapUp = (details) => _handleTapUp(
                        details,
                        constraints.maxWidth,
                        isScrollMode,
                      );
                },
              ),
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                  LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: const Duration(milliseconds: 350),
                ),
                (instance) {
                  instance.onLongPressStart = _handleLongPressStart;
                  instance.onLongPressMoveUpdate = _handleLongPressMoveUpdate;
                  instance.onLongPressEnd = _handleLongPressEnd;
                },
              ),
              if (!isScrollMode && widget.onSwipeDownBookmark != null)
                _CancelableBookmarkDrag: _bookmarkSwipeFactory(),
              if (!isScrollMode)
                _CancelablePageDrag:
                    GestureRecognizerFactoryWithHandlers<_CancelablePageDrag>(
                  _CancelablePageDrag.new,
                  (instance) {
                    instance.dragStartBehavior = DragStartBehavior.down;
                    instance.onDown = (details) {
                      // Finish the already decided turn (or rebound) once.
                      // A canceled ticker would discard the pending page commit.
                      if (_dragSettling && _dragController.isAnimating) {
                        _dragController.stop(canceled: false);
                      }
                      _pageDragOrigin = details.globalPosition;
                    };
                    instance.onStart = _handleHorizontalDragStart;
                    instance.onUpdate = _handleHorizontalDragUpdate;
                    instance.onEnd = (details) =>
                        unawaited(_handleHorizontalDragEnd(details));
                    instance.onCancel = _handleHorizontalDragCancel;
                    instance.onPointerCanceled = _handleHorizontalDragCancel;
                  },
                ),
            },
            child: Stack(
              key: _canvasStackKey,
              children: <Widget>[
                TweenAnimationBuilder<double>(
                  tween: Tween(end: _edgeOffset),
                  duration: _edgeOffset != 0 || AppMotion.reduced(context)
                      ? Duration.zero
                      : AppMotion.pressOut,
                  curve: AppMotion.settle,
                  builder: (_, dx, child) =>
                      Transform.translate(offset: Offset(dx, 0), child: child),
                  child: SafeArea(
                    child: _buildReadingSurface(
                      tokens,
                      currentSnapshot,
                      safePages,
                      clampedIndex,
                      isScrollMode,
                      resolvedHighlights,
                    ),
                  ),
                ),
                if (widget.isLoadingChapter)
                  Positioned.fill(
                    child: Center(
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: BackdropFilter(
                            enabled: tokens.appStyle == AppStyle.liquidGlass,
                            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                            child: Container(
                              key: const ValueKey('reader-chapter-loading'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.appStyle == AppStyle.liquidGlass
                                    ? tokens.cardSurface.withValues(alpha: 0.44)
                                    : tokens.cardSurface.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: tokens.appStyle == AppStyle.liquidGlass
                                      ? Colors.white.withValues(alpha: 0.36)
                                      : tokens.hairlineBorder,
                                  width: tokens.hairlineWidth,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: tokens.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '正在加载章节...',
                                    style: TextStyle(
                                      color: tokens.inkSecondary,
                                      fontSize: 11.5,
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
                if (_activeSelection != null &&
                    _startHandleRect != null &&
                    _endHandleRect != null) ...<Widget>[
                  _buildSelectionHandle(
                    tokens: tokens,
                    anchorRect: _startHandleRect!,
                    isStart: true,
                    canvasSize: Size(constraints.maxWidth, constraints.maxHeight),
                  ),
                  _buildSelectionHandle(
                    tokens: tokens,
                    anchorRect: _endHandleRect!,
                    isStart: false,
                    canvasSize: Size(constraints.maxWidth, constraints.maxHeight),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildReadingSurface(
    AppTokens tokens,
    _CanvasPageSnapshot current,
    List<TextPageData> safePages,
    int pageIndex,
    bool isScrollMode,
    List<_ResolvedHighlightSpan> highlights,
  ) {
    Widget paginated() => LayoutBuilder(
          builder: (context, constraints) => KeyedSubtree(
            key: _paginatedAreaKey,
            child: _buildPaginatedArea(
              tokens: tokens,
              bodySize: constraints.biggest,
              currentSnapshot: current,
              safePages: safePages,
              clampedIndex: pageIndex,
              useTwoColumns: current.twoColumns,
              resolvedHighlights: highlights,
            ),
          ),
        );
    if (!isScrollMode && !widget.settings.showPageDividers) {
      return paginated();
    }
    return _buildPageChrome(
      tokens,
      current,
      isScrollMode ? _buildScrollBody(tokens, highlights) : paginated(),
      isScrollMode: isScrollMode,
    );
  }

  Widget _buildPageChrome(
    AppTokens tokens,
    _CanvasPageSnapshot snapshot,
    Widget body, {
    bool isScrollMode = false,
  }) {
    final label = isScrollMode
        ? '连续滚动阅读'
        : snapshot.rightPage != null
            ? '第 ${snapshot.pageIndex + 1}-${snapshot.pageIndex + 2} / ${snapshot.totalPages} 页'
            : '第 ${snapshot.pageIndex + 1} / ${snapshot.totalPages} 页';
    final footerStyle = TextStyle(
      color: tokens.inkMuted,
      fontSize: 11.5,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final divider = Opacity(
      opacity: widget.settings.showPageDividers ? 1 : 0,
      child: const HairlineDivider(structural: true),
    );
    final frame = widget.settings.style;
    final ornament = switch (frame) {
      ReaderStyle.paper => null,
      ReaderStyle.realistic => Icons.auto_stories_outlined,
      ReaderStyle.ebook => Icons.book_outlined,
      ReaderStyle.classical => Icons.history_edu_outlined,
    };
    Widget header = Row(
      children: <Widget>[
        if (ornament != null) ...[
          Icon(ornament, size: 11.5, color: tokens.accent),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            snapshot.chapterTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.inkMuted,
              fontSize: 11.5,
              letterSpacing: 0.2,
            ),
          ),
        ),
        if (snapshot.isBookmarked) ...<Widget>[
          const SizedBox(width: 8),
          Icon(Icons.bookmark_rounded, size: 13, color: tokens.accent),
        ],
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _viewportWidth * 0.40),
          child: Text(
            widget.bookTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: tokens.inkMuted, fontSize: 11.5),
          ),
        ),
      ],
    );
    if (isScrollMode && widget.onSwipeDownBookmark != null) {
      // Start above the scroll view so normal body drags still scroll.
      header = RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {_CancelableBookmarkDrag: _bookmarkSwipeFactory()},
        child: header,
      );
    }
    final page = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.settings.horizontalPadding,
        vertical: 14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          header,
          const SizedBox(height: 10),
          divider,
          const SizedBox(height: 16),
          Expanded(child: body),
          const SizedBox(height: 10),
          divider,
          const SizedBox(height: 8),
          Opacity(
            opacity: widget.settings.showProgress ? 1 : 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(label, style: footerStyle),
                Text(snapshot.progressLabel, style: footerStyle),
              ],
            ),
          ),
        ],
      ),
    );
    // Keep the wrapper stable even when switching to or from no frame so
    // the scroll view (and its position) stays mounted.
    return CustomPaint(
      painter: frame == ReaderStyle.paper
          ? null
          : ReaderFramePainter(
              style: frame,
              ink: tokens.inkMuted,
              accent: tokens.accent,
              writingMargin: widget.settings.horizontalPadding,
            ),
      child: page,
    );
  }

  GestureRecognizerFactoryWithHandlers<_CancelableBookmarkDrag>
      _bookmarkSwipeFactory() =>
          GestureRecognizerFactoryWithHandlers<_CancelableBookmarkDrag>(
            _CancelableBookmarkDrag.new,
            (instance) {
              // Give steep diagonal corner drags to the page curl, not the
              // competing vertical bookmark recognizer.
              instance.canStartAt = (position) =>
                  _detectCurlCorner(position, 1, includeFooterCenter: false) ==
                      null &&
                  _detectCurlCorner(position, -1, includeFooterCenter: false) ==
                      null;
              instance.onStart = _startBookmarkSwipe;
              instance.onUpdate = _updateBookmarkSwipe;
              instance.onEnd = _endBookmarkSwipe;
              instance.onCancel = _cancelBookmarkSwipe;
              instance.onPointerCanceled = _cancelBookmarkSwipe;
            },
          );

  int? _bookmarkSwipeRevision;
  double _bookmarkSwipeDistance = 0;

  void _startBookmarkSwipe(DragStartDetails details) {
    _bookmarkSwipeRevision = widget.pageRevision;
    _bookmarkSwipeDistance = 0;
  }

  void _updateBookmarkSwipe(DragUpdateDetails details) {
    _bookmarkSwipeDistance += details.primaryDelta ?? 0;
  }

  void _endBookmarkSwipe(DragEndDetails details) {
    final shouldAdd = _bookmarkSwipeRevision == widget.pageRevision &&
        _bookmarkSwipeDistance >= 52 &&
        !widget.isLocked &&
        !widget.isLoadingChapter &&
        !_isDraggingTurn &&
        !_dragSettling &&
        _activeSelection == null;
    _cancelBookmarkSwipe();
    if (shouldAdd) widget.onSwipeDownBookmark?.call();
  }

  void _cancelBookmarkSwipe() {
    _bookmarkSwipeRevision = null;
    _bookmarkSwipeDistance = 0;
  }

  Widget _buildSelectionHandle({
    required AppTokens tokens,
    required Rect anchorRect,
    required bool isStart,
    required Size canvasSize,
  }) {
    const touchSize = 36.0;
    final left = (anchorRect.left - touchSize / 2)
        .clamp(0.0, math.max(0.0, canvasSize.width - touchSize))
        .toDouble();
    final top = (isStart
            ? (anchorRect.top - 22.0)
                .clamp(0.0, math.max(0.0, canvasSize.height - touchSize))
            : (anchorRect.bottom - 12.0)
                .clamp(0.0, math.max(0.0, canvasSize.height - touchSize)))
        .toDouble();

    return Positioned(
      left: left,
      top: top,
      width: touchSize,
      height: touchSize,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) {
          setState(() => _isDraggingHandle = true);
          _computeAndEmitSelectionGeometry(isDragging: true);
        },
        onPanUpdate: (details) => _updateSelectionFromHandleDrag(
          isStartHandle: isStart,
          globalPosition: details.globalPosition,
        ),
        onPanEnd: (_) {
          setState(() => _isDraggingHandle = false);
          _scheduleSelectionGeometryUpdate(isDragging: false);
        },
        onPanCancel: () {
          setState(() => _isDraggingHandle = false);
          _scheduleSelectionGeometryUpdate(isDragging: false);
        },
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: isStart
                ? <Widget>[
                    Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(9),
                          topRight: Radius.circular(9),
                          bottomLeft: Radius.circular(9),
                        ),
                      ),
                    ),
                    Container(
                      width: 2,
                      height: 14,
                      color: tokens.accent,
                    ),
                  ]
                : <Widget>[
                    Container(
                      width: 2,
                      height: 14,
                      color: tokens.accent,
                    ),
                    Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                        color: tokens.accent,
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(9),
                          bottomLeft: Radius.circular(9),
                          bottomRight: Radius.circular(9),
                        ),
                      ),
                    ),
                  ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaginatedArea({
    required AppTokens tokens,
    required Size bodySize,
    required _CanvasPageSnapshot currentSnapshot,
    required List<TextPageData> safePages,
    required int clampedIndex,
    required bool useTwoColumns,
    required List<_ResolvedHighlightSpan> resolvedHighlights,
  }) {
    final mode = widget.settings.pageTurnMode;

    // Case 1: Interactive drag (or settling cross-chapter placeholder)
    if ((_isDraggingTurn && _dragDirection != 0) || _dragSettling || _waitingCrossChapterPlaceholder) {
      final dir = _dragDirection >= 0 ? 1 : -1;
      final step = useTwoColumns ? 2 : 1;
      final targetIndex = dir < 0 && clampedIndex > 0
          ? math.max(0, clampedIndex - step)
          : clampedIndex + dir * step;
      final Widget targetView;
      if (targetIndex >= 0 && targetIndex < safePages.length) {
        final targetSecond = (useTwoColumns && targetIndex + 1 < safePages.length)
            ? safePages[targetIndex + 1]
            : null;
        final targetSnap = _CanvasPageSnapshot(
          chapterIndex: widget.chapterIndex,
          pageIndex: targetIndex,
          leftPage: safePages[targetIndex],
          rightPage: targetSecond,
          twoColumns: useTwoColumns,
          chapterTitle: widget.chapterTitle,
          totalPages: safePages.length,
          progressLabel: _progressLabelFor(targetIndex, safePages.length),
          isBookmarked: widget.isBookmarked,
        );
        targetView = _buildOpaqueSnapshotView(
          tokens: tokens,
          snapshot: targetSnap,
          highlights: resolvedHighlights,
          registerKeys: false,
        );
      } else {
        final label = dir > 0
            ? (widget.previewNextChapterTitle ?? '即将进入下一章')
            : (widget.previewPreviousChapterTitle ?? '即将返回上一章');
        targetView = _buildCrossChapterOpaqueCard(tokens, label);
      }

      final currentView = _buildOpaqueSnapshotView(
        tokens: tokens,
        snapshot: currentSnapshot,
        highlights: resolvedHighlights,
        registerKeys: true,
      );

      return _buildTransitionStack(
        tokens: tokens,
        mode: mode,
        bodySize: bodySize,
        progress: _dragProgress,
        direction: dir,
        touchYRatio: _touchYRatio,
        corner: _dragCorner,
        bottomView: dir == 1 ? targetView : currentView,
        topView: dir == 1 ? currentView : targetView,
        slideOutgoingView: currentView,
        slideIncomingView: targetView,
      );
    }

    // Case 2: Programmatic transition animation between outgoing and current page
    if (_outgoingSnapshot != null &&
        _turnController.isAnimating &&
        mode != PageTurnMode.none) {
      final t = Curves.easeOutCubic.transform(_turnController.value);
      final dir = _activeTurnDirection;
      final outgoingView = _buildOpaqueSnapshotView(
        tokens: tokens,
        snapshot: _outgoingSnapshot!,
        highlights: const <_ResolvedHighlightSpan>[],
        registerKeys: false,
      );
      final incomingView = _buildOpaqueSnapshotView(
        tokens: tokens,
        snapshot: currentSnapshot,
        highlights: resolvedHighlights,
        registerKeys: true,
      );

      return _buildTransitionStack(
        tokens: tokens,
        mode: mode,
        bodySize: bodySize,
        progress: t,
        direction: dir,
        touchYRatio: 0.72,
        bottomView: dir == 1 ? incomingView : outgoingView,
        topView: dir == 1 ? outgoingView : incomingView,
        slideOutgoingView: outgoingView,
        slideIncomingView: incomingView,
      );
    }

    final sweep = widget.autoTurnSweepProgress;
    final currentView = _buildOpaqueSnapshotView(
      tokens: tokens,
      snapshot: currentSnapshot,
      highlights: resolvedHighlights,
      registerKeys: true,
    );
    if (sweep == null || widget.isLocked || widget.isLoadingChapter ||
        _activeSelection != null) {
      return ClipRect(child: currentView);
    }
    final nextIndex = clampedIndex + (useTwoColumns ? 2 : 1);
    final nextView = nextIndex < safePages.length
        ? _buildOpaqueSnapshotView(
            tokens: tokens,
            snapshot: _CanvasPageSnapshot(
              chapterIndex: widget.chapterIndex,
              pageIndex: nextIndex,
              leftPage: safePages[nextIndex],
              rightPage: useTwoColumns && nextIndex + 1 < safePages.length
                  ? safePages[nextIndex + 1]
                  : null,
              twoColumns: useTwoColumns,
              chapterTitle: widget.chapterTitle,
              totalPages: safePages.length,
              progressLabel: _progressLabelFor(nextIndex, safePages.length),
              isBookmarked: widget.isBookmarked,
            ),
            highlights: resolvedHighlights,
            registerKeys: false,
          )
        : widget.hasNextPage
            ? _buildCrossChapterOpaqueCard(
                tokens,
                widget.previewNextChapterTitle ?? '即将进入下一章',
              )
            : null;
    return ValueListenableBuilder<double>(
      valueListenable: sweep,
      child: currentView,
      builder: (context, progress, current) {
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              current!,
              if (progress > 0 && nextView != null)
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: ClipRect(
                      clipper: _SweepPageClipper(progress),
                      child: nextView,
                    ),
                  ),
                ),
              if (progress > 0)
                Positioned(
                  top: (bodySize.height * progress - 1)
                      .clamp(0.0, math.max(0.0, bodySize.height - 2)),
                  left: 0,
                  right: 0,
                  height: 2,
                  child: IgnorePointer(
                    child: ColoredBox(
                      key: const ValueKey('reader-auto-turn-sweep-line'),
                      color: tokens.accent,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _progressLabelFor(int index, int totalPages) {
    final progress = (widget.chapterIndex + (index + 1) / totalPages) /
        math.max(1, widget.totalChapters);
    return '${(progress.clamp(0.0, 1.0) * 100).toStringAsFixed(1)}%';
  }

  Widget _buildTransitionStack({

    required AppTokens tokens,
    required PageTurnMode mode,
    required Size bodySize,
    required double progress,
    required int direction,
    required double touchYRatio,
    SimulationCurlCorner? corner,
    required Widget bottomView,
    required Widget topView,
    required Widget slideOutgoingView,
    required Widget slideIncomingView,
  }) {
    final w = bodySize.width;
    final p = progress.clamp(0.0, 1.0);

    switch (mode) {
      case PageTurnMode.simulation:
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(child: bottomView),
              Positioned.fill(
                child: ClipPath(
                  clipper: SimulationCurlClipper(
                    progress: p,
                    direction: direction,
                    touchYRatio: touchYRatio,
                    corner: corner,
                  ),
                  child: RepaintBoundary(child: topView),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: SimulationCurlPainter(
                        progress: p,
                        direction: direction,
                        touchYRatio: touchYRatio,
                        corner: corner,
                        curlTokens: tokens.pageCurl,
                        hairlineBorder: tokens.hairlineBorder,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      case PageTurnMode.cover:
        // Forward: topView (outgoing) peels left (0 -> -w) exposing opaque bottomView (new).
        // Backward: topView (previous) slides in from left (-w -> 0) covering opaque bottomView (old).
        final dx = direction >= 0 ? -w * p : -w * (1.0 - p);
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Positioned.fill(child: bottomView),
              Transform.translate(
                offset: Offset(dx, 0),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    topView,
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: 0,
                      width: 16,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                Colors.transparent,
                                tokens.pageCurl.shadowCast.withValues(alpha: 0.16),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case PageTurnMode.slide:
        final outDx = direction >= 0 ? -w * p : w * p;
        final inDx = direction >= 0 ? w * (1.0 - p) : -w * (1.0 - p);
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Transform.translate(
                offset: Offset(outDx, 0),
                child: slideOutgoingView,
              ),
              Transform.translate(
                offset: Offset(inDx, 0),
                child: slideIncomingView,
              ),
            ],
          ),
        );
      case PageTurnMode.scroll:
      case PageTurnMode.none:
        return ClipRect(child: bottomView);
    }
  }

  Widget _buildCrossChapterOpaqueCard(AppTokens tokens, String title) {
    return ColoredBox(
      color: tokens.canvasBg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: tokens.inkSecondary,
              fontSize: widget.settings.fontSize + 1,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOpaqueSnapshotView({
    required AppTokens tokens,
    required _CanvasPageSnapshot snapshot,
    required List<_ResolvedHighlightSpan> highlights,
    required bool registerKeys,
  }) {
    final child = snapshot.twoColumns
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _buildColumn(
                  tokens,
                  snapshot.leftPage.paragraphs,
                  highlights: highlights,
                  registerKeys: registerKeys,
                ),
              ),
              const SizedBox(width: 28),
              const SizedBox(
                height: double.infinity,
                child: HairlineDivider(axis: Axis.vertical),
              ),
              const SizedBox(width: 28),
              Expanded(
                child: snapshot.rightPage != null
                    ? _buildColumn(
                        tokens,
                        snapshot.rightPage!.paragraphs,
                        highlights: highlights,
                        registerKeys: registerKeys,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          )
        : _buildColumn(
            tokens,
            snapshot.leftPage.paragraphs,
            highlights: highlights,
            registerKeys: registerKeys,
          );

    return ColoredBox(
      key: ValueKey<String>(snapshot.uniqueKey),
      color: tokens.canvasBg,
      child: SizedBox.expand(
        child: widget.settings.showPageDividers
            ? child
            : _buildPageChrome(tokens, snapshot, child),
      ),
    );
  }

  Widget _buildColumn(
    AppTokens tokens,
    List<TextPageParagraph> paragraphs, {
    required List<_ResolvedHighlightSpan> highlights,
    required bool registerKeys,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: paragraphs
          .map(
            (paragraph) => _buildParagraphItem(
              tokens,
              paragraph,
              highlights: highlights,
              registerKey: registerKeys,
            ),
          )
          .toList(growable: false),
    );
  }

  Widget _buildParagraphItem(
    AppTokens tokens,
    TextPageParagraph paragraph, {
    required List<_ResolvedHighlightSpan> highlights,
    required bool registerKey,
  }) {
    final trimmed = paragraph.text.trim();
    final bottomPadding = paragraph.isHeading
        ? widget.settings.paragraphSpacing + 8.0
        : widget.settings.paragraphSpacing;

    if (trimmed.startsWith('[IMG:') && trimmed.endsWith(']')) {
      final target = trimmed.substring(5, trimmed.length - 1).trim();
      return Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: _buildInlineImage(tokens, target),
      );
    }

    if (paragraph.isHeading) {
      final align = widget.settings.titleAlignment == ReaderTitleAlignment.center
          ? TextAlign.center
          : TextAlign.start;
      return Padding(
        padding: EdgeInsets.only(bottom: bottomPadding),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            paragraph.text,
            textAlign: align,
            style: TextStyle(
              inherit: false,
              color: tokens.inkPrimary,
              fontSize: widget.settings.fontSize + 3.0,
              fontWeight: FontWeight.w600,
              height: 1.4,
              letterSpacing: 0.0,
              wordSpacing: 0.0,
            ),
          ),
        ),
      );
    }

    final baseStyle = TextStyle(
      inherit: false,
      color: tokens.inkPrimary,
      fontSize: widget.settings.fontSize,
      height: widget.settings.lineHeight,
      letterSpacing: 0.0,
      wordSpacing: 0.0,
    );

    GlobalKey? key;
    if (registerKey && paragraph.isSelectableBody) {
      final poolKey = '${widget.chapterIndex}:${paragraph.startOffset}';
      key = _paragraphKeyPool.putIfAbsent(poolKey, GlobalKey.new);
      _activeParagraphs[paragraph.startOffset] = _RenderedParagraphEntry(
        paragraph: paragraph,
        key: key,
      );
    }

    final span = _buildBodyTextSpan(
      tokens: tokens,
      paragraph: paragraph,
      baseStyle: baseStyle,
      highlights: highlights,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: DefaultTextStyle(
        style: baseStyle,
        child: Text.rich(
          span,
          key: key,
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }

  InlineSpan _buildBodyTextSpan({
    required AppTokens tokens,
    required TextPageParagraph paragraph,
    required TextStyle baseStyle,
    required List<_ResolvedHighlightSpan> highlights,
  }) {
    final pStart = paragraph.startOffset;
    final pEnd = paragraph.endOffset;
    if (!paragraph.isSelectableBody) {
      return TextSpan(text: paragraph.text, style: baseStyle);
    }

    final sel = _activeSelection;
    final hasSel = sel != null && sel.endOffset > pStart && sel.startOffset < pEnd;
    final overlappingHighlights = highlights
        .where((h) => h.end > pStart && h.start < pEnd)
        .toList(growable: false);

    final showComments =
        widget.settings.showParagraphComments &&
        paragraph.commentMarkers.isNotEmpty &&
        widget.onTapParagraphComment != null;

    if (!hasSel && overlappingHighlights.isEmpty) {
      if (!showComments) {
        return TextSpan(text: paragraph.text, style: baseStyle);
      }
      return TextSpan(
        style: baseStyle,
        children: <InlineSpan>[
          TextSpan(text: paragraph.text, style: baseStyle),
          ..._buildParagraphCommentSpans(
            tokens: tokens,
            paragraphText: paragraph.text,
            markers: paragraph.commentMarkers,
          ),
        ],
      );
    }

    final cuts = <int>{0, paragraph.text.length};
    if (hasSel) {
      cuts.add((sel.startOffset - pStart).clamp(0, paragraph.text.length));
      cuts.add((sel.endOffset - pStart).clamp(0, paragraph.text.length));
    }
    for (final hl in overlappingHighlights) {
      cuts.add((hl.start - pStart).clamp(0, paragraph.text.length));
      cuts.add((hl.end - pStart).clamp(0, paragraph.text.length));
    }
    final sortedCuts = cuts.toList()..sort();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final children = <TextSpan>[];
    for (var i = 0; i + 1 < sortedCuts.length; i++) {
      final a = sortedCuts[i];
      final b = sortedCuts[i + 1];
      if (b <= a) {
        continue;
      }
      final gStart = pStart + a;
      final gEnd = pStart + b;
      final segText = paragraph.text.substring(a, b);

      final isSelected = hasSel && gStart >= sel.startOffset && gEnd <= sel.endOffset;
      _ResolvedHighlightSpan? topHighlight;
      for (final hl in overlappingHighlights) {
        if (gStart >= hl.start && gEnd <= hl.end) {
          topHighlight = hl;
        }
      }

      TextStyle segStyle = baseStyle;
      if (topHighlight != null) {
        final swatch = tokens.highlightPalette.byIndex(topHighlight.highlight.colorIndex);
        var bg = swatch.fill;
        if (topHighlight.highlight.id == widget.flashingHighlightId &&
            _flashController.isAnimating) {
          final pulse = 0.5 - 0.5 * math.cos(_flashController.value * 4 * math.pi);
          bg = Color.lerp(swatch.fill, swatch.swatch.withValues(alpha: 0.55), pulse) ??
              swatch.fill;
        }
        segStyle = segStyle.copyWith(
          backgroundColor: bg,
          decoration: TextDecoration.underline,
          decorationColor: swatch.underline,
          decorationThickness: 2.0,
        );
      }
      if (isSelected) {
        segStyle = segStyle.copyWith(
          backgroundColor: tokens.accent.withValues(alpha: isDark ? 0.28 : 0.22),
        );
      }
      children.add(TextSpan(text: segText, style: segStyle));
    }

    return TextSpan(
      style: baseStyle,
      children: <InlineSpan>[
        ...children,
        if (showComments)
          ..._buildParagraphCommentSpans(
            tokens: tokens,
            paragraphText: paragraph.text,
            markers: paragraph.commentMarkers,
          ),
      ],
    );
  }

  List<InlineSpan> _buildParagraphCommentSpans({
    required AppTokens tokens,
    required String paragraphText,
    required List<ParagraphCommentMarker> markers,
  }) {
    final handler = widget.onTapParagraphComment;
    if (handler == null || markers.isEmpty) return const <InlineSpan>[];
    final cleanSnippet = paragraphText.trim();
    return <InlineSpan>[
      for (final marker in markers)
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => handler(cleanSnippet, marker),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 5.5,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: tokens.cardSurfaceSubtle.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: tokens.inkMuted.withValues(alpha: 0.55),
                    width: 0.75,
                  ),
                ),
                child: marker.label == '本章说'
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 11,
                            color: tokens.inkSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            marker.label,
                            style: TextStyle(
                              inherit: false,
                              color: tokens.inkSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              height: 1.15,
                            ),
                          ),
                        ],
                      )
                    : Text(
                        marker.label,
                        style: TextStyle(
                          inherit: false,
                          color: tokens.inkSecondary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                        ),
                      ),
              ),
            ),
          ),
        ),
    ];
  }

  Uint8List? _decodeDataImageCached(String url) {
    if (_decodedDataImageCache.containsKey(url)) {
      return _decodedDataImageCache.get(url);
    }
    final decoded = DataImageUri.decodeBase64Bytes(url);
    if (decoded == null || decoded.length <= _maxCachedDataImageBytes) {
      _decodedDataImageCache.put(url, decoded);
    }
    return decoded;
  }

  String? _extractSvgTextCached(String url) {
    if (_svgTextCache.containsKey(url)) {
      return _svgTextCache.get(url);
    }
    final extracted = DataImageUri.extractSvgText(url);
    _svgTextCache.put(url, extracted);
    return extracted;
  }

  bool _fileExistsCached(String path) {
    final cached = _fileExistsCache.get(path);
    if (cached != null) {
      return cached;
    }
    final exists = File(path).existsSync();
    _fileExistsCache.put(path, exists);
    return exists;
  }

  Widget _buildInlineImage(AppTokens tokens, String target) {
    final parsed = MediaStreamTarget.parse(target);
    final resolvedUrl = parsed.url;
    final headers = parsed.headers.isEmpty ? null : parsed.headers;
    final comicMode = widget.scrollParagraphs.isNotEmpty &&
        widget.scrollParagraphs.every((p) => p.isHeading || p.isImageTag);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth =
        comicMode ? (_contentWidth * dpr).round().clamp(1, 4096) : null;
    final cacheHeight =
        comicMode ? null : (220.0 * dpr).round().clamp(1, 2048);

    Widget? imageWidget;
    if (DataImageUri.isDataImage(resolvedUrl)) {
      if (DataImageUri.isSvgDataImage(resolvedUrl)) {
        final extracted = _extractSvgTextCached(resolvedUrl);
        if (extracted != null && extracted.trim().isNotEmpty) {
          return Text(
            extracted,
            style: TextStyle(
              inherit: false,
              color: tokens.inkPrimary,
              fontSize: widget.settings.fontSize,
              height: widget.settings.lineHeight,
            ),
          );
        }
        imageWidget = _imageFallback(tokens, 'SVG 图片暂不支持内联渲染');
      } else {
        final bytes = _decodeDataImageCached(resolvedUrl);
        if (bytes != null && bytes.isNotEmpty) {
          imageWidget = Image.memory(
            bytes,
            fit: comicMode ? BoxFit.fitWidth : BoxFit.contain,
            width: comicMode ? double.infinity : null,
            height: comicMode ? null : 200,
            cacheWidth: cacheWidth,
            cacheHeight: cacheHeight,
            errorBuilder: (_, _, _) => _imageFallback(tokens, '内嵌图片解码失败'),
          );
        } else {
          imageWidget = _imageFallback(tokens, '内嵌图片数据无效');
        }
      }
    } else if (resolvedUrl.startsWith('http://') ||
        resolvedUrl.startsWith('https://')) {
      imageWidget = Image.network(
        resolvedUrl,
        headers: headers,
        fit: comicMode ? BoxFit.fitWidth : BoxFit.contain,
        width: comicMode ? double.infinity : null,
        height: comicMode ? null : 200,
        cacheWidth: cacheWidth,
        cacheHeight: cacheHeight,
        errorBuilder: (_, _, _) => _imageFallback(tokens, '网络图片加载失败'),
      );
    } else if (!resolvedUrl.startsWith('epub://')) {
      if (_fileExistsCached(resolvedUrl)) {
        imageWidget = Image.file(
          File(resolvedUrl),
          fit: comicMode ? BoxFit.fitWidth : BoxFit.contain,
          width: comicMode ? double.infinity : null,
          height: comicMode ? null : 200,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
          errorBuilder: (_, _, _) => _imageFallback(tokens, '本地插图解码失败'),
        );
      }
    }

    if (comicMode && imageWidget != null) {
      return SizedBox(width: double.infinity, child: imageWidget);
    }

    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(maxHeight: 210),
          decoration: BoxDecoration(
            color: tokens.cardSurfaceSubtle,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: tokens.hairlineBorder,
              width: tokens.hairlineWidth,
            ),
          ),
          child: imageWidget ?? _imageFallback(tokens, '插图 ($resolvedUrl)'),
        ),
      ),
    );
  }

  Widget _imageFallback(AppTokens tokens, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.image_outlined, size: 18, color: tokens.inkMuted),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tokens.inkMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth == 0 &&
        widget.onScrollOffsetChanged != null &&
        (notification is ScrollUpdateNotification ||
            notification is ScrollEndNotification)) {
      widget.onScrollOffsetChanged!(notification.metrics.pixels);
    }
    if (_activeSelection == null || _isDraggingHandle) {
      return false;
    }
    if (notification is ScrollStartNotification ||
        notification is ScrollUpdateNotification) {
      if (!_scrollSelectionSyncScheduled) {
        _scrollSelectionSyncScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _scrollSelectionSyncScheduled = false;
          if (!mounted || _activeSelection == null || _isDraggingHandle) {
            return;
          }
          _computeAndEmitSelectionGeometry(isDragging: true);
        });
      }
    } else if (notification is ScrollEndNotification) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _activeSelection == null || _isDraggingHandle) {
          return;
        }
        _computeAndEmitSelectionGeometry(isDragging: false);
      });
    }
    return false;
  }

  Widget _buildScrollBody(
    AppTokens tokens,
    List<_ResolvedHighlightSpan> resolvedHighlights,
  ) {
    final hasPrev = widget.onPreviousChapter != null;
    final hasNext = widget.onNextChapter != null;
    final totalItems =
        (hasPrev ? 1 : 0) + widget.scrollParagraphs.length + (hasNext ? 1 : 0);
    return ColoredBox(
      color: tokens.canvasBg,
      key: _scrollViewportKey,
      child: NotificationListener<ScrollNotification>(
        onNotification: _handleScrollNotification,
        child: ListView.builder(
          controller: _scrollController,
          physics: _isDraggingHandle
              ? const NeverScrollableScrollPhysics()
              : const BouncingScrollPhysics(),
          itemCount: totalItems,
          itemBuilder: (context, rawIndex) {
            var index = rawIndex;
            if (hasPrev) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: MinimalPill(
                      label: '上一章',
                      icon: Icons.arrow_upward_rounded,
                      onTap: widget.onPreviousChapter,
                    ),
                  ),
                );
              }
              index--;
            }
            if (index < widget.scrollParagraphs.length) {
              return _buildParagraphItem(
                tokens,
                widget.scrollParagraphs[index],
                highlights: resolvedHighlights,
                registerKey: true,
              );
            }
            return Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 20),
              child: Center(
                child: MinimalPill(
                  label: '下一章',
                  icon: Icons.arrow_downward_rounded,
                  selected: true,
                  onTap: widget.onNextChapter,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
