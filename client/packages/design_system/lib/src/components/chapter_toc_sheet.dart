import 'dart:async';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/capsule_tab_bar.dart';
import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/components/toc/toc_annotation_lists.dart';
import 'package:design_system/src/components/toc/toc_drawer_shell.dart';
import 'package:design_system/src/components/toc/toc_fast_scrubber.dart';
import 'package:design_system/src/components/toc/toc_header_controls.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the reader directory, bookmarks, and notes sheet.
///
/// Uses a bottom floating sheet on compact phones and a right-edge frosted
/// drawer on tablets/desktops (`width >= 600dp`).
Future<void> showReaderTocSheet({
  required BuildContext context,
  required List<BookChapter> chapters,
  required int currentChapterIndex,
  required List<Bookmark> bookmarks,
  required List<ReadingHighlight> highlights,
  required ValueChanged<int> onSelectChapter,
  required ValueChanged<Bookmark> onSelectBookmark,
  required ValueChanged<String> onDeleteBookmark,
  required ValueChanged<ReadingHighlight> onSelectHighlight,
  required Future<void> Function(ReadingHighlight highlight) onEditHighlight,
  required ValueChanged<String> onDeleteHighlight,
}) => showTocAdaptiveSheet<void>(
  context: context,
  builder: (_) => _TocSheetBody(
    chapters: chapters,
    currentChapterIndex: currentChapterIndex,
    showAnnotations: true,
    bookmarks: bookmarks,
    highlights: highlights,
    onSelectChapter: (chapter) => onSelectChapter(chapter.index),
    onSelectBookmark: onSelectBookmark,
    onDeleteBookmark: onDeleteBookmark,
    onSelectHighlight: onSelectHighlight,
    onEditHighlight: onEditHighlight,
    onDeleteHighlight: onDeleteHighlight,
  ),
);

/// Opens the shared directory, bookmarks, and notes sheet from book details.
Future<void> showChapterTocSheet({
  required BuildContext context,
  required List<BookChapter> chapters,
  required int? currentChapterIndex,
  ValueChanged<BookChapter>? onSelectChapter,
  String Function(BookChapter chapter)? chapterTitle,
  String emptyMessage = '暂无章节目录',
  String emptyBookmarkMessage = '暂无书签，在阅读时添加的书签会显示在这里',
  String emptyHighlightMessage = '暂无划线与笔记，在阅读时长按正文即可添加',
  List<Bookmark> bookmarks = const [],
  List<ReadingHighlight> highlights = const [],
  ValueChanged<Bookmark>? onSelectBookmark,
  ValueChanged<String>? onDeleteBookmark,
  ValueChanged<ReadingHighlight>? onSelectHighlight,
  Future<void> Function(ReadingHighlight highlight)? onEditHighlight,
  ValueChanged<String>? onDeleteHighlight,
}) => showTocAdaptiveSheet<void>(
  context: context,
  builder: (_) => _TocSheetBody(
    chapters: chapters,
    currentChapterIndex: currentChapterIndex,
    onSelectChapter: onSelectChapter,
    chapterTitle: chapterTitle,
    emptyMessage: emptyMessage,
    emptyBookmarkMessage: emptyBookmarkMessage,
    emptyHighlightMessage: emptyHighlightMessage,
    showAnnotations: true,
    bookmarks: bookmarks,
    highlights: highlights,
    onSelectBookmark: onSelectBookmark,
    onDeleteBookmark: onDeleteBookmark,
    onSelectHighlight: onSelectHighlight,
    onEditHighlight: onEditHighlight,
    onDeleteHighlight: onDeleteHighlight,
  ),
);

class _TocSheetBody extends StatefulWidget {
  const _TocSheetBody({
    required this.chapters,
    required this.currentChapterIndex,
    this.showAnnotations = false,
    this.bookmarks = const [],
    this.highlights = const [],
    this.onSelectChapter,
    this.onSelectBookmark,
    this.onDeleteBookmark,
    this.onSelectHighlight,
    this.onEditHighlight,
    this.onDeleteHighlight,
    this.chapterTitle,
    this.emptyMessage = '暂无章节目录',
    this.emptyBookmarkMessage = '暂无书签，可在右上角「更多」中添加书签',
    this.emptyHighlightMessage = '暂无划线与笔记，长按正文选择文字即可添加',
  });

  final List<BookChapter> chapters;
  final int? currentChapterIndex;
  final bool showAnnotations;
  final List<Bookmark> bookmarks;
  final List<ReadingHighlight> highlights;
  final ValueChanged<BookChapter>? onSelectChapter;
  final ValueChanged<Bookmark>? onSelectBookmark;
  final ValueChanged<String>? onDeleteBookmark;
  final ValueChanged<ReadingHighlight>? onSelectHighlight;
  final Future<void> Function(ReadingHighlight highlight)? onEditHighlight;
  final ValueChanged<String>? onDeleteHighlight;
  final String Function(BookChapter chapter)? chapterTitle;
  final String emptyMessage;
  final String emptyBookmarkMessage;
  final String emptyHighlightMessage;

  @override
  State<_TocSheetBody> createState() => _TocSheetBodyState();
}

class _TocSheetBodyState extends State<_TocSheetBody> {
  static const double _tocRowMinHeight = 46.0;
  static const double _tocTitleFontSize = 13.5;
  static const double _tocTitleLineHeight = 1.45;
  static const double _tocVerticalPadding = 13.0;

  int _activeTab = 0; // 0: 目录, 1: 书签, 2: 笔记
  bool _tocDesc = false; // 默认正序
  bool _bookmarkDesc = true; // 默认倒序
  bool _highlightDesc = true; // 默认倒序

  bool _searchOpen = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final PageController _pageController = PageController();

  late final ScrollController _tocScrollController;
  bool _controllerReady = false;
  int _currentListIndex = -1;
  double _currentListHeight = 380.0;

  late List<Bookmark> _localBookmarks;
  late List<ReadingHighlight> _localHighlights;
  final Set<String> _pendingBookmarkDeletes = <String>{};
  final Set<String> _pendingHighlightDeletes = <String>{};

  @override
  void initState() {
    super.initState();
    _updateCurrentListIndex();
    _localBookmarks = List<Bookmark>.from(widget.bookmarks);
    _localHighlights = List<ReadingHighlight>.from(widget.highlights);
  }

  void _updateCurrentListIndex() {
    final current = widget.currentChapterIndex;
    _currentListIndex = current == null
        ? -1
        : widget.chapters.indexWhere((chapter) => chapter.index == current);
  }

  @override
  void didUpdateWidget(covariant _TocSheetBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.chapters, widget.chapters) ||
        oldWidget.currentChapterIndex != widget.currentChapterIndex) {
      _updateCurrentListIndex();
    }
    if (!identical(oldWidget.bookmarks, widget.bookmarks)) {
      _localBookmarks = widget.bookmarks
          .where((bm) => !_pendingBookmarkDeletes.contains(bm.id))
          .toList();
    }
    if (!identical(oldWidget.highlights, widget.highlights)) {
      _localHighlights = widget.highlights
          .where((hl) => !_pendingHighlightDeletes.contains(hl.id))
          .toList();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _currentListHeight = resolveTocListHeight(context);
    if (_controllerReady) return;
    _controllerReady = true;
    final (_, _, extent) = _tocMetrics(context);
    _tocScrollController = ScrollController(
      initialScrollOffset: _currentListIndex < 0
          ? 0
          : _centeredOffset(_currentListIndex, extent, _currentListHeight),
    );
  }

  static (double, double, double) _tocMetrics(BuildContext context) {
    final style = AppComponentStyle.of(context);
    final fontSize = MediaQuery.textScalerOf(context).scale(_tocTitleFontSize);
    final rowHeight = math.max(
      _tocRowMinHeight,
      (fontSize * _tocTitleLineHeight).ceilToDouble() + _tocVerticalPadding * 2,
    );
    final divider = style.ruled
        ? context.tokens.hairlineWidth
        : style.optionGap / 2;
    return (rowHeight, divider, rowHeight + divider);
  }

  static double _centeredOffset(int index, double extent, double viewport) =>
      math.max(0.0, index * extent - math.max(0.0, (viewport - extent) / 2));

  @override
  void dispose() {
    // Commit any deletions whose undo snackbars were still active on close.
    for (final id in _pendingBookmarkDeletes) {
      widget.onDeleteBookmark?.call(id);
    }
    for (final id in _pendingHighlightDeletes) {
      widget.onDeleteHighlight?.call(id);
    }
    _pendingBookmarkDeletes.clear();
    _pendingHighlightDeletes.clear();
    _searchController.dispose();
    _pageController.dispose();
    _tocScrollController.dispose();
    super.dispose();
  }

  String _titleFor(BookChapter chapter) =>
      widget.chapterTitle?.call(chapter) ?? chapter.title;

  void _selectTab(int index) {
    if (_activeTab == index) return;
    setState(() => _activeTab = index);
    if (!_pageController.hasClients) return;
    if (AppMotion.reduced(context)) {
      _pageController.jumpToPage(index);
    } else {
      unawaited(
        _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 220),
          curve: AppMotion.settle,
        ),
      );
    }
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  void _jumpToVisualIndex(int visualIndex, double extent) {
    if (!_tocScrollController.hasClients) return;
    final position = _tocScrollController.position;
    final target = _centeredOffset(
      visualIndex,
      extent,
      position.viewportDimension,
    ).clamp(0.0, position.maxScrollExtent);
    _tocScrollController.jumpTo(target);
  }

  void _locateCurrentChapter(
    List<int> visibleChapterIndices,
    double extent,
  ) {
    if (!_tocScrollController.hasClients || _currentListIndex < 0) return;
    final visualIndex = visibleChapterIndices.indexOf(_currentListIndex);
    if (visualIndex < 0) return;
    final position = _tocScrollController.position;
    final viewportHeight = position.viewportDimension;
    final targetOffset = _centeredOffset(
      visualIndex,
      extent,
      viewportHeight,
    ).clamp(0.0, position.maxScrollExtent);
    if (AppMotion.reduced(context) ||
        (targetOffset - position.pixels).abs() > viewportHeight * 3) {
      _tocScrollController.jumpTo(targetOffset);
      return;
    }
    unawaited(
      _tocScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _deleteBookmarkWithUndo(Bookmark bm) {
    final originalIndex = _localBookmarks.indexWhere((e) => e.id == bm.id);
    if (originalIndex < 0) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _pendingBookmarkDeletes.add(bm.id);
      _localBookmarks = _localBookmarks
          .where((item) => item.id != bm.id)
          .toList(growable: false);
    });
    if (messenger == null) {
      _pendingBookmarkDeletes.remove(bm.id);
      widget.onDeleteBookmark?.call(bm.id);
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: const Text('已删除书签'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () {
              if (!_pendingBookmarkDeletes.remove(bm.id)) return;
              if (!mounted) return;
              setState(() {
                final insertAt = originalIndex.clamp(0, _localBookmarks.length);
                _localBookmarks = <Bookmark>[
                  ..._localBookmarks.sublist(0, insertAt),
                  bm,
                  ..._localBookmarks.sublist(insertAt),
                ];
              });
            },
          ),
        ),
      ).closed.then((reason) {
        if (reason != SnackBarClosedReason.action &&
            _pendingBookmarkDeletes.remove(bm.id)) {
          widget.onDeleteBookmark?.call(bm.id);
        }
      });
  }

  void _deleteHighlightWithUndo(ReadingHighlight hl) {
    final originalIndex = _localHighlights.indexWhere((e) => e.id == hl.id);
    if (originalIndex < 0) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _pendingHighlightDeletes.add(hl.id);
      _localHighlights = _localHighlights
          .where((item) => item.id != hl.id)
          .toList(growable: false);
    });
    if (messenger == null) {
      _pendingHighlightDeletes.remove(hl.id);
      widget.onDeleteHighlight?.call(hl.id);
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: const Text('已删除笔记'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () {
              if (!_pendingHighlightDeletes.remove(hl.id)) return;
              if (!mounted) return;
              setState(() {
                final insertAt = originalIndex.clamp(
                  0,
                  _localHighlights.length,
                );
                _localHighlights = <ReadingHighlight>[
                  ..._localHighlights.sublist(0, insertAt),
                  hl,
                  ..._localHighlights.sublist(insertAt),
                ];
              });
            },
          ),
        ),
      ).closed.then((reason) {
        if (reason != SnackBarClosedReason.action &&
            _pendingHighlightDeletes.remove(hl.id)) {
          widget.onDeleteHighlight?.call(hl.id);
        }
      });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final wide = isTocWideLayout(context);
    final query = _searchQuery.trim().toLowerCase();
    final isDesc = switch (_activeTab) {
      0 => _tocDesc,
      1 => _bookmarkDesc,
      _ => _highlightDesc,
    };

    final (rowHeight, dividerHeight, chapterExtent) = _tocMetrics(context);

    // Build visible chapter indices preserving original positions & sort order.
    final visibleChapterIndices = <int>[];
    if (_tocDesc) {
      for (var i = widget.chapters.length - 1; i >= 0; i--) {
        if (query.isEmpty ||
            _titleFor(widget.chapters[i]).toLowerCase().contains(query)) {
          visibleChapterIndices.add(i);
        }
      }
    } else {
      for (var i = 0; i < widget.chapters.length; i++) {
        if (query.isEmpty ||
            _titleFor(widget.chapters[i]).toLowerCase().contains(query)) {
          visibleChapterIndices.add(i);
        }
      }
    }

    final orderedBookmarks = _localBookmarks
        .where(
          (bm) =>
              query.isEmpty ||
              bm.chapterTitle.toLowerCase().contains(query) ||
              bm.excerpt.toLowerCase().contains(query),
        )
        .toList()
      ..sort(
        (a, b) => _bookmarkDesc
            ? b.createdAtEpochMs.compareTo(a.createdAtEpochMs)
            : a.createdAtEpochMs.compareTo(b.createdAtEpochMs),
      );

    final orderedHighlights = _localHighlights
        .where(
          (hl) =>
              query.isEmpty ||
              hl.chapterTitle.toLowerCase().contains(query) ||
              hl.selectedText.toLowerCase().contains(query) ||
              hl.note.toLowerCase().contains(query),
        )
        .toList()
      ..sort(
        (a, b) => _highlightDesc
            ? b.createdAtEpochMs.compareTo(a.createdAtEpochMs)
            : a.createdAtEpochMs.compareTo(b.createdAtEpochMs),
      );

    final summaryText = switch (_activeTab) {
      0 =>
        query.isNotEmpty
            ? '找到 ${visibleChapterIndices.length} / ${widget.chapters.length} 章'
            : (widget.chapters.isEmpty || _currentListIndex < 0
                  ? '共 ${widget.chapters.length} 章'
                  : '共 ${widget.chapters.length} 章 · 当前第 ${_currentListIndex + 1} 章'),
      1 =>
        query.isNotEmpty
            ? '找到 ${orderedBookmarks.length} 条书签'
            : '共 ${_localBookmarks.length} 条书签',
      _ =>
        query.isNotEmpty
            ? '找到 ${orderedHighlights.length} 条笔记'
            : '共 ${_localHighlights.length} 条划线与笔记',
    };

    final readingProgress =
        (widget.chapters.isEmpty || _currentListIndex < 0)
        ? 0.0
        : ((_currentListIndex + 1) / widget.chapters.length).clamp(0.0, 1.0);

    final searchHint = switch (_activeTab) {
      0 => '搜索章节标题…',
      1 => '搜索书签章节或摘录…',
      _ => '搜索划线原文或笔记…',
    };

    final chapterListView = visibleChapterIndices.isEmpty
        ? TocEmptyState(
            icon: query.isNotEmpty
                ? Icons.search_off_rounded
                : Icons.format_list_bulleted_rounded,
            message: query.isNotEmpty ? '没有匹配的章节' : widget.emptyMessage,
          )
        : Stack(
            children: <Widget>[
              ListView.builder(
                controller: _tocScrollController,
                padding: EdgeInsets.only(
                  right: visibleChapterIndices.length > 24 ? 14 : 0,
                ),
                itemExtent: chapterExtent,
                itemCount: visibleChapterIndices.length,
                itemBuilder: (itemCtx, idx) {
                  final originalIdx = visibleChapterIndices[idx];
                  final ch = widget.chapters[originalIdx];
                  final active = originalIdx == _currentListIndex;
                  final isRead =
                      _currentListIndex >= 0 && originalIdx < _currentListIndex;
                  return Column(
                    children: [
                      Expanded(
                        child: _TocChapterRow(
                          title: _titleFor(ch),
                          active: active,
                          isRead: isRead,
                          minHeight: rowHeight,
                          onTap: widget.onSelectChapter == null
                              ? null
                              : () {
                                  Navigator.of(context).pop();
                                  widget.onSelectChapter!(ch);
                                },
                        ),
                      ),
                      if (idx + 1 < visibleChapterIndices.length)
                        const HairlineDivider()
                      else
                        SizedBox(height: dividerHeight),
                    ],
                  );
                },
              ),
              if (visibleChapterIndices.length > 24)
                Positioned(
                  top: 6,
                  bottom: 6,
                  left: 0,
                  right: 0,
                  child: TocFastScrubber(
                    controller: _tocScrollController,
                    itemCount: visibleChapterIndices.length,
                    reversed: _tocDesc,
                    titleBuilder: (dataIndex) {
                      final safeIdx = dataIndex.clamp(
                        0,
                        visibleChapterIndices.length - 1,
                      );
                      final originalIdx = _tocDesc
                          ? visibleChapterIndices[visibleChapterIndices.length -
                                1 -
                                safeIdx]
                          : visibleChapterIndices[safeIdx];
                      return _titleFor(widget.chapters[originalIdx]);
                    },
                    onJumpToVisualIndex: (visualIdx) =>
                        _jumpToVisualIndex(visualIdx, chapterExtent),
                  ),
                ),
            ],
          );

    final listArea = widget.showAnnotations
        ? PageView(
            controller: _pageController,
            onPageChanged: (index) {
              if (index != _activeTab) {
                setState(() => _activeTab = index);
              }
            },
            children: <Widget>[
              chapterListView,
              TocBookmarkList(
                bookmarks: orderedBookmarks,
                emptyMessage: query.isNotEmpty
                    ? '没有匹配的书签'
                    : widget.emptyBookmarkMessage,
                onSelectBookmark: widget.onSelectBookmark,
                onDeleteBookmark: _deleteBookmarkWithUndo,
              ),
              TocHighlightList(
                highlights: orderedHighlights,
                emptyMessage: query.isNotEmpty
                    ? '没有匹配的划线与笔记'
                    : widget.emptyHighlightMessage,
                onSelectHighlight: widget.onSelectHighlight,
                onEditHighlight: widget.onEditHighlight,
                onDeleteHighlight: _deleteHighlightWithUndo,
              ),
            ],
          )
        : chapterListView;

    return LayoutBuilder(
      builder: (context, constraints) {
        final expandList = wide && constraints.hasBoundedHeight;
        return Column(
          mainAxisSize: expandList ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
          padding: const EdgeInsets.only(left: 14, right: 10),
          child: SizedBox(
            height: 44,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: CapsuleTabBar(
                    indicatorAlignKey: const ValueKey<String>(
                      'toc-tab-indicator-align',
                    ),
                    selectedIndex: widget.showAnnotations ? _activeTab : 0,
                    onSelect: _selectTab,
                    items: <CapsuleTabItem>[
                      CapsuleTabItem(
                        label: '目录',
                        count: '${widget.chapters.length}',
                      ),
                      if (widget.showAnnotations) ...<CapsuleTabItem>[
                        CapsuleTabItem(
                          label: '书签',
                          count: '${_localBookmarks.length}',
                        ),
                        CapsuleTabItem(
                          label: '笔记',
                          count: '${_localHighlights.length}',
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Semantics(
                  label: '关闭',
                  button: true,
                  child: Tooltip(
                    message: '关闭',
                    child: Material(
                      color: Colors.transparent,
                      child: AppPressInkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(10),
                        splashColor: tokens.accentSoft,
                        highlightColor: tokens.accentSoft.withValues(
                          alpha: 0.45,
                        ),
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: Center(
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: tokens.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 2),
        // Lightweight transparent subbar (no heavy grey block).
        SizedBox(
          height: 34,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    summaryText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.inkMuted,
                      fontSize: 11.5,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: _searchOpen ? '收起搜索' : '搜索',
                  child: AppPressInkWell(
                    onTap: _toggleSearch,
                    borderRadius: BorderRadius.circular(7),
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: Icon(
                        Icons.search_rounded,
                        size: 15,
                        color: _searchOpen
                            ? tokens.accent
                            : tokens.inkSecondary,
                      ),
                    ),
                  ),
                ),
                if (_activeTab == 0 &&
                    widget.chapters.isNotEmpty &&
                    widget.currentChapterIndex != null) ...<Widget>[
                  const SizedBox(width: 2),
                  TocSubbarAction(
                    icon: Icons.my_location_rounded,
                    label: '定位',
                    onTap: () => _locateCurrentChapter(
                      visibleChapterIndices,
                      chapterExtent,
                    ),
                  ),
                ],
                if (_activeTab == 2 && _localHighlights.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 2),
                  TocSubbarAction(
                    icon: Icons.copy_all_rounded,
                    label: '导出',
                    onTap: () async {
                      final buf = StringBuffer('# 划线与笔记\n\n');
                      for (final hl in orderedHighlights) {
                        buf.writeln('## ${hl.chapterTitle}');
                        buf.writeln('> ${hl.selectedText}');
                        if (hl.note.trim().isNotEmpty) {
                          buf.writeln();
                          buf.writeln(hl.note.trim());
                        }
                        buf.writeln();
                      }
                      await Clipboard.setData(
                        ClipboardData(text: buf.toString()),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.maybeOf(context)
                          ?..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text('已复制 Markdown 划线与笔记到剪贴板'),
                            ),
                          );
                      }
                    },
                  ),
                ],
                const SizedBox(width: 2),
                TocSubbarAction(
                  icon: Icons.swap_vert_rounded,
                  label: isDesc ? '倒序' : '正序',
                  onTap: () {
                    setState(() {
                      if (_activeTab == 0) {
                        _tocDesc = !_tocDesc;
                      } else if (_activeTab == 1) {
                        _bookmarkDesc = !_bookmarkDesc;
                      } else {
                        _highlightDesc = !_highlightDesc;
                      }
                    });
                  },
                ),
              ],
            ),
          ),
        ),
        TocReadingProgressBar(progress: readingProgress),
        TocCollapsibleSearchBar(
          visible: _searchOpen,
          controller: _searchController,
          hintText: searchHint,
          onChanged: (value) => setState(() => _searchQuery = value),
          onClear: () {
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
        ),
        if (expandList)
          Expanded(child: listArea)
        else
          SizedBox(height: _currentListHeight, child: listArea),
          ],
        );
      },
    );
  }
}

class _TocChapterRow extends StatelessWidget {
  const _TocChapterRow({
    required this.title,
    required this.active,
    required this.isRead,
    required this.minHeight,
    required this.onTap,
  });

  final String title;
  final bool active;
  final bool isRead;
  final double minHeight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textColor = active
        ? tokens.accent
        : (isRead ? tokens.inkSecondary : tokens.inkPrimary);
    return Material(
      color: active ? tokens.accentSoft : Colors.transparent,
      child: AppPressInkWell(
        onTap: onTap,
        splashColor: tokens.accentSoft,
        highlightColor: tokens.accentSoft.withValues(alpha: 0.45),
        hoverColor: active ? tokens.accentSoft : tokens.cardSurfaceSubtle,
        child: Stack(
          children: <Widget>[
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 13,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 13.5,
                          height: 1.45,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (active) ...<Widget>[
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '当前',
                          style: TextStyle(
                            color: tokens.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (active)
              Positioned(
                key: const ValueKey<String>('toc-current-chapter-indicator'),
                left: 0,
                top: 10,
                bottom: 10,
                child: Container(
                  width: 3,
                  decoration: BoxDecoration(
                    color: tokens.accent,
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(3),
                      bottomRight: Radius.circular(3),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
