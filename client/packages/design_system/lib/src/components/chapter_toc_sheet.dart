import 'dart:async';
import 'dart:math' as math;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/capsule_tab_bar.dart';
import 'package:design_system/src/components/floating_card.dart';
import 'package:design_system/src/components/floating_sheet.dart';
import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

String _formatShortTime(int epochMs) {
  if (epochMs <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$m-$d $hh:$mm';
}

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
}) {
  return _showTocSheet(
    context,
    (_) => _TocSheetBody(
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
}

/// Opens the shared directory, bookmarks, and notes sheet from book details.
Future<void> showChapterTocSheet({
  required BuildContext context,
  required List<BookChapter> chapters,
  required int? currentChapterIndex,
  ValueChanged<BookChapter>? onSelectChapter,
  String Function(BookChapter chapter)? chapterTitle,
  String emptyMessage = '暂无章节目录',
  List<Bookmark> bookmarks = const [],
  List<ReadingHighlight> highlights = const [],
  ValueChanged<Bookmark>? onSelectBookmark,
  ValueChanged<String>? onDeleteBookmark,
  ValueChanged<ReadingHighlight>? onSelectHighlight,
  Future<void> Function(ReadingHighlight highlight)? onEditHighlight,
  ValueChanged<String>? onDeleteHighlight,
}) => _showTocSheet(
  context,
  (_) => _TocSheetBody(
    chapters: chapters,
    currentChapterIndex: currentChapterIndex,
    onSelectChapter: onSelectChapter,
    chapterTitle: chapterTitle,
    emptyMessage: emptyMessage,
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

Future<void> _showTocSheet(BuildContext context, WidgetBuilder builder) =>
    showFloatingSheet<void>(
      context: context,
      contentPadding: const EdgeInsets.only(top: 2, bottom: 14),
      builder: builder,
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

  @override
  State<_TocSheetBody> createState() => _TocSheetBodyState();
}

class _TocSheetBodyState extends State<_TocSheetBody> {
  static const double _tocListHeight = 368.0;
  static const double _tocRowMinHeight = 46.0;
  static const double _tocTitleFontSize = 13.5;
  static const double _tocTitleLineHeight = 1.45;
  static const double _tocVerticalPadding = 13.0;

  int _activeTab = 0; // 0: 目录, 1: 书签, 2: 笔记
  bool _tocDesc = false; // 默认正序
  bool _bookmarkDesc = true; // 默认倒序
  bool _highlightDesc = true; // 默认倒序

  late final ScrollController _tocScrollController;
  bool _controllerReady = false;
  int _currentListIndex = -1;
  late List<Bookmark> _localBookmarks;
  late List<ReadingHighlight> _localHighlights;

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
      _localBookmarks
        ..clear()
        ..addAll(widget.bookmarks);
    }
    if (!identical(oldWidget.highlights, widget.highlights)) {
      _localHighlights
        ..clear()
        ..addAll(widget.highlights);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controllerReady) return;
    _controllerReady = true;
    final (_, _, extent) = _tocMetrics(context);
    _tocScrollController = ScrollController(
      initialScrollOffset: _currentListIndex < 0
          ? 0
          : _centeredOffset(_currentListIndex, extent, _tocListHeight),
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
    _tocScrollController.dispose();
    super.dispose();
  }

  void _locateCurrentChapter(double extent) {
    if (!_tocScrollController.hasClients || _currentListIndex < 0) return;
    final visualIndex = _tocDesc
        ? widget.chapters.length - 1 - _currentListIndex
        : _currentListIndex;
    final position = _tocScrollController.position;
    final viewportHeight = position.viewportDimension;
    final targetOffset = _centeredOffset(
      visualIndex,
      extent,
      viewportHeight,
    ).clamp(0.0, position.maxScrollExtent);
    // Do not draw intermediate rows across thousands of chapters.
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDesc = switch (_activeTab) {
      0 => _tocDesc,
      1 => _bookmarkDesc,
      _ => _highlightDesc,
    };
    final summaryText = switch (_activeTab) {
      0 =>
        widget.chapters.isEmpty || _currentListIndex < 0
            ? '共 ${widget.chapters.length} 章'
            : '共 ${widget.chapters.length} 章 · 当前第 ${_currentListIndex + 1} 章',
      1 => '共 ${_localBookmarks.length} 条书签',
      _ => '共 ${_localHighlights.length} 条划线与笔记',
    };

    final (rowHeight, dividerHeight, chapterExtent) = _tocMetrics(context);
    final orderedBookmarks = List<Bookmark>.from(_localBookmarks)
      ..sort(
        (a, b) => _bookmarkDesc
            ? b.createdAtEpochMs.compareTo(a.createdAtEpochMs)
            : a.createdAtEpochMs.compareTo(b.createdAtEpochMs),
      );
    final orderedHighlights = List<ReadingHighlight>.from(_localHighlights)
      ..sort(
        (a, b) => _highlightDesc
            ? b.createdAtEpochMs.compareTo(a.createdAtEpochMs)
            : a.createdAtEpochMs.compareTo(b.createdAtEpochMs),
      );

    return Column(
      mainAxisSize: MainAxisSize.min,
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
                    onSelect: (index) => setState(() => _activeTab = index),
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
        const HairlineDivider(),
        Material(
          color: tokens.cardSurfaceSubtle,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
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
                      const SizedBox(width: 8),
                      if (_activeTab == 0 &&
                          widget.chapters.isNotEmpty &&
                          widget.currentChapterIndex != null) ...<Widget>[
                        _TocSubbarAction(
                          icon: Icons.my_location_rounded,
                          label: '定位',
                          onTap: () => _locateCurrentChapter(chapterExtent),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: SizedBox(
                            width: tokens.hairlineWidth,
                            height: 12,
                            child: ColoredBox(color: tokens.hairlineBorder),
                          ),
                        ),
                      ],
                      if (_activeTab == 2 && _localHighlights.isNotEmpty) ...<Widget>[
                        _TocSubbarAction(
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
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    content: Text('已复制 Markdown 划线与笔记到剪贴板'),
                                  ),
                                );
                            }
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: SizedBox(
                            width: tokens.hairlineWidth,
                            height: 12,
                            child: ColoredBox(color: tokens.hairlineBorder),
                          ),
                        ),
                      ],
                      _TocSubbarAction(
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
              const HairlineDivider(),
            ],
          ),
        ),
        SizedBox(
          height: _tocListHeight,
          child: switch (_activeTab) {
            0 =>
              widget.chapters.isEmpty
                  ? _EmptySheetState(
                      icon: Icons.format_list_bulleted_rounded,
                      message: widget.emptyMessage,
                    )
                  : ListView.builder(
                      controller: _tocScrollController,
                      padding: EdgeInsets.zero,
                      itemExtent: chapterExtent,
                      itemCount: widget.chapters.length,
                      itemBuilder: (itemCtx, idx) {
                        final index = _tocDesc
                            ? widget.chapters.length - 1 - idx
                            : idx;
                        final ch = widget.chapters[index];
                        final active = index == _currentListIndex;
                        return Column(
                          children: [
                            Expanded(
                              child: _TocChapterRow(
                                title:
                                    widget.chapterTitle?.call(ch) ?? ch.title,
                                active: active,
                                minHeight: rowHeight,
                                onTap: widget.onSelectChapter == null
                                    ? null
                                    : () {
                                        Navigator.of(context).pop();
                                        widget.onSelectChapter!(ch);
                                      },
                              ),
                            ),
                            if (idx + 1 < widget.chapters.length)
                              const HairlineDivider()
                            else
                              SizedBox(height: dividerHeight),
                          ],
                        );
                      },
                    ),
            1 =>
              orderedBookmarks.isEmpty
                  ? const _EmptySheetState(
                      icon: Icons.bookmark_border_rounded,
                      message: '暂无书签，可在右上角「更多」中添加书签',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: orderedBookmarks.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (itemCtx, idx) {
                        final bm = orderedBookmarks[idx];
                        return FloatingCard(
                          elevated: false,
                          backgroundColor: tokens.cardSurfaceSubtle,
                          borderRadius: 13,
                          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                          onTap: widget.onSelectBookmark == null
                              ? null
                              : () {
                                  Navigator.of(context).pop();
                                  widget.onSelectBookmark?.call(bm);
                                },
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      bm.chapterTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      bm.excerpt,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                    if (bm.createdAtEpochMs > 0) ...<Widget>[
                                      const SizedBox(height: 3),
                                      Text(
                                        _formatShortTime(bm.createdAtEpochMs),
                                        style: TextStyle(
                                          color: tokens.inkMuted,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: '删除书签',
                                onPressed: () {
                                  widget.onDeleteBookmark?.call(bm.id);
                                  setState(() {
                                    _localBookmarks = _localBookmarks
                                        .where((item) => item.id != bm.id)
                                        .toList(growable: false);
                                  });
                                },
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: tokens.inkMuted,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            _ =>
              orderedHighlights.isEmpty
                  ? const _EmptySheetState(
                      icon: Icons.edit_note_rounded,
                      message: '暂无划线与笔记，长按正文选择文字即可添加',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: orderedHighlights.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (itemCtx, idx) {
                        final hl = orderedHighlights[idx];
                        final swatch = tokens.highlightPalette.byIndex(
                          hl.colorIndex,
                        );
                        return FloatingCard(
                          elevated: false,
                          backgroundColor: tokens.cardSurfaceSubtle,
                          borderRadius: 13,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          onTap: widget.onSelectHighlight == null
                              ? null
                              : () {
                                  Navigator.of(context).pop();
                                  widget.onSelectHighlight?.call(hl);
                                },
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Container(
                                  width: 3.5,
                                  decoration: BoxDecoration(
                                    color: swatch.underline,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        hl.selectedText
                                            .replaceAll('\u3000', '')
                                            .trim(),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: tokens.inkPrimary,
                                          fontSize: 12.5,
                                          height: 1.45,
                                        ),
                                      ),
                                      if (hl.hasNote) ...<Widget>[
                                        const SizedBox(height: 6),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tokens.cardSurface,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: tokens.hairlineBorder,
                                              width: tokens.hairlineWidth,
                                            ),
                                          ),
                                          child: Text(
                                            hl.note.trim(),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: tokens.inkSecondary,
                                              fontSize: 12,
                                              height: 1.35,
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 6),
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Text(
                                              '${hl.chapterTitle}${hl.createdAtEpochMs > 0 ? ' · ${_formatShortTime(hl.createdAtEpochMs)}' : ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: tokens.inkMuted,
                                                fontSize: 10.5,
                                              ),
                                            ),
                                          ),
                                          AppPressInkWell(
                                            onTap: () {
                                              Navigator.of(context).pop();
                                              unawaited(
                                                widget.onEditHighlight?.call(
                                                  hl,
                                                ),
                                              );
                                            },
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              child: Text(
                                                '编辑',
                                                style: TextStyle(
                                                  color: tokens.accent,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ),
                                          AppPressInkWell(
                                            onTap: () {
                                              widget.onDeleteHighlight?.call(
                                                hl.id,
                                              );
                                              setState(() {
                                                _localHighlights =
                                                    _localHighlights
                                                        .where(
                                                          (item) =>
                                                              item.id != hl.id,
                                                        )
                                                        .toList(
                                                          growable: false,
                                                        );
                                              });
                                            },
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              child: Text(
                                                '删除',
                                                style: TextStyle(
                                                  color: tokens.inkMuted,
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
          },
        ),
      ],
    );
  }
}

class _TocSubbarAction extends StatelessWidget {
  const _TocSubbarAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AppPressInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      splashColor: tokens.accentSoft,
      highlightColor: tokens.accentSoft,
      hoverColor: tokens.accentSoft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: tokens.inkSecondary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: tokens.inkSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TocChapterRow extends StatelessWidget {
  const _TocChapterRow({
    required this.title,
    required this.active,
    required this.minHeight,
    required this.onTap,
  });

  final String title;
  final bool active;
  final double minHeight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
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
                          color: active ? tokens.accent : tokens.inkPrimary,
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
                      Text(
                        '当前',
                        style: TextStyle(
                          color: tokens.accent,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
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

class _EmptySheetState extends StatelessWidget {
  const _EmptySheetState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 28, color: tokens.inkMuted),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}
