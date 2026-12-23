import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'archive_shelf/archive_cover_plane.dart';
import 'archive_shelf/archive_shelf_carousel.dart';
import 'book_cover_picker_sheet.dart';

export 'archive_shelf/archive_cover_plane.dart' show ShelfCoverOrigin;

class BookshelfScreen extends StatefulWidget {
  const BookshelfScreen({
    super.key,
    required this.books,
    this.recentRecords = const [],
    required this.userGroups,
    required this.layout,
    required this.sort,
    this.gridColumns = 3,
    this.libraryReading = const LibraryReadingSettings(),
    required this.onOpenBook,
    this.onOpenFromCover,
    required this.onOpenBookInfo,
    required this.onToggleLayout,
    this.onSelectLayout,
    required this.onChangeSort,
    this.onChangeGridColumns,
    this.onImportLocalBook,
    this.onRefreshAllToc,
    this.onRefreshBookToc,
    this.onRefreshBookCover,
    this.uploadedCovers = const <BookCoverAsset>[],
    this.onUploadCover,
    this.onSetBookCustomCover,
    this.onCreateGroup,
    this.onDeleteGroup,
    this.onChangeBookGroup,
    this.onUpdateBook,
    this.onOpenChangeSource,
    this.onEditBookSource,
    this.onLoginBookSource,
    this.onClearBookCache,
    this.onDownloadWholeBook,
    this.onDeleteBook,
    this.onOpenSources,
    this.onOpenLogs,
  });

  final List<Book> books;
  final List<ReadRecord> recentRecords;
  final List<BookGroup> userGroups;
  final BookshelfLayout layout;
  final BookshelfSort sort;
  final int gridColumns;
  final LibraryReadingSettings libraryReading;
  final ValueChanged<Book> onOpenBook;
  final void Function(Book, ShelfCoverOrigin)? onOpenFromCover;
  final ValueChanged<Book> onOpenBookInfo;
  final VoidCallback onToggleLayout;
  final ValueChanged<BookshelfLayout>? onSelectLayout;
  final ValueChanged<BookshelfSort> onChangeSort;
  final ValueChanged<int>? onChangeGridColumns;
  final VoidCallback? onImportLocalBook;
  final Future<TocRefreshReport> Function(
    List<Book> books,
    Future<void> Function(String? bookId) onActiveBook,
  )? onRefreshAllToc;
  final Future<TocRefreshReport> Function(Book book)? onRefreshBookToc;
  final Future<bool> Function(Book book)? onRefreshBookCover;
  final List<BookCoverAsset> uploadedCovers;
  final Future<BookCoverAsset?> Function()? onUploadCover;
  final Future<void> Function(Book book, String? customCoverPath)?
      onSetBookCustomCover;
  final Future<void> Function(String name)? onCreateGroup;
  final Future<void> Function(String groupId)? onDeleteGroup;
  final Future<void> Function(Book book, String groupId)? onChangeBookGroup;
  final Future<void> Function(Book updated)? onUpdateBook;
  final ValueChanged<Book>? onOpenChangeSource;
  final ValueChanged<Book>? onEditBookSource;
  final ValueChanged<Book>? onLoginBookSource;
  final Future<int> Function(Book book)? onClearBookCache;
  final ValueChanged<Book>? onDownloadWholeBook;
  final ValueChanged<Book>? onDeleteBook;
  final VoidCallback? onOpenSources;
  final VoidCallback? onOpenLogs;

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen> {
  final GlobalKey _groupButtonKey = GlobalKey();
  final GlobalKey _moreButtonKey = GlobalKey();
  final TextEditingController _searchController = TextEditingController();

  String _activeFilterId = BookGroup.secondaryAll;
  bool _searchingShelf = false;
  String _searchQuery = '';
  bool _refreshingAll = false;
  bool _batchMode = false;
  bool _headerElevated = false;
  final Set<String> _selectedBookIds = <String>{};
  String? _refreshingBookId;
  final Set<String> _refreshingCovers = <String>{};

  static const List<({String id, String label, IconData icon})>
      _builtinFilterOptions =
      <({String id, String label, IconData icon})>[
    (
      id: BookGroup.secondaryAll,
      label: '全部',
      icon: Icons.collections_bookmark_outlined,
    ),
    (
      id: BookGroup.secondaryLocal,
      label: '本地',
      icon: Icons.folder_copy_outlined,
    ),
    (
      id: BookGroup.secondaryUngrouped,
      label: '未分组',
      icon: Icons.label_off_outlined,
    ),
    (
      id: BookGroup.primaryNovel,
      label: '小说',
      icon: Icons.menu_book_outlined,
    ),
    (
      id: BookGroup.primaryManga,
      label: '漫画',
      icon: Icons.auto_stories_outlined,
    ),
    (
      id: BookGroup.primaryAudio,
      label: '听书',
      icon: Icons.headphones_outlined,
    ),
    (
      id: BookGroup.primaryVideo,
      label: '视频',
      icon: Icons.play_circle_outline_rounded,
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _showsFilter(String id) => switch (id) {
    BookGroup.primaryNovel => widget.libraryReading.shows(LibraryMediaType.novels),
    BookGroup.primaryManga => widget.libraryReading.shows(LibraryMediaType.manga),
    BookGroup.primaryAudio => widget.libraryReading.shows(LibraryMediaType.audio),
    BookGroup.primaryVideo => widget.libraryReading.shows(LibraryMediaType.video),
    _ => true,
  };

  @override
  void didUpdateWidget(covariant BookshelfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isBuiltin = _builtinFilterOptions.any((o) => o.id == _activeFilterId);
    final isValidUserGroup =
        widget.userGroups.any((g) => g.id == _activeFilterId);
    if (!_showsFilter(_activeFilterId) || (!isBuiltin && !isValidUserGroup)) {
      _activeFilterId = BookGroup.secondaryAll;
    }
  }

  String get _activeFilterLabel {
    for (final item in _builtinFilterOptions) {
      if (item.id == _activeFilterId) {
        return item.label;
      }
    }
    for (final group in widget.userGroups) {
      if (group.id == _activeFilterId) {
        return group.name;
      }
    }
    return '全部';
  }

  List<Book> get _visibleBooks {
    final userGroupIdSet = widget.userGroups.map((g) => g.id).toSet();
    final q = _searchQuery.trim().toLowerCase();

    final filtered = widget.books.where((book) {
      if (!widget.libraryReading.showsBook(book.mediaType)) return false;
      final matchesFilter = switch (_activeFilterId) {
        BookGroup.secondaryAll => true,
        BookGroup.secondaryLocal => book.isLocal,
        BookGroup.secondaryUngrouped =>
          !book.isLocal && !userGroupIdSet.contains(book.groupId),
        BookGroup.primaryNovel =>
          book.mediaType == BookMediaType.text ||
              book.mediaType == BookMediaType.epub,
        BookGroup.primaryManga => book.mediaType == BookMediaType.manga,
        BookGroup.primaryAudio => book.mediaType == BookMediaType.audio,
        BookGroup.primaryVideo => book.mediaType == BookMediaType.video,
        _ => book.groupId == _activeFilterId,
      };
      if (!matchesFilter) {
        return false;
      }
      if (q.isEmpty) {
        return true;
      }
      return book.title.toLowerCase().contains(q) ||
          book.author.toLowerCase().contains(q) ||
          book.originName.toLowerCase().contains(q);
    }).toList();

    switch (widget.sort) {
      case BookshelfSort.recentRead:
        filtered.sort(
          (a, b) => b.lastReadAtEpochMs.compareTo(a.lastReadAtEpochMs),
        );
      case BookshelfSort.recentAdded:
        filtered.sort((a, b) => b.id.compareTo(a.id));
      case BookshelfSort.titleAsc:
        filtered.sort((a, b) => a.title.compareTo(b.title));
    }
    return filtered;
  }

  String _coverBadgeLabel(Book book) {
    if (book.isLocal &&
        (book.mediaType == BookMediaType.text ||
            book.mediaType == BookMediaType.epub)) {
      return '本地';
    }
    switch (book.mediaType) {
      case BookMediaType.text:
      case BookMediaType.epub:
        return '小说';
      case BookMediaType.manga:
        return '漫画';
      case BookMediaType.audio:
        return '有声';
      case BookMediaType.video:
        return '视频';
    }
  }

  String _groupDisplayName(String groupId) {
    for (final g in widget.userGroups) {
      if (g.id == groupId) {
        return g.name;
      }
    }
    return '全部';
  }

  String _formatLatestLine(Book book) {
    final latest = book.latestChapterTitle.trim();
    if (book.lastReadAtEpochMs > 0 && latest.isNotEmpty) {
      final elapsedMs =
          DateTime.now().millisecondsSinceEpoch - book.lastReadAtEpochMs;
      final String timePrefix;
      if (elapsedMs < 3600000) {
        final mins = (elapsedMs ~/ 60000).clamp(1, 59);
        timePrefix = '$mins分钟前';
      } else if (elapsedMs < 86400000) {
        final hours = (elapsedMs ~/ 3600000).clamp(1, 23);
        timePrefix = '$hours小时前';
      } else {
        final days = (elapsedMs ~/ 86400000).clamp(1, 999);
        timePrefix = '$days天前';
      }
      return '$timePrefix: $latest';
    }
    if (latest.isNotEmpty) {
      return '最新: $latest';
    }
    return '共 ${book.totalChapters} 章';
  }

  Future<void> _handleRefreshAllToc() async {
    final handler = widget.onRefreshAllToc;
    if (handler == null || _refreshingAll || _refreshingBookId != null) {
      return;
    }
    final books = _visibleBooks.where((book) => !book.isLocal).toList();
    if (books.isEmpty) return;
    _refreshingAll = true;
    try {
      final report = await handler(books, _showRefreshingBook);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(_tocSummary(report)),
        ),
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('目录检查未完成，原目录已保留'),
        ),
      );
    } finally {
      if (mounted) {
        _refreshingAll = false;
        await _showRefreshingBook(null);
      }
    }
  }

  Future<void> _showRefreshingBook(String? id) async {
    if (!mounted || id == _refreshingBookId) return;
    setState(() => _refreshingBookId = id);
    if (id != null) {
      // Paint the badge before a source can do synchronous work. Never wait
      // indefinitely for a frame if the app is backgrounded.
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 100),
        onTimeout: () {},
      );
    }
  }

  Future<void> _refreshSingleBook(Book book) async {
    if (_refreshingAll || _refreshingBookId != null) return;
    final handler = widget.onRefreshBookToc;
    if (handler == null) return;
    try {
      await _showRefreshingBook(book.id);
      if (!mounted) return;
      final report = await handler(book);
      if (!mounted) return;
      final issue = report.issues[book.id];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            issue != null
                ? '未更新：' + _tocIssueText(issue)
                : _tocSummary(report),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('更新目录失败'),
        ),
      );
    } finally {
      await _showRefreshingBook(null);
    }
  }

  Future<void> _refreshBookCover(Book book) async {
    if (!_refreshingCovers.add(book.id)) return;
    bool success;
    try {
      success = await widget.onRefreshBookCover!(book);
    } catch (_) {
      success = false;
    } finally {
      _refreshingCovers.remove(book.id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(success ? '封面已刷新' : '刷新封面失败，已保留原封面'),
      ),
    );
  }

  String _tocSummary(TocRefreshReport report) {
    if (report.issues.isEmpty) {
      return report.succeeded == 0
          ? '没有需要检查的在线目录'
          : '目录检查完成：' + report.succeeded.toString() + ' 本成功';
    }
    final reasons = report.issues.values.map(_tocIssueText).toSet();
    return '目录检查：' +
        report.succeeded.toString() +
        ' 本成功，' +
        report.issues.length.toString() +
        ' 本未更新 · ' +
        reasons.take(3).join('、');
  }

  String _tocIssueText(TocRefreshIssue issue) => switch (issue.kind) {
    TocRefreshFailure.sourceMissing => '未找到原书源，请重新导入或换源',
    TocRefreshFailure.ruleMissing => '书源没有目录规则',
    TocRefreshFailure.emptyDirectory => '书源返回空目录',
    TocRefreshFailure.verification => '书源要求网页验证',
    TocRefreshFailure.timeout => '书源请求超时',
    TocRefreshFailure.http => '书源返回 HTTP ' + issue.httpStatus.toString(),
    TocRefreshFailure.unsupportedRule => '目录规则不受支持',
    TocRefreshFailure.skipped => '刷新已跳过',
    TocRefreshFailure.unexpected => '目录刷新异常，已保留旧目录',
  };

  Widget _tocBadge(Book book) {
    final tokens = context.tokens;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.cardSurface,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: tokens.hairlineBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: SizedBox.square(
            dimension: 12,
            child: CircularProgressIndicator(
              key: ValueKey<(String, String)>(('toc-refresh', book.id)),
              semanticsLabel: '正在刷新目录',
              color: tokens.accent,
              strokeWidth: 2,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openGroupPopover() async {
    final items = <FloatingMenuItem<String>>[
      for (final opt in _builtinFilterOptions)
        if (_showsFilter(opt.id))
          FloatingMenuItem<String>(
            value: opt.id,
            label: opt.label,
            icon: opt.icon,
            selected: _activeFilterId == opt.id,
          ),
      for (final group in widget.userGroups)
        if (group.show)
          FloatingMenuItem<String>(
            value: group.id,
            label: group.name,
            icon: Icons.folder_outlined,
            selected: _activeFilterId == group.id,
          ),
    ];

    final chosen = await showFloatingMenu<String>(
      context: context,
      anchorKey: _groupButtonKey,
      items: items,
      minWidth: 156,
      maxWidth: 210,
    );
    if (!mounted || chosen == null) {
      return;
    }
    setState(() => _activeFilterId = chosen);
  }

  Future<void> _openBookshelfMoreMenu() async {
    final items = <FloatingMenuItem<String>>[
      if (widget.onImportLocalBook != null)
        const FloatingMenuItem<String>(
          value: 'local',
          label: '添加本地',
          icon: Icons.upload_file_outlined,
        ),
      const FloatingMenuItem<String>(
        value: 'group',
        label: '分组管理',
        icon: Icons.folder_outlined,
      ),
      const FloatingMenuItem<String>(
        value: 'layout',
        label: '书架布局',
        icon: Icons.tune_rounded,
      ),
      if (widget.books.isNotEmpty)
        FloatingMenuItem<String>(
          value: 'batch',
          label: _batchMode ? '退出批量管理' : '批量管理',
          icon: Icons.checklist_rounded,
        ),
      if (widget.onOpenLogs != null)
        const FloatingMenuItem<String>(
          value: 'logs',
          label: '查看日志',
          icon: Icons.article_outlined,
        ),
    ];

    final chosen = await showFloatingMenu<String>(
      context: context,
      anchorKey: _moreButtonKey,
      items: items,
      minWidth: 164,
      maxWidth: 210,
    );
    if (!mounted || chosen == null) {
      return;
    }
    switch (chosen) {
      case 'local':
        widget.onImportLocalBook?.call();
      case 'group':
        _showGroupManageSheet();
      case 'layout':
        _showLayoutAndSortSheet();
      case 'batch':
        setState(() {
          _batchMode = !_batchMode;
          if (!_batchMode) _selectedBookIds.clear();
        });
      case 'logs':
        widget.onOpenLogs?.call();
    }
  }

  void _toggleSelectBook(String bookId) {
    setState(() {
      if (!_selectedBookIds.remove(bookId)) {
        _selectedBookIds.add(bookId);
      }
    });
  }

  Future<void> _batchMoveGroup() async {
    final updater = widget.onUpdateBook;
    if (_selectedBookIds.isEmpty || updater == null) return;
    final pickedGroup = await showFloatingSheet<String>(
      context: context,
      title: '移至分组',
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MinimalSettingRow(
            title: '未分组',
            onTap: () => Navigator.of(sheetContext).pop(''),
          ),
          for (final g in widget.userGroups) ...[
            const HairlineDivider(),
            MinimalSettingRow(
              title: g.name,
              onTap: () => Navigator.of(sheetContext).pop(g.id),
            ),
          ],
        ],
      ),
    );
    if (pickedGroup == null || !mounted) return;
    final targets = widget.books
        .where((b) => _selectedBookIds.contains(b.id))
        .toList(growable: false);
    for (final book in targets) {
      await updater(book.copyWith(groupId: pickedGroup));
    }
    if (mounted) {
      setState(() {
        _selectedBookIds.clear();
        _batchMode = false;
      });
    }
  }

  Future<void> _batchDeleteBooks() async {
    final deleter = widget.onDeleteBook;
    if (_selectedBookIds.isEmpty || deleter == null) return;
    final targets = widget.books
        .where((b) => _selectedBookIds.contains(b.id))
        .toList(growable: false);
    final count = targets.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('批量移出书架'),
        content: Text('确定移出所选 $count 本书籍吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('移出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    for (final book in targets) {
      deleter(book);
    }
    setState(() {
      _selectedBookIds.clear();
      _batchMode = false;
    });
  }

  void _showLayoutAndSortSheet() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '书架布局与排序',
        builder: (sheetContext) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MinimalSettingRow(
                title: '视图样式',
                subtitle: switch (widget.layout) {
                  BookshelfLayout.grid => '当前为网格书架 (${widget.gridColumns} 列)',
                  BookshelfLayout.list => '当前为列表书架',
                  BookshelfLayout.shelf3d => '当前为立体书架列',
                },
                trailing: widget.onSelectLayout == null
                    ? MinimalPill(
                        label: switch (widget.layout) {
                          BookshelfLayout.grid => '切换列表',
                          BookshelfLayout.list => '切换书架列',
                          BookshelfLayout.shelf3d => '切换网格',
                        },
                        selected: true,
                        onTap: () {
                          widget.onToggleLayout();
                          Navigator.of(sheetContext).pop();
                        },
                      )
                    : null,
              ),
              if (widget.onSelectLayout != null) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <(BookshelfLayout, String)>[
                    (BookshelfLayout.grid, '网格'),
                    (BookshelfLayout.list, '列表'),
                    (BookshelfLayout.shelf3d, '立体书架列'),
                  ].map((entry) {
                    final (mode, label) = entry;
                    return MinimalPill(
                      label: label,
                      selected: widget.layout == mode,
                      onTap: () {
                        widget.onSelectLayout!(mode);
                        Navigator.of(sheetContext).pop();
                      },
                    );
                  }).toList(),
                ),
              ],
              if (widget.onChangeGridColumns != null) ...<Widget>[
                const HairlineDivider(),
                const SizedBox(height: 12),
                Text(
                  '网格列数',
                  style: Theme.of(sheetContext).textTheme.titleSmall,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <int>[3, 4].map((cols) {
                    return MinimalPill(
                      label: '$cols 列',
                      selected: widget.gridColumns == cols,
                      onTap: () {
                        widget.onChangeGridColumns!(cols);
                        Navigator.of(sheetContext).pop();
                      },
                    );
                  }).toList(growable: false),
                ),
              ],
              const SizedBox(height: 12),
              const HairlineDivider(),
              const SizedBox(height: 12),
              Text(
                '排序方式',
                style: Theme.of(sheetContext).textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  MinimalPill(
                    label: '最近阅读',
                    selected: widget.sort == BookshelfSort.recentRead,
                    onTap: () {
                      widget.onChangeSort(BookshelfSort.recentRead);
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                  MinimalPill(
                    label: '最新加入',
                    selected: widget.sort == BookshelfSort.recentAdded,
                    onTap: () {
                      widget.onChangeSort(BookshelfSort.recentAdded);
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                  MinimalPill(
                    label: '书名排序',
                    selected: widget.sort == BookshelfSort.titleAsc,
                    onTap: () {
                      widget.onChangeSort(BookshelfSort.titleAsc);
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  void _showGroupManageSheet() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '分组管理',
        builder: (sheetContext) => _GroupManageSheetBody(
          groups: widget.userGroups,
          onCreateGroup: widget.onCreateGroup,
          onDeleteGroup: widget.onDeleteGroup,
        ),
      ),
    );
  }

  void _showEditBookSheet(Book book) {
    final handler = widget.onUpdateBook;
    if (handler == null) {
      return;
    }
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '编辑书本',
        builder: (sheetContext) => _EditBookSheetBody(
          book: book,
          onSave: handler,
        ),
      ),
    );
  }

  void _showBookActions(Book book) {
    final messenger = ScaffoldMessenger.of(context);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        builder: (sheetContext) {
          final tokens = sheetContext.tokens;
          final errorColor = Theme.of(sheetContext).colorScheme.error;

          final gridActions =
              <({IconData icon, String label, VoidCallback onTap})>[
            (
              icon: Icons.info_outline_rounded,
              label: '书本详情',
              onTap: () {
                Navigator.of(sheetContext).pop();
                widget.onOpenBookInfo(book);
              },
            ),
            if (widget.onUpdateBook != null)
              (
                icon: Icons.edit_outlined,
                label: '编辑书本',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showEditBookSheet(book);
                },
              ),
            if (!book.isLocal && widget.onOpenChangeSource != null)
              (
                icon: Icons.swap_horiz_rounded,
                label: '更换书源',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.onOpenChangeSource!(book);
                },
              ),
            if (!book.isLocal && widget.onRefreshBookToc != null)
              (
                icon: Icons.refresh_rounded,
                label: '更新目录',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_refreshSingleBook(book));
                },
              ),
            if (widget.onSetBookCustomCover != null)
              (
                icon: Icons.add_photo_alternate_outlined,
                label: '设置封面',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(
                    showBookCoverPickerSheet(
                      context: context,
                      book: book,
                      uploadedCovers: widget.uploadedCovers,
                      onUploadCover: widget.onUploadCover,
                      onSelectCover: (customPath) =>
                          widget.onSetBookCustomCover!(book, customPath),
                    ),
                  );
                },
              ),
            if (hasRemoteBookCover(book.coverUrl) &&
                widget.onRefreshBookCover != null)
              (
                icon: Icons.image_outlined,
                label: '刷新封面',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_refreshBookCover(book));
                },
              ),
            if (!book.isLocal && widget.onEditBookSource != null)
              (
                icon: Icons.extension_outlined,
                label: '编辑书源',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.onEditBookSource!(book);
                },
              ),
            if (!book.isLocal &&
                book.mediaType == BookMediaType.text &&
                widget.onDownloadWholeBook != null)
              (
                icon: Icons.download_outlined,
                label: '全文下载',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.onDownloadWholeBook?.call(book);
                },
              ),
            if (!book.isLocal && widget.onClearBookCache != null)
              (
                icon: Icons.cleaning_services_outlined,
                label: '清除缓存',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(
                    widget.onClearBookCache!(book).then((cleared) {
                      messenger.showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text('已清除 $cleared 章正文缓存'),
                        ),
                      );
                    }),
                  );
                },
              ),
            if (!book.isLocal && widget.onLoginBookSource != null)
              (
                icon: Icons.login_rounded,
                label: '书源登录',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.onLoginBookSource!(book);
                },
              ),
          ];

          final showCopyUrl = !book.isLocal && book.bookUrl.isNotEmpty;
          final showMoveGroup = widget.onChangeBookGroup != null;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              FloatingCard(
                elevated: false,
                backgroundColor: tokens.cardSurfaceSubtle,
                borderRadius: 16,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 54,
                      height: 74,
                      child: MinimalBookCover(
                        title: book.title,
                        author: book.author,
                        mediaLabel: _coverBadgeLabel(book),
                        coverUrl: book.effectiveCoverUrl,
                        local: book.isLocal,
                        compact: true,
                        borderRadius: 8,
                        showMediaBadge: false,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(sheetContext)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '作者: ${book.author.isEmpty ? '未知' : book.author}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '来源: ${book.isLocal ? '本地文件' : book.originName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '分组: ${_groupDisplayName(book.groupId)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const HairlineDivider(),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (gridContext, constraints) {
                  final tileWidth = (constraints.maxWidth / 4).floorToDouble();
                  return Wrap(
                    runSpacing: 14,
                    children: gridActions.map((act) {
                      return SizedBox(
                        width: tileWidth,
                        child: AppPressInkWell(
                          onTap: act.onTap,
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: tokens.cardSurfaceSubtle,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: tokens.hairlineBorder,
                                      width: tokens.hairlineWidth,
                                    ),
                                  ),
                                  child: Icon(
                                    act.icon,
                                    size: 20,
                                    color: tokens.inkPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  act.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: tokens.inkSecondary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(growable: false),
                  );
                },
              ),
              if (showCopyUrl || showMoveGroup) ...<Widget>[
                const SizedBox(height: 14),
                FloatingCard(
                  elevated: false,
                  backgroundColor: tokens.cardSurfaceSubtle,
                  borderRadius: 16,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (showCopyUrl)
                        MinimalSettingRow(
                          title: '复制网址',
                          subtitle: book.bookUrl,
                          trailing: Icon(
                            Icons.send_outlined,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            unawaited(
                              Clipboard.setData(
                                ClipboardData(text: book.bookUrl),
                              ),
                            );
                            messenger.showSnackBar(
                              const SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text('已复制书籍网址'),
                              ),
                            );
                          },
                        ),
                      if (showCopyUrl && showMoveGroup) const HairlineDivider(),
                      if (showMoveGroup)
                        MinimalSettingRow(
                          title: '移动分组',
                          subtitle: '当前: ${_groupDisplayName(book.groupId)}',
                          trailing: Icon(
                            Icons.layers_outlined,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _showPickBookGroupSheet(book);
                          },
                        ),
                    ],
                  ),
                ),
              ],
              if (widget.onDeleteBook != null) ...<Widget>[
                const SizedBox(height: 10),
                FloatingCard(
                  elevated: false,
                  backgroundColor: tokens.cardSurfaceSubtle,
                  borderRadius: 16,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    widget.onDeleteBook!(book);
                  },
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '删除书籍',
                          style: TextStyle(
                            color: errorColor,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: errorColor,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _showPickBookGroupSheet(Book book) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '选择分组',
        builder: (sheetContext) {
          final options = <({String id, String name})>[
            (id: 'default', name: '默认 / 未分组'),
            for (final group in widget.userGroups)
              (id: group.id, name: group.name),
          ];
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: options.map((opt) {
              final selected = book.groupId == opt.id;
              return AppChoiceRow(
                label: opt.name,
                selected: selected,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(widget.onChangeBookGroup!(book, opt.id));
                },
              );
            }).toList(growable: false),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final topPadding = MediaQuery.paddingOf(context).top;
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;
    final visibleBooks = _visibleBooks;
    final resume = _lastReadBook(visibleBooks);
    _origins.removeWhere(
      (_, origin) => !origin.isAttached && !origin.hidden.value,
    );
    final headerContentTop = topPadding + 10.0;
    final searchRowHeight = _searchingShelf ? 58.0 : 0.0;
    final headerHeight =
        headerContentTop + (AppMetrics.tapTarget + 2) + 12.0 + searchRowHeight;

    final isLiquid = tokens.appStyle == AppStyle.liquidGlass;
    final headerBar = ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: isLiquid
              ? (_headerElevated ? 10 : 6)
              : (_headerElevated ? 18 : 10),
          sigmaY: isLiquid
              ? (_headerElevated ? 10 : 6)
              : (_headerElevated ? 18 : 10),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: tokens.canvasBg.withValues(
              alpha: isLiquid
                  ? (_headerElevated ? 0.56 : 0.38)
                  : (_headerElevated ? 0.84 : 0.72),
            ),
            border: Border(
              bottom: BorderSide(
                color: _headerElevated
                    ? tokens.hairlineBorder
                    : tokens.hairlineBorder.withValues(
                        alpha: isLiquid ? 0.30 : 0.42,
                      ),
                width: tokens.hairlineWidth,
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsets.fromLTRB(20, headerContentTop, 16, 12),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 8,
                  children: <Widget>[
                    Text(
                      '书架',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: isLiquid
                            ? null
                            : <BoxShadow>[
                                BoxShadow(
                                  color: tokens.shadowColor,
                                  blurRadius: 14,
                                  spreadRadius: -4,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          enabled: isLiquid,
                          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                          child: Container(
                            height: AppMetrics.tapTarget + 2,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: isLiquid
                                  ? tokens.cardSurface.withValues(
                                      alpha:
                                          ThemeData.estimateBrightnessForColor(
                                                tokens.canvasBg,
                                              ) ==
                                              Brightness.dark
                                          ? 0.42
                                          : 0.46,
                                    )
                                  : tokens.cardSurface.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isLiquid
                                    ? Colors.white.withValues(
                                        alpha:
                                            ThemeData.estimateBrightnessForColor(
                                                  tokens.canvasBg,
                                                ) ==
                                                Brightness.dark
                                            ? 0.26
                                            : 0.68,
                                      )
                                    : tokens.hairlineBorder,
                                width: tokens.hairlineWidth,
                              ),
                            ),
                            child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AppPressInkWell(
                            key: _groupButtonKey,
                            onTap: () => unawaited(_openGroupPopover()),
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Center(
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 88),
                                      child: Text(
                                        _activeFilterLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: tokens.inkPrimary,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 17,
                                    color: tokens.inkPrimary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Tooltip(
                            message: switch (widget.layout) {
                              BookshelfLayout.grid => '切换列表视图',
                              BookshelfLayout.list => '切换立体书架列',
                              BookshelfLayout.shelf3d => '切换网格视图',
                            },
                            child: AppPressInkWell(
                              onTap: widget.onToggleLayout,
                              borderRadius: BorderRadius.circular(999),
                              child: SizedBox.square(
                                dimension: AppMetrics.tapTarget,
                                child: Icon(
                                  switch (widget.layout) {
                                    BookshelfLayout.grid =>
                                      Icons.view_list_rounded,
                                    BookshelfLayout.list =>
                                      Icons.view_column_rounded,
                                    BookshelfLayout.shelf3d =>
                                      Icons.grid_view_rounded,
                                  },
                                  size: 19,
                                  color: tokens.inkPrimary,
                                ),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: '筛选书架',
                            child: AppPressInkWell(
                              onTap: () {
                                setState(() {
                                  _searchingShelf = !_searchingShelf;
                                  if (!_searchingShelf) {
                                    _searchController.clear();
                                    _searchQuery = '';
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(999),
                              child: SizedBox.square(
                                dimension: AppMetrics.tapTarget,
                                child: Icon(
                                  _searchingShelf
                                      ? Icons.search_off_rounded
                                      : Icons.search,
                                  size: 19,
                                  color: _searchingShelf
                                      ? tokens.accent
                                      : tokens.inkPrimary,
                                ),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: '书架菜单',
                            child: AppPressInkWell(
                              key: _moreButtonKey,
                              onTap: () => unawaited(_openBookshelfMoreMenu()),
                              borderRadius: BorderRadius.circular(999),
                              child: SizedBox.square(
                                dimension: AppMetrics.tapTarget,
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: 19,
                                  color: tokens.inkPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_searchingShelf)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: FloatingCard(
                    elevated: false,
                    backgroundColor: tokens.cardSurfaceSubtle,
                    borderRadius: 14,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(Icons.search, size: 17, color: tokens.inkMuted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            autofocus: true,
                            onChanged: (value) =>
                                setState(() => _searchQuery = value),
                            decoration: InputDecoration(
                              hintText: '搜索书架书名或作者',
                              hintStyle: TextStyle(
                                color: tokens.inkMuted,
                                fontSize: 13,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                            ),
                            style: TextStyle(
                              color: tokens.inkPrimary,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: tokens.inkMuted,
                          ),
                          onPressed: () {
                            setState(() {
                              if (_searchQuery.isNotEmpty) {
                                _searchController.clear();
                                _searchQuery = '';
                              } else {
                                _searchingShelf = false;
                              }
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.depth != 0) return false;
                  final next = notification.metrics.pixels > 6;
                  if (next != _headerElevated && mounted) {
                    setState(() => _headerElevated = next);
                  }
                  return false;
                },
                child: RefreshIndicator.noSpinner(
                  onRefresh: _handleRefreshAllToc,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: <Widget>[
                      SliverToBoxAdapter(child: SizedBox(height: headerHeight)),
                      if (resume != null)
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            widget.layout == BookshelfLayout.shelf3d ? 10 : 14,
                            16,
                            widget.layout == BookshelfLayout.shelf3d ? 0 : 4,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: widget.layout == BookshelfLayout.shelf3d
                                ? _continueTicketCard(resume)
                                : _continueCard(resume),
                          ),
                        ),
                      if (visibleBooks.isEmpty)
                        _emptyShelf(bottomPadding)
                      else if (widget.layout == BookshelfLayout.shelf3d)
                        SliverLayoutBuilder(
                          builder: (context, constraints) {
                            final minHeight =
                                (constraints.remainingPaintExtent -
                                        bottomPadding)
                                    .clamp(0.0, double.infinity);
                            return SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: 2,
                                  bottom: bottomPadding + 16,
                                ),
                                child: ConstrainedBox(
                                  constraints:
                                      BoxConstraints(minHeight: minHeight),
                                  child: Align(
                                    alignment: const Alignment(0, -0.35),
                                    child: ArchiveShelfCarousel(
                                      books: visibleBooks,
                                      coverBadgeLabel: _coverBadgeLabel,
                                      onOpenFromCover: (book, origin) =>
                                          _batchMode
                                              ? _toggleSelectBook(book.id)
                                              : _openCover(book, origin),
                                      onOpenBookInfo: widget.onOpenBookInfo,
                                      onLongPressBook: _showBookActions,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      else if (widget.layout == BookshelfLayout.grid)
                        SliverPadding(
                          padding:
                              EdgeInsets.fromLTRB(14, 12, 14, bottomPadding),
                          sliver: SliverLayoutBuilder(
                            builder: (context, constraints) {
                              final wideCols = constraints.crossAxisExtent >= 680
                                  ? 5
                                  : widget.gridColumns;
                              return SliverGrid(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: wideCols,
                                  mainAxisSpacing: 10,
                                  crossAxisSpacing: 10,
                                  childAspectRatio: 0.62,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) =>
                                      _buildGridCard(visibleBooks[index]),
                                  childCount: visibleBooks.length,
                                ),
                              );
                            },
                          ),
                        )
                      else
                        SliverPadding(
                          padding:
                              EdgeInsets.fromLTRB(14, 12, 14, bottomPadding),
                          sliver: SliverLayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.crossAxisExtent >= 600) {
                                return SliverGrid(
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 10,
                                    crossAxisSpacing: 10,
                                    mainAxisExtent: 118,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) =>
                                        _buildListCard(visibleBooks[index]),
                                    childCount: visibleBooks.length,
                                  ),
                                );
                              }
                              return SliverList.separated(
                                itemCount: visibleBooks.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) =>
                                    _buildListCard(visibleBooks[index]),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: headerBar,
              ),
            ],
          ),
        ),
        if (_batchMode)
          ClipRect(
            child: BackdropFilter(
              enabled: isLiquid,
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  MediaQuery.paddingOf(context).bottom +
                      AdaptiveShell.floatingDockReserveHeight +
                      8,
                ),
                decoration: BoxDecoration(
                  color: isLiquid
                      ? tokens.cardSurface.withValues(alpha: 0.56)
                      : tokens.cardSurface,
                  border: Border(
                    top: BorderSide(
                      color: isLiquid
                          ? Colors.white.withValues(alpha: 0.28)
                          : tokens.hairlineBorder,
                      width: tokens.hairlineWidth,
                    ),
                  ),
                ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('已选 ${_selectedBookIds.length}'),
                MinimalPill(
                  label: '全选',
                  onTap: () => setState(() {
                    _selectedBookIds.addAll(visibleBooks.map((b) => b.id));
                  }),
                ),
                if (widget.onUpdateBook != null)
                  MinimalPill(
                    label: '分组',
                    onTap: _selectedBookIds.isEmpty
                        ? null
                        : () => unawaited(_batchMoveGroup()),
                  ),
                if (widget.onDeleteBook != null)
                  MinimalPill(
                    label: '删除',
                    onTap: _selectedBookIds.isEmpty
                        ? null
                        : () => unawaited(_batchDeleteBooks()),
                  ),
                MinimalPill(
                  label: '完成',
                  selected: true,
                  onTap: () => setState(() {
                    _batchMode = false;
                    _selectedBookIds.clear();
                  }),
                ),
              ],
            ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _emptyShelf(double bottomPadding) {
    if (widget.books.isEmpty) {
      return BookEmptyGuide(
        bottomPadding: bottomPadding,
        illustrationIcon: Icons.bookmark_outline_rounded,
        title: '书架暂无书籍',
        message: '导入本地 TXT 或 EPUB 文件，或添加书源后搜索喜欢的书。',
        action: '添加本地书籍',
        icon: Icons.add_rounded,
        onTap: widget.onImportLocalBook,
        secondary: widget.onOpenSources == null
            ? null
            : TextButton.icon(
                onPressed: widget.onOpenSources,
                icon: const Icon(Icons.extension_outlined, size: 19),
                label: const Text('书源管理'),
              ),
      );
    }
    final searching = _searchQuery.trim().isNotEmpty;
    return BookEmptyGuide(
      bottomPadding: bottomPadding,
      illustrationIcon: searching ? Icons.search_rounded : Icons.folder_outlined,
      title: searching ? '未找到匹配的书架书籍' : '当前分组暂无书籍',
      message: searching ? '试试其他书名或作者，或返回全部书籍。' : '试试其他分组，或返回全部书籍。',
      action: '显示全部书籍',
      icon: Icons.library_books_outlined,
      onTap: () => setState(() {
        _activeFilterId = BookGroup.secondaryAll;
        _searchController.clear();
        _searchQuery = '';
        _searchingShelf = false;
      }),
    );
  }

  ShelfCoverOrigin? _resumeOrigin;

  Book? _lastReadBook(List<Book> books) {
    if (!widget.libraryReading.showContinueReading ||
        _batchMode ||
        _searchingShelf ||
        _activeFilterId != BookGroup.secondaryAll ||
        books.isEmpty ||
        widget.recentRecords.isEmpty) {
      return null;
    }
    // Importing an online book can also set lastReadAtEpochMs.
    final byId = {for (final book in books) book.id: book};
    Book? latest;
    var last = 0;
    for (final record in widget.recentRecords) {
      final book = byId[record.bookId];
      if (book != null && record.lastReadAtEpochMs > last) {
        last = record.lastReadAtEpochMs;
        latest = book;
      }
    }
    return latest;
  }

  Widget _continueTicketCard(Book book) {
    if (_resumeOrigin?.bookId != book.id) {
      _resumeOrigin = ShelfCoverOrigin(book.id);
    }
    final origin = _resumeOrigin!;
    final tokens = context.tokens;
    final progress = book.progress.clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    final chapter = book.currentChapterTitle.trim();
    final subtitle = chapter.isNotEmpty
        ? chapter
        : (book.author.trim().isNotEmpty ? book.author.trim() : '继续阅读');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final spineEdgeColor =
        isDark ? const Color(0xFF2B2B2E) : const Color(0xFFE7E6E1);

    return FloatingCard(
      key: const ValueKey('shelf-continue-reading'),
      elevated: true,
      borderRadius: 18,
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      onTap: () => _openCover(book, origin),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            width: 40,
            height: 50,
            child: Center(
              child: Transform(
                alignment: Alignment.centerLeft,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0025)
                  ..rotateY(-0.34)
                  ..rotateZ(-0.05),
                child: Container(
                  width: 34,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(
                      color: tokens.hairlineBorder,
                      width: 0.7,
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: spineEdgeColor,
                        offset: const Offset(-2.5, 2.2),
                      ),
                      BoxShadow(
                        color: tokens.shadowColor.withValues(
                          alpha: isDark ? 0.55 : 0.24,
                        ),
                        blurRadius: 10,
                        offset: const Offset(3, 5),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2.5),
                    child: origin.wrap(
                      MinimalBookCover(
                        title: book.title,
                        author: book.author,
                        coverUrl: book.effectiveCoverUrl,
                        local: book.isLocal,
                        compact: true,
                        showMediaBadge: false,
                        mediaLabel: '',
                        borderRadius: 0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'LAST READ',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w500,
                        color: tokens.inkMuted,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$percent%',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.inkPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: tokens.inkPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.2,
                          color: tokens.inkMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 2.5,
                          color: tokens.inkPrimary,
                          backgroundColor: tokens.hairlineBorder,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Icon(
            Icons.arrow_forward_rounded,
            size: 18,
            color: tokens.inkPrimary,
          ),
        ],
      ),
    );
  }

  Widget _continueCard(Book book) {
    // The same book can simultaneously be visible in the grid below.
    if (_resumeOrigin?.bookId != book.id) {
      _resumeOrigin = ShelfCoverOrigin(book.id);
    }
    final origin = _resumeOrigin!;
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final progress = book.progress.clamp(0.0, 1.0);
    final percent = (progress * 100).round();
    final chapter = book.currentChapterTitle.trim();
    return FloatingCard(
      key: const ValueKey('shelf-continue-reading'),
      elevated: false,
      padding: const EdgeInsets.all(14),
      onTap: () => _openCover(book, origin),
      child: Row(
        children: [
          SizedBox(
            width: 62,
            height: 88,
            child: origin.wrap(
              MinimalBookCover(
                title: book.title,
                author: book.author,
                coverUrl: book.effectiveCoverUrl,
                local: book.isLocal,
                compact: true,
                showMediaBadge: false,
                mediaLabel: '',
                borderRadius: 7,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.bookmark_rounded,
                      size: 15,
                      color: tokens.accent,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '继续阅读',
                        style: text.labelMedium?.copyWith(
                          color: tokens.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: tokens.accent,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleMedium,
                ),
                if (chapter.isNotEmpty || book.author.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    chapter.isNotEmpty ? chapter : book.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall,
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(4),
                        color: tokens.accent,
                        backgroundColor: tokens.accentSoft,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('$percent%', style: text.labelMedium),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  final _origins = <String, ShelfCoverOrigin>{};

  ShelfCoverOrigin _origin(Book book) =>
      _origins.putIfAbsent(book.id, () => ShelfCoverOrigin(book.id));

  void _openCover(Book book, ShelfCoverOrigin origin) {
    final open = widget.onOpenFromCover;
    if (open == null) return widget.onOpenBook(book);
    open(book, origin);
  }

  Widget _buildGridCard(Book book) {
    final origin = _origin(book);
    final tokens = context.tokens;
    final selected = _batchMode && _selectedBookIds.contains(book.id);
    final unreadCount = (book.totalChapters - 1 - book.currentChapterIndex)
        .clamp(0, 9999);
    final onAccent =
        ThemeData.estimateBrightnessForColor(tokens.accent) == Brightness.dark
        ? Colors.white
        : const Color(0xFF111111);
    final badgeBg = unreadCount > 20
        ? tokens.accent.withValues(alpha: 0.94)
        : const Color(0xC2141414);
    final badgeFg = unreadCount > 20 ? onAccent : Colors.white;

    return FloatingCard(
      padding: EdgeInsets.zero,
      borderRadius: AppMetrics.compactRadius,
      onTap: () => _batchMode
          ? _toggleSelectBook(book.id)
          : _openCover(book, origin),
      onLongPress: () => _showBookActions(book),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: origin.wrap(Stack(
              fit: StackFit.expand,
              children: <Widget>[
                MinimalBookCover(
                  title: book.title,
                  author: book.author,
                  mediaLabel: _coverBadgeLabel(book),
                  coverUrl: book.effectiveCoverUrl,
                  local: book.isLocal,
                  compact: true,
                  borderRadius: 0,
                  showMediaBadge: false,
                ),
                if (_batchMode)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: selected ? tokens.accent : Colors.white,
                    ),
                  ),
                Positioned(
                  top: 5,
                  left: 5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.accent.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      _coverBadgeLabel(book),
                      style: TextStyle(
                        color: onAccent,
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (_refreshingBookId == book.id)
                  Positioned(top: 5, right: 5, child: _tocBadge(book))
                else if (unreadCount > 0)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        unreadCount > 99 ? '99+' : '$unreadCount',
                        style: TextStyle(
                          color: badgeFg,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            )),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Text(
              book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: tokens.inkPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListCard(Book book) {
    final origin = _origin(book);
    final tokens = context.tokens;
    final unreadCount = (book.totalChapters - 1 - book.currentChapterIndex)
        .clamp(0, 9999);
    final onAccent =
        ThemeData.estimateBrightnessForColor(tokens.accent) == Brightness.dark
        ? Colors.white
        : const Color(0xFF111111);
    final authorChapters = book.author.isEmpty
        ? '共${book.totalChapters}章'
        : '${book.author}  共${book.totalChapters}章';

    return FloatingCard(
      padding: const EdgeInsets.all(10),
      onTap: () => _batchMode
          ? _toggleSelectBook(book.id)
          : _openCover(book, origin),
      onLongPress: () => _showBookActions(book),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          if (_batchMode) ...<Widget>[
            Icon(
              _selectedBookIds.contains(book.id)
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: _selectedBookIds.contains(book.id)
                  ? tokens.accent
                  : tokens.inkMuted,
            ),
            const SizedBox(width: 8),
          ],
          SizedBox(
            width: 66,
            height: 92,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: origin.wrap(Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  MinimalBookCover(
                    title: book.title,
                    author: book.author,
                    mediaLabel: _coverBadgeLabel(book),
                    coverUrl: book.effectiveCoverUrl,
                    local: book.isLocal,
                    compact: true,
                    borderRadius: 0,
                    showMediaBadge: false,
                  ),
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accent.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _coverBadgeLabel(book),
                        style: TextStyle(
                          color: onAccent,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              )),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (_refreshingBookId == book.id) ...<Widget>[
                      const SizedBox(width: 6),
                      _tocBadge(book),
                    ] else if (unreadCount > 0) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: tokens.accent.withValues(alpha: 0.35),
                            width: tokens.hairlineWidth,
                          ),
                        ),
                        child: Text(
                          unreadCount > 99 ? '99+' : '$unreadCount',
                          style: TextStyle(
                            color: tokens.accent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  authorChapters,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkSecondary,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  book.currentChapterTitle.isEmpty
                      ? '已读: 尚未开始阅读'
                      : '已读: ${book.currentChapterTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkMuted,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '来源: ${book.isLocal ? '本地文件' : book.originName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkMuted,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatLatestLine(book),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkMuted,
                    fontSize: 11.5,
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

class _EditBookSheetBody extends StatefulWidget {
  const _EditBookSheetBody({
    required this.book,
    required this.onSave,
  });

  final Book book;
  final Future<void> Function(Book updated) onSave;

  @override
  State<_EditBookSheetBody> createState() => _EditBookSheetBodyState();
}

class _EditBookSheetBodyState extends State<_EditBookSheetBody> {
  late final TextEditingController _titleController =
      TextEditingController(text: widget.book.title);
  late final TextEditingController _authorController =
      TextEditingController(text: widget.book.author);
  late final TextEditingController _coverController =
      TextEditingController(text: widget.book.coverUrl ?? '');
  late final TextEditingController _introController =
      TextEditingController(text: widget.book.intro);

  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _authorController.dispose();
    _coverController.dispose();
    _introController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final nextTitle = _titleController.text.trim();
    if (nextTitle.isEmpty || _saving) {
      return;
    }
    setState(() => _saving = true);
    final nextCover = _coverController.text.trim();
    final updated = widget.book.copyWith(
      title: nextTitle,
      author: _authorController.text.trim(),
      coverUrl: nextCover,
      intro: _introController.text.trim(),
    );
    try {
      await widget.onSave(updated);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    Widget buildField(
      String label,
      TextEditingController controller, {
      int maxLines = 1,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              color: tokens.inkSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          FloatingCard(
            elevated: false,
            backgroundColor: tokens.cardSurfaceSubtle,
            borderRadius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: TextField(
              controller: controller,
              maxLines: maxLines,
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
              ),
              style: TextStyle(color: tokens.inkPrimary, fontSize: 13.5),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        buildField('书名', _titleController),
        const SizedBox(height: 10),
        buildField('作者', _authorController),
        const SizedBox(height: 10),
        buildField('封面链接', _coverController),
        if (widget.book.hasCustomCover) ...<Widget>[
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Icon(
                Icons.info_outline_rounded,
                size: 13.5,
                color: tokens.inkMuted,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '当前已单独设置自定义封面，优先级高于此处链接',
                  style: TextStyle(color: tokens.inkMuted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        buildField('简介', _introController, maxLines: 3),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerRight,
          child: MinimalPill(
            label: _saving ? '保存中...' : '保存修改',
            selected: true,
            onTap: _saving ? null : _save,
          ),
        ),
      ],
    );
  }
}

class _GroupManageSheetBody extends StatefulWidget {
  const _GroupManageSheetBody({
    required this.groups,
    this.onCreateGroup,
    this.onDeleteGroup,
  });

  final List<BookGroup> groups;
  final Future<void> Function(String name)? onCreateGroup;
  final Future<void> Function(String groupId)? onDeleteGroup;

  @override
  State<_GroupManageSheetBody> createState() => _GroupManageSheetBodyState();
}

class _GroupManageSheetBodyState extends State<_GroupManageSheetBody> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || widget.onCreateGroup == null) {
      return;
    }
    _nameController.clear();
    await widget.onCreateGroup!(name);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: FloatingCard(
                elevated: false,
                backgroundColor: tokens.cardSurfaceSubtle,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                borderRadius: 12,
                child: TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: '输入新分组名称',
                    hintStyle: TextStyle(color: tokens.inkMuted, fontSize: 13),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                  style: TextStyle(color: tokens.inkPrimary, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(width: 8),
            MinimalPill(
              label: '新建',
              selected: true,
              onTap: _add,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '暂无自定义分组',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          ...widget.groups.map(
            (group) => MinimalSettingRow(
              title: group.name,
              trailing: widget.onDeleteGroup == null
                  ? null
                  : IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: tokens.inkMuted,
                      ),
                      onPressed: () {
                        unawaited(widget.onDeleteGroup!(group.id));
                        Navigator.of(context).pop();
                      },
                    ),
            ),
          ),
      ],
    );
  }
}
