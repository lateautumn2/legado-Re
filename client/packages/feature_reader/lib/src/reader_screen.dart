import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reader_engine/reader_engine.dart';

typedef ReaderProgressCallback = void Function({
  required int chapterIndex,
  required String chapterTitle,
  required int pageIndex,
  required double progress,
});

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.book,
    required this.chapters,
    required this.loadChapterContent,
    required this.readerSettings,
    required this.themePreset,
    required this.onUpdateReaderSettings,
    required this.onSelectThemePreset,
    this.bookmarks = const <Bookmark>[],
    this.onAddBookmark,
    this.onRemoveBookmark,
    this.onProgressChanged,
    this.aiSheetBuilder,
    this.ttsOverlayBuilder,
  });

  final Book book;
  final List<BookChapter> chapters;
  final Future<String> Function(BookChapter chapter) loadChapterContent;
  final ReaderSettings readerSettings;
  final ThemePreset themePreset;
  final ValueChanged<ReaderSettings> onUpdateReaderSettings;
  final ValueChanged<ThemePreset> onSelectThemePreset;
  final List<Bookmark> bookmarks;
  final ValueChanged<Bookmark>? onAddBookmark;
  final ValueChanged<String>? onRemoveBookmark;
  final ReaderProgressCallback? onProgressChanged;
  final WidgetBuilder? aiSheetBuilder;
  final Widget Function(BuildContext context, VoidCallback onClose)?
      ttsOverlayBuilder;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  static const TextPaginator _paginator = TextPaginator();

  bool _showOverlay = false;
  bool _showTtsBar = false;
  bool _loadingChapter = true;

  late int _chapterIndex;
  late int _pageIndex;
  String _chapterTitle = '';
  String _chapterContent = '';
  int _loadToken = 0;

  Size? _lastViewportSize;
  ReaderSettings? _lastPaginatedSettings;
  int _lastPaginatedChapter = -1;
  List<TextPageData> _pages = const <TextPageData>[];
  List<TextPageParagraph> _scrollParagraphs = const <TextPageParagraph>[];

  @override
  void initState() {
    super.initState();
    _chapterIndex = _clampChapterIndex(widget.book.currentChapterIndex);
    _pageIndex = widget.book.currentPageIndex < 0
        ? 0
        : widget.book.currentPageIndex;
    unawaited(_loadChapter(_chapterIndex, initialPageIndex: _pageIndex));
  }

  @override
  void didUpdateWidget(covariant ReaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.id != widget.book.id ||
        oldWidget.chapters.length != widget.chapters.length) {
      _chapterIndex = _clampChapterIndex(widget.book.currentChapterIndex);
      unawaited(
        _loadChapter(
          _chapterIndex,
          initialPageIndex: widget.book.currentPageIndex,
        ),
      );
    }
  }

  int _clampChapterIndex(int index) {
    if (widget.chapters.isEmpty) {
      return 0;
    }
    return index.clamp(0, widget.chapters.length - 1);
  }

  Future<void> _loadChapter(
    int index, {
    int initialPageIndex = 0,
    bool jumpToLastPage = false,
  }) async {
    final token = ++_loadToken;
    if (widget.chapters.isEmpty) {
      setState(() {
        _loadingChapter = false;
        _chapterIndex = 0;
        _chapterTitle = widget.book.currentChapterTitle.isEmpty
            ? '正文'
            : widget.book.currentChapterTitle;
        _chapterContent = '当前书籍暂无章节内容。';
        _pageIndex = 0;
        _lastPaginatedChapter = -1;
      });
      return;
    }

    final safeIndex = _clampChapterIndex(index);
    final chapter = widget.chapters[safeIndex];
    setState(() {
      _loadingChapter = true;
      _chapterIndex = safeIndex;
      _chapterTitle = chapter.title;
    });

    String content;
    try {
      content = await widget.loadChapterContent(chapter);
    } catch (_) {
      content = '章节加载失败，请重试。';
    }

    if (!mounted || token != _loadToken) {
      return;
    }

    setState(() {
      _loadingChapter = false;
      _chapterContent = content;
      _lastPaginatedChapter = -1;
      _scrollParagraphs = TextPaginator.buildChapterParagraphs(
        chapterTitle: chapter.title,
        content: content,
      );
      if (_lastViewportSize != null) {
        _paginateForViewport(_lastViewportSize!, preserveRatio: false);
        if (jumpToLastPage && _pages.isNotEmpty) {
          final isTwoCol = TextPaginator.isTwoColumnLayout(
            _lastViewportSize!.width,
            widget.readerSettings,
          );
          if (isTwoCol && _pages.length > 1) {
            _pageIndex = _pages.length.isEven
                ? _pages.length - 2
                : _pages.length - 1;
          } else {
            _pageIndex = _pages.length - 1;
          }
        } else {
          _pageIndex = initialPageIndex.clamp(
            0,
            _pages.isEmpty ? 0 : _pages.length - 1,
          );
        }
      } else {
        _pageIndex = initialPageIndex;
      }
    });

    _emitProgress();
  }

  void _paginateForViewport(Size viewportSize, {required bool preserveRatio}) {
    final oldTotal = _pages.length;
    final oldPage = _pageIndex;

    final paginated = _paginator.paginateSync(
      chapterTitle: _chapterTitle,
      content: _chapterContent,
      viewport: LayoutViewport(
        width: viewportSize.width,
        height: viewportSize.height,
        settings: widget.readerSettings,
      ),
    );

    _lastViewportSize = viewportSize;
    _lastPaginatedSettings = widget.readerSettings;
    _lastPaginatedChapter = _chapterIndex;
    _pages = paginated;

    if (preserveRatio && oldTotal > 1 && paginated.length > 1) {
      final ratio = oldPage / (oldTotal - 1);
      _pageIndex = (ratio * (paginated.length - 1))
          .round()
          .clamp(0, paginated.length - 1);
    } else {
      _pageIndex = _pageIndex.clamp(0, paginated.length - 1);
    }
  }

  void _ensurePaginated(Size viewportSize) {
    if (_loadingChapter) {
      return;
    }
    final sizeChanged = _lastViewportSize == null ||
        (_lastViewportSize!.width - viewportSize.width).abs() > 1.0 ||
        (_lastViewportSize!.height - viewportSize.height).abs() > 1.0;
    final settingsChanged = _lastPaginatedSettings != widget.readerSettings;
    final chapterChanged = _lastPaginatedChapter != _chapterIndex;

    if (sizeChanged || settingsChanged || chapterChanged) {
      _paginateForViewport(
        viewportSize,
        preserveRatio: (sizeChanged || settingsChanged) && !chapterChanged,
      );
    }
  }

  int _pageStep(double width) {
    return TextPaginator.isTwoColumnLayout(width, widget.readerSettings) ? 2 : 1;
  }

  void _nextPage(double viewportWidth) {
    if (_loadingChapter || _pages.isEmpty) {
      return;
    }
    final step = _pageStep(viewportWidth);
    if (_pageIndex + step < _pages.length) {
      setState(() {
        _pageIndex += step;
      });
      _emitProgress();
      return;
    }
    if (_chapterIndex + 1 < widget.chapters.length) {
      unawaited(_loadChapter(_chapterIndex + 1, initialPageIndex: 0));
    }
  }

  void _previousPage(double viewportWidth) {
    if (_loadingChapter || _pages.isEmpty) {
      return;
    }
    final step = _pageStep(viewportWidth);
    if (_pageIndex - step >= 0) {
      setState(() {
        _pageIndex -= step;
      });
      _emitProgress();
      return;
    }
    if (_pageIndex > 0) {
      setState(() {
        _pageIndex = 0;
      });
      _emitProgress();
      return;
    }
    if (_chapterIndex > 0) {
      unawaited(_loadChapter(_chapterIndex - 1, jumpToLastPage: true));
    }
  }

  double get _computedProgress {
    final totalChapters = widget.chapters.isEmpty ? 1 : widget.chapters.length;
    final totalPages = _pages.isEmpty ? 1 : _pages.length;
    final inChapter = (_pageIndex + 1) / totalPages;
    return ((_chapterIndex + inChapter) / totalChapters).clamp(0.0, 1.0);
  }

  void _emitProgress() {
    widget.onProgressChanged?.call(
      chapterIndex: _chapterIndex,
      chapterTitle: _chapterTitle,
      pageIndex: _pageIndex,
      progress: _computedProgress,
    );
  }

  Bookmark? get _currentChapterBookmark {
    for (final item in widget.bookmarks) {
      if (item.chapterIndex == _chapterIndex) {
        return item;
      }
    }
    return null;
  }

  void _toggleCurrentBookmark() {
    final existing = _currentChapterBookmark;
    if (existing != null) {
      widget.onRemoveBookmark?.call(existing.id);
      return;
    }
    final excerptSource = _pages.isNotEmpty
        ? _pages[_pageIndex.clamp(0, _pages.length - 1)]
            .paragraphs
            .where((p) => !p.isHeading)
            .map((p) => p.text.trim())
            .firstWhere(
              (t) => t.isNotEmpty,
              orElse: () => _chapterTitle,
            )
        : _chapterTitle;
    final excerpt = excerptSource.length > 48
        ? '${excerptSource.substring(0, 48)}...'
        : excerptSource;

    widget.onAddBookmark?.call(
      Bookmark(
        id: '${widget.book.id}-bm-$_chapterIndex',
        bookId: widget.book.id,
        chapterIndex: _chapterIndex,
        chapterTitle: _chapterTitle,
        excerpt: excerpt,
        createdAtEpochMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isBookmarked = _currentChapterBookmark != null;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
          _ensurePaginated(viewportSize);

          return Stack(
            children: <Widget>[
              if (_loadingChapter)
                Center(
                  child: Text(
                    '正在排版章节...',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              else
                MinimalReaderCanvas(
                  pages: _pages,
                  currentPageIndex: _pageIndex,
                  chapterTitle: _chapterTitle,
                  scrollParagraphs: _scrollParagraphs,
                  settings: widget.readerSettings,
                  bookTitle: widget.book.title,
                  progressLabel:
                      '${(_computedProgress * 100).toStringAsFixed(1)}%',
                  isBookmarked: isBookmarked,
                  onTapCenter: () =>
                      setState(() => _showOverlay = !_showOverlay),
                  onTapPrevious: () => _previousPage(viewportSize.width),
                  onTapNext: () => _nextPage(viewportSize.width),
                  onPreviousChapter: _chapterIndex > 0
                      ? () => unawaited(
                            _loadChapter(
                              _chapterIndex - 1,
                              initialPageIndex: 0,
                            ),
                          )
                      : null,
                  onNextChapter: _chapterIndex + 1 < widget.chapters.length
                      ? () => unawaited(
                            _loadChapter(
                              _chapterIndex + 1,
                              initialPageIndex: 0,
                            ),
                          )
                      : null,
                ),
              if (_showOverlay)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      child: FloatingCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        borderRadius: 16,
                        child: Row(
                          children: <Widget>[
                            IconButton(
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 20,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    widget.book.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tokens.inkPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${widget.book.originName} - $_chapterTitle',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: tokens.inkMuted,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: isBookmarked ? '移除书签' : '添加书签',
                              onPressed: _toggleCurrentBookmark,
                              icon: Icon(
                                isBookmarked
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                                size: 20,
                                color: isBookmarked
                                    ? tokens.accent
                                    : tokens.inkSecondary,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                            MinimalPill(
                              label: widget.book.isLocal ? '本地' : '换源',
                              onTap: () => _openTocSheet(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (_showTtsBar && widget.ttsOverlayBuilder != null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: _showOverlay ? 90 : 20,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: widget.ttsOverlayBuilder!(
                        context,
                        () => setState(() => _showTtsBar = false),
                      ),
                    ),
                  ),
                ),
              if (_showOverlay)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: FloatingCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            borderRadius: tokens.radiusDock,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: <Widget>[
                                _ReaderActionItem(
                                  icon: Icons.format_list_bulleted_rounded,
                                  label: '目录',
                                  onTap: () => _openTocSheet(context),
                                ),
                                _ReaderActionItem(
                                  icon: Icons.text_fields_rounded,
                                  label: '排版',
                                  onTap: () => _openTypographySheet(context),
                                ),
                                _ReaderActionItem(
                                  icon: Icons.headphones_outlined,
                                  label: '听书',
                                  selected: _showTtsBar,
                                  onTap: () => setState(
                                    () => _showTtsBar = !_showTtsBar,
                                  ),
                                ),
                                _ReaderActionItem(
                                  icon: Icons.auto_awesome_outlined,
                                  label: 'AI',
                                  onTap: () => _openAiSheet(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openTocSheet(BuildContext context) {
    var showBookmarks = false;
    var localBookmarks = List<Bookmark>.from(widget.bookmarks);

    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '目录与书签',
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (innerContext, setSheetState) {
              final tokens = innerContext.tokens;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      MinimalPill(
                        label: '目录 (${widget.chapters.length})',
                        selected: !showBookmarks,
                        onTap: () => setSheetState(() => showBookmarks = false),
                      ),
                      const SizedBox(width: 8),
                      MinimalPill(
                        label: '书签 (${localBookmarks.length})',
                        selected: showBookmarks,
                        onTap: () => setSheetState(() => showBookmarks = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 340,
                    child: !showBookmarks
                        ? widget.chapters.isEmpty
                            ? Center(
                                child: Text(
                                  '暂无章节目录',
                                  style: Theme.of(innerContext)
                                      .textTheme
                                      .bodyMedium,
                                ),
                              )
                            : ListView.separated(
                                itemCount: widget.chapters.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (itemContext, index) {
                                  final chapter = widget.chapters[index];
                                  final active = index == _chapterIndex;
                                  return FloatingCard(
                                    elevated: false,
                                    backgroundColor: active
                                        ? tokens.accentSoft
                                        : tokens.cardSurfaceSubtle,
                                    borderColor: active
                                        ? tokens.accent
                                        : tokens.hairlineBorder,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    onTap: () {
                                      Navigator.of(sheetContext).pop();
                                      unawaited(
                                        _loadChapter(
                                          index,
                                          initialPageIndex: 0,
                                        ),
                                      );
                                    },
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            chapter.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: active
                                                  ? tokens.accent
                                                  : tokens.inkPrimary,
                                              fontSize: 13.5,
                                              fontWeight: active
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                          ),
                                        ),
                                        if (active)
                                          Text(
                                            '当前',
                                            style: TextStyle(
                                              color: tokens.accent,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              )
                        : localBookmarks.isEmpty
                            ? Center(
                                child: Text(
                                  '暂无书签，点击右上角书签图标即可收藏当前页',
                                  style: Theme.of(innerContext)
                                      .textTheme
                                      .bodyMedium,
                                ),
                              )
                            : ListView.separated(
                                itemCount: localBookmarks.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (itemContext, index) {
                                  final bm = localBookmarks[index];
                                  return FloatingCard(
                                    elevated: false,
                                    backgroundColor: tokens.cardSurfaceSubtle,
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      10,
                                      8,
                                      10,
                                    ),
                                    onTap: () {
                                      Navigator.of(sheetContext).pop();
                                      unawaited(
                                        _loadChapter(
                                          bm.chapterIndex,
                                          initialPageIndex: 0,
                                        ),
                                      );
                                    },
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: <Widget>[
                                              Text(
                                                bm.chapterTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(innerContext)
                                                    .textTheme
                                                    .titleSmall,
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                bm.excerpt,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(innerContext)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () {
                                            widget.onRemoveBookmark?.call(bm.id);
                                            setSheetState(() {
                                              localBookmarks = localBookmarks
                                                  .where(
                                                    (item) => item.id != bm.id,
                                                  )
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
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  void _openTypographySheet(BuildContext context) {
    var localSettings = widget.readerSettings;
    var localTheme = widget.themePreset;

    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '阅读排版 (精简卡)',
        builder: (sheetContext) {
          return StatefulBuilder(
            builder: (innerContext, setSheetState) {
              final tokens = innerContext.tokens;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '字号',
                        style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                      ),
                      Text(
                        localSettings.fontSize.toStringAsFixed(0),
                        style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                  Slider(
                    value: localSettings.fontSize,
                    min: 14,
                    max: 26,
                    divisions: 12,
                    onChanged: (value) {
                      setSheetState(() {
                        localSettings = localSettings.copyWith(fontSize: value);
                      });
                      widget.onUpdateReaderSettings(localSettings);
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '行距',
                        style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                      ),
                      Text(
                        localSettings.lineHeight.toStringAsFixed(2),
                        style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                  Slider(
                    value: localSettings.lineHeight,
                    min: 1.3,
                    max: 2.2,
                    divisions: 9,
                    onChanged: (value) {
                      setSheetState(() {
                        localSettings =
                            localSettings.copyWith(lineHeight: value);
                      });
                      widget.onUpdateReaderSettings(localSettings);
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '页边距',
                        style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                      ),
                      Text(
                        localSettings.horizontalPadding.toStringAsFixed(0),
                        style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                  Slider(
                    value: localSettings.horizontalPadding.clamp(12.0, 36.0),
                    min: 12,
                    max: 36,
                    divisions: 12,
                    onChanged: (value) {
                      setSheetState(() {
                        localSettings = localSettings.copyWith(
                          horizontalPadding: value,
                        );
                      });
                      widget.onUpdateReaderSettings(localSettings);
                    },
                  ),
                  const SizedBox(height: 8),
                  const HairlineDivider(),
                  const SizedBox(height: 12),
                  Text(
                    '翻页模式',
                    style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: PageTurnMode.values.map((mode) {
                      final label = switch (mode) {
                        PageTurnMode.cover => '覆盖',
                        PageTurnMode.slide => '滑动',
                        PageTurnMode.scroll => '滚动',
                        PageTurnMode.none => '无动画',
                      };
                      return MinimalPill(
                        label: label,
                        selected: localSettings.pageTurnMode == mode,
                        onTap: () {
                          setSheetState(() {
                            localSettings =
                                localSettings.copyWith(pageTurnMode: mode);
                          });
                          widget.onUpdateReaderSettings(localSettings);
                        },
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '阅读主题',
                    style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <ThemePreset>[
                      ThemePreset.paperLight,
                      ThemePreset.warmPaper,
                      ThemePreset.inkDark,
                    ].map((preset) {
                      final label = switch (preset) {
                        ThemePreset.system => '跟随系统',
                        ThemePreset.paperLight => '纸感浅色',
                        ThemePreset.warmPaper => '护眼暖纸',
                        ThemePreset.inkDark => '暗夜深色',
                      };
                      return MinimalPill(
                        label: label,
                        selected: localTheme == preset,
                        onTap: () {
                          setSheetState(() => localTheme = preset);
                          widget.onSelectThemePreset(preset);
                        },
                      );
                    }).toList(growable: false),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  void _openAiSheet(BuildContext context) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: 'AI 阅读助手',
        builder: (sheetContext) {
          if (widget.aiSheetBuilder != null) {
            return widget.aiSheetBuilder!(sheetContext);
          }
          return Text(
            'AI 阅读助手将在当前章节上下文中为你总结与解读。',
            style: Theme.of(sheetContext).textTheme.bodyMedium,
          );
        },
      ),
    );
  }
}

class _ReaderActionItem extends StatelessWidget {
  const _ReaderActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = selected ? tokens.accent : tokens.inkSecondary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 19, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
