import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class BookInfoScreen extends StatefulWidget {
  const BookInfoScreen({
    super.key,
    required this.initialBook,
    required this.initialChapters,
    required this.isInBookshelf,
    this.savedBook,
    this.userGroups = const <BookGroup>[],
    this.initialCandidates = const <BookSourceCandidate>[],
    this.onRefreshDetail,
    this.onLoadCandidates,
    this.onSwitchSource,
    this.onAddToBookshelf,
    this.onRemoveFromBookshelf,
    this.onUpdateBook,
    this.onLoadBookReadRecords,
    this.onStartReading,
    this.onLoadAnnotations,
    this.onSelectBookmark,
    this.onDeleteBookmark,
    this.onSelectHighlight,
    this.onEditHighlight,
    this.onDeleteHighlight,
    this.onVerifyInWebView,
    this.initialError,
    this.initialChallengeUrl,
    this.initialChallengeHeaders = const <String, String>{},
    this.autoOpenChangeSource = false,
  });

  final Book initialBook;
  final List<BookChapter> initialChapters;
  final bool isInBookshelf;
  final Book? savedBook;
  final List<BookGroup> userGroups;
  final List<BookSourceCandidate> initialCandidates;
  final Future<({Book book, List<BookChapter> chapters})> Function(Book book)?
  onRefreshDetail;
  final Future<List<BookSourceCandidate>> Function(Book book)? onLoadCandidates;
  final Future<({Book book, List<BookChapter> chapters})> Function(
    Book currentBook,
    BookSourceCandidate candidate,
  )?
  onSwitchSource;
  final Future<void> Function(Book book, List<BookChapter> chapters)?
  onAddToBookshelf;
  final Future<void> Function(Book book)? onRemoveFromBookshelf;
  final Future<void> Function(Book book)? onUpdateBook;
  final Future<({ReadRecord? record, List<ReadSession> sessions})> Function(
    Book book,
  )?
  onLoadBookReadRecords;
  final Future<void> Function(
    Book book,
    List<BookChapter> chapters, {
    int? chapterIndex,
  })?
  onStartReading;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )?
  onVerifyInWebView;
  final Future<({List<Bookmark> bookmarks, List<ReadingHighlight> highlights})>
  Function(Book book)?
  onLoadAnnotations;
  final ValueChanged<Bookmark>? onSelectBookmark;
  final void Function(Book book, String id)? onDeleteBookmark;
  final ValueChanged<ReadingHighlight>? onSelectHighlight;
  final Future<void> Function(ReadingHighlight highlight)? onEditHighlight;
  final void Function(Book book, String id)? onDeleteHighlight;
  final String? initialError;
  final String? initialChallengeUrl;
  final Map<String, String> initialChallengeHeaders;
  final bool autoOpenChangeSource;

  @override
  State<BookInfoScreen> createState() => _BookInfoScreenState();
}

class _BookInfoScreenState extends State<BookInfoScreen> {
  late Book _book;
  late List<BookChapter> _chapters;
  late bool _inBookshelf;

  bool _loadingDetail = false;
  bool _verifyingWebView = false;
  bool _busyAction = false;
  bool _choosingSource = false;
  String? _errorText;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};

  @override
  void initState() {
    super.initState();
    _book = _withSavedProgress(widget.initialBook);
    _chapters = widget.initialChapters;
    _inBookshelf = widget.isInBookshelf;
    _errorText = widget.initialError;
    _challengeUrl = widget.initialChallengeUrl;
    _challengeHeaders = widget.initialChallengeHeaders;

    if (_challengeUrl != null && widget.onVerifyInWebView != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_verifyAndRefresh());
        }
      });
    } else if (!widget.initialBook.isLocal &&
        _chapters.isEmpty &&
        _errorText == null &&
        _challengeUrl == null &&
        widget.onRefreshDetail != null) {
      unawaited(_refresh());
    }
    if (widget.autoOpenChangeSource && !widget.initialBook.isLocal) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openChangeSourceSheet());
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant BookInfoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isInBookshelf != oldWidget.isInBookshelf) {
      _inBookshelf = widget.isInBookshelf;
    }
    if (widget.savedBook != oldWidget.savedBook) {
      _book = _withSavedProgress(_book);
    }
  }

  Book _withSavedProgress(Book book) {
    final saved = widget.savedBook;
    if (saved == null || saved.id != book.id) {
      return book;
    }
    return book.copyWith(
      mediaType: saved.mediaType,
      groupId: saved.groupId,
      currentChapterIndex: saved.currentChapterIndex,
      currentChapterTitle: saved.currentChapterTitle,
      currentPageIndex: saved.currentPageIndex,
      progress: saved.progress,
      lastReadAtEpochMs: saved.lastReadAtEpochMs,
      readTimeMs: saved.readTimeMs,
    );
  }

  // Online book discovery also sets lastReadAtEpochMs before any reading.
  bool get _hasReadingProgress =>
      _book.readTimeMs > 0 ||
      _book.currentChapterIndex > 0 ||
      _book.currentPageIndex > 0 ||
      _book.progress > 0;

  String get _readingPosition {
    final index = _book.currentChapterIndex;
    if (!_hasReadingProgress || index < 0) {
      return '尚未开始阅读';
    }
    final catalogTitle = index < _chapters.length
        ? _chapters[index].title.trim()
        : '';
    final chapterTitle = catalogTitle.isEmpty
        ? _book.currentChapterTitle.trim()
        : catalogTitle;
    return _chapterLabel(index + 1, chapterTitle);
  }

  int get _chapterCount => _chapters.isNotEmpty
      ? _chapters.length
      : (_book.totalChapters > 1 ? _book.totalChapters : 0);

  String get _latestChapter {
    final metadataTitle = _book.latestChapterTitle.trim();
    final title = metadataTitle.isNotEmpty
        ? metadataTitle
        : _chapters.isNotEmpty
        ? _chapters.last.title.trim()
        : '';
    if (_chapterCount == 0) {
      return title.isEmpty ? '暂无章节' : _displayChapterTitle(title);
    }
    return _chapterLabel(_chapterCount, title);
  }

  static final _chapterMarker = RegExp(
    r'(^|[\s（(【\[·｜|:：])第\s*([0-9０-９〇零一二三四五六七八九十百千万两]+)\s*([章节回话集])',
  );

  String _displayChapterTitle(String title) {
    final trimmed = title.trim();
    final first = _chapterMarker.firstMatch(trimmed);
    if (first == null || first.group(1)!.isNotEmpty) return trimmed;

    // Some sources join two title snippets. Remove only an identical
    // chapter marker, leaving the rest of both snippets untouched.
    final duplicate = RegExp(
      r'\s+第\s*' +
          RegExp.escape(first.group(2)!) +
          r'\s*' +
          RegExp.escape(first.group(3)!) +
          r'(?=\s|$)',
    );
    final prefix = trimmed.substring(0, first.end);
    final rest = trimmed.substring(first.end).replaceAll(duplicate, '');
    return '$prefix$rest';
  }

  String _chapterLabel(int number, String title) {
    final chapterNumber = '第 $number 章';
    final displayTitle = _displayChapterTitle(title);
    if (displayTitle.isEmpty) return chapterNumber;
    if (_chapterMarker.hasMatch(displayTitle)) return displayTitle;
    return '$chapterNumber · $displayTitle';
  }

  Future<void> _openCatalog() async {
    if (_busyAction) return;
    final book = _book;
    final chapters = _chapters;
    var bookmarks = const <Bookmark>[];
    var highlights = const <ReadingHighlight>[];
    final load = widget.onLoadAnnotations;
    if (load != null) {
      setState(() => _busyAction = true);
      try {
        final annotations = await load(book);
        bookmarks = annotations.bookmarks;
        highlights = annotations.highlights;
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('书签和笔记加载失败，可重新打开目录重试')));
        }
      } finally {
        if (mounted) setState(() => _busyAction = false);
      }
    }
    if (!mounted || !identical(chapters, _chapters)) return;
    final position = _book.currentChapterIndex;
    final currentIndex =
        _hasReadingProgress && position >= 0 && position < chapters.length
        ? chapters[position].index
        : null;
    BookChapter? selected;
    await showChapterTocSheet(
      context: context,
      chapters: chapters,
      bookmarks: bookmarks,
      highlights: highlights,
      onSelectBookmark: widget.onSelectBookmark,
      onDeleteBookmark: widget.onDeleteBookmark == null
          ? null
          : (id) => widget.onDeleteBookmark!(book, id),
      onSelectHighlight: widget.onSelectHighlight,
      onEditHighlight: widget.onEditHighlight,
      onDeleteHighlight: widget.onDeleteHighlight == null
          ? null
          : (id) => widget.onDeleteHighlight!(book, id),
      currentChapterIndex: currentIndex,
      emptyMessage: _loadingDetail
          ? '正在加载目录…'
          : _errorText != null
          ? '目录加载失败，请返回详情页重试或完成验证'
          : '暂无章节目录',
      chapterTitle: (chapter) => _displayChapterTitle(chapter.title),
      onSelectChapter: _busyAction || widget.onStartReading == null
          ? null
          : (chapter) => selected = chapter,
    );
    final chapter = selected;
    if (!mounted || chapter == null || !identical(chapters, _chapters)) {
      return;
    }
    final index = chapters.indexOf(chapter);
    if (index >= 0) await _startReading(index);
  }

  Future<void> _verifyAndRefresh() async {
    final verifier = widget.onVerifyInWebView;
    final url = _challengeUrl;
    if (verifier == null || url == null || _verifyingWebView) {
      return;
    }
    _verifyingWebView = true;
    try {
      final verified = await verifier(
        url,
        '${_book.title} - 人机验证',
        _challengeHeaders,
      );
      if (verified && mounted) {
        setState(() {
          _challengeUrl = null;
          _errorText = null;
        });
        await _refresh(allowAutoVerify: false);
      }
    } finally {
      _verifyingWebView = false;
    }
  }

  Future<void> _refresh({bool allowAutoVerify = true}) async {
    final handler = widget.onRefreshDetail;
    if (handler == null || _loadingDetail) {
      return;
    }
    setState(() {
      _loadingDetail = true;
      _errorText = null;
      _challengeUrl = null;
      _challengeHeaders = const <String, String>{};
    });
    try {
      final refreshed = await handler(_book);
      if (!mounted) {
        return;
      }
      setState(() {
        _book = _withSavedProgress(refreshed.book);
        if (refreshed.chapters.isNotEmpty || _chapters.isEmpty) {
          _chapters = refreshed.chapters;
        }
        _errorText = null;
        _challengeUrl = null;
      });
    } on AntiBotChallengeException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingDetail = false;
        _challengeUrl = error.challengeUrl;
        _challengeHeaders = error.headers;
        _errorText = error.message;
      });
      if (allowAutoVerify && widget.onVerifyInWebView != null) {
        await _verifyAndRefresh();
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _errorText = '刷新详情失败: $error');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('刷新详情失败: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingDetail = false);
      }
    }
  }

  Future<void> _openChangeSourceSheet() async {
    if (_book.isLocal || _choosingSource) return;
    _choosingSource = true;
    final book = _book;
    final loader = widget.onLoadCandidates;
    try {
      final candidate = await showChangeSourceSheet(
        context: context,
        book: book,
        initialCandidates: widget.initialCandidates,
        findCandidates: loader == null ? null : () => loader(book),
      );
      if (!mounted ||
          candidate == null ||
          _book.id != book.id ||
          _book.bookUrl != book.bookUrl ||
          _book.sourceUrl != book.sourceUrl) {
        return;
      }
      await _switchToCandidate(candidate);
    } finally {
      _choosingSource = false;
    }
  }

  Future<void> _switchToCandidate(BookSourceCandidate cand) async {
    final switcher = widget.onSwitchSource;
    if (switcher == null) {
      return;
    }
    setState(() => _loadingDetail = true);
    try {
      final result = await switcher(_book, cand);
      if (!mounted) {
        return;
      }
      setState(() {
        _book = result.book;
        _chapters = result.chapters;
        _errorText = null;
        _challengeUrl = null;
        _challengeHeaders = const <String, String>{};
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('换源失败: $error'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingDetail = false);
      }
    }
  }

  Future<void> _toggleBookshelf() async {
    if (_busyAction) {
      return;
    }
    setState(() => _busyAction = true);
    try {
      if (_inBookshelf) {
        await widget.onRemoveFromBookshelf?.call(_book);
        if (mounted) {
          setState(() => _inBookshelf = false);
        }
      } else {
        await widget.onAddToBookshelf?.call(_book, _chapters);
        if (mounted) {
          setState(() => _inBookshelf = true);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _busyAction = false);
      }
    }
  }

  Future<void> _startReading([int? chapterIndex]) async {
    if (_busyAction) {
      return;
    }
    setState(() => _busyAction = true);
    try {
      await widget.onStartReading?.call(
        _book,
        _chapters,
        chapterIndex: chapterIndex,
      );
    } finally {
      if (mounted) {
        setState(() => _busyAction = false);
      }
    }
  }

  String _mediaTypeLabel(BookMediaType type) {
    switch (type) {
      case BookMediaType.text:
        return '小说';
      case BookMediaType.audio:
        return '有声';
      case BookMediaType.manga:
        return '漫画';
      case BookMediaType.video:
        return '视频';
      case BookMediaType.epub:
        return 'EPUB';
    }
  }

  String get _primaryBookAddress {
    if (_book.bookUrl.trim().isNotEmpty) return _book.bookUrl.trim();
    if (_book.originUrl.trim().isNotEmpty) return _book.originUrl.trim();
    if ((_book.filePath ?? '').trim().isNotEmpty) return _book.filePath!.trim();
    return '';
  }

  Future<void> _updateBookMeta(Book updated) async {
    final updater = widget.onUpdateBook;
    if (updater == null || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      await updater(updated);
      if (mounted) {
        setState(() => _book = updated);
      }
    } finally {
      if (mounted) {
        setState(() => _busyAction = false);
      }
    }
  }

  void _showPickMediaTypeSheet() {
    if (widget.onUpdateBook == null) return;
    const options = <({BookMediaType type, String label})>[
      (type: BookMediaType.text, label: '小说'),
      (type: BookMediaType.audio, label: '有声'),
      (type: BookMediaType.manga, label: '漫画'),
      (type: BookMediaType.video, label: '视频'),
    ];
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '选择书籍类型',
        builder: (sheetContext) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: options.map((opt) {
              return AppChoiceRow(
                label: opt.label,
                selected: _book.mediaType == opt.type,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  if (_book.mediaType != opt.type) {
                    unawaited(
                      _updateBookMeta(_book.copyWith(mediaType: opt.type)),
                    );
                  }
                },
              );
            }).toList(growable: false),
          );
        },
      ),
    );
  }

  void _showPickGroupSheet() {
    if (widget.onUpdateBook == null) return;
    final options = <({String id, String name})>[
      (id: 'default', name: '默认 / 未分组'),
      for (final group in widget.userGroups)
        (id: group.id, name: group.name),
    ];
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '选择分组',
        builder: (sheetContext) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: options.map((opt) {
              return AppChoiceRow(
                label: opt.name,
                selected: _book.groupId == opt.id,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  if (_book.groupId != opt.id) {
                    unawaited(
                      _updateBookMeta(_book.copyWith(groupId: opt.id)),
                    );
                  }
                },
              );
            }).toList(growable: false),
          );
        },
      ),
    );
  }

  void _showBookAddressSheet() {
    final entries = <({String label, String value})>[
      if (_primaryBookAddress.isNotEmpty)
        (label: _book.isLocal ? '本地路径' : '书籍地址', value: _primaryBookAddress),
      if (!_book.isLocal &&
          _book.tocUrl.trim().isNotEmpty &&
          _book.tocUrl.trim() != _primaryBookAddress)
        (label: '目录地址', value: _book.tocUrl.trim()),
      if (!_book.isLocal && _book.sourceUrl.trim().isNotEmpty)
        (label: '书源地址', value: _book.sourceUrl.trim()),
    ];
    final messenger = ScaffoldMessenger.of(context);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '书籍地址',
        builder: (sheetContext) {
          final tokens = sheetContext.tokens;
          if (entries.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                '暂无地址信息',
                style: Theme.of(sheetContext).textTheme.bodyMedium?.copyWith(
                  color: tokens.inkMuted,
                ),
              ),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < entries.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 10),
                FloatingCard(
                  elevated: false,
                  backgroundColor: tokens.cardSurfaceSubtle,
                  borderRadius: 14,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              entries[i].label,
                              style: Theme.of(sheetContext).textTheme.bodySmall
                                  ?.copyWith(color: tokens.inkMuted),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              entries[i].value,
                              style: Theme.of(sheetContext).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '复制${entries[i].label}',
                        onPressed: () {
                          unawaited(
                            Clipboard.setData(
                              ClipboardData(text: entries[i].value),
                            ),
                          );
                          messenger.showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              content: Text('已复制${entries[i].label}'),
                            ),
                          );
                        },
                        icon: Icon(
                          Icons.copy_rounded,
                          size: 18,
                          color: tokens.inkSecondary,
                        ),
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

  String _formatReadTimestamp(int epochMs) {
    if (epochMs <= 0) {
      return '';
    }
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  String _formatSessionDuration(int ms) {
    if (ms <= 0) {
      return '0分钟';
    }
    final totalMinutes = (ms / 60000).floor();
    if (totalMinutes == 0) {
      final seconds = (ms / 1000).round();
      return '$seconds秒';
    }
    if (totalMinutes < 60) {
      return '$totalMinutes分钟';
    }
    final hours = totalMinutes ~/ 60;
    final remMin = totalMinutes % 60;
    if (hours < 24) {
      return remMin == 0 ? '$hours小时' : '$hours小时$remMin分钟';
    }
    final days = hours ~/ 24;
    final remHours = hours % 24;
    return '$days天$remHours小时';
  }

  void _showBookReadRecordsSheet() {
    final loader = widget.onLoadBookReadRecords;
    if (loader == null) return;
    final book = _book;
    Future<({ReadRecord? record, List<ReadSession> sessions})>? load;
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '阅读记录',
        builder: (sheetContext) =>
            FutureBuilder<({ReadRecord? record, List<ReadSession> sessions})>(
              future: load ??= Future.sync(() => loader(book)),
              builder: (context, snapshot) {
                final text = Theme.of(context).textTheme;
                final data = snapshot.data;
                final totalMs = data?.record?.readTimeMs ?? book.readTimeMs;
                final lastReadMs =
                    data?.record?.lastReadAtEpochMs ?? 0;
                final lastRead = _formatReadTimestamp(lastReadMs);
                final sessions = data?.sessions ?? const <ReadSession>[];
                final listHeight =
                    (MediaQuery.sizeOf(context).height * .48).clamp(
                      60.0,
                      420.0,
                    );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(book.title, style: text.titleMedium),
                    const SizedBox(height: 5),
                    Text(
                      '累计阅读 ${_formatSessionDuration(totalMs)}',
                      style: text.bodySmall,
                    ),
                    if (lastRead.isNotEmpty)
                      Text('最近阅读 $lastRead', style: text.bodySmall),
                    const SizedBox(height: 14),
                    if (snapshot.connectionState != ConnectionState.done)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (snapshot.hasError)
                      const Text('读取阅读记录失败，请关闭后重试。')
                    else if (sessions.isEmpty)
                      const Text('暂无本书阅读记录。')
                    else
                      ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: listHeight),
                        child: ListView.separated(
                          primary: false,
                          shrinkWrap: true,
                          itemCount: sessions.length,
                          separatorBuilder: (_, _) => const HairlineDivider(),
                          itemBuilder: (context, index) {
                            final session = sessions[index];
                            return MinimalSettingRow(
                              title: _formatReadTimestamp(
                                session.startedAtEpochMs,
                              ),
                              trailing: MinimalPill(
                                label: _formatSessionDuration(
                                  session.durationMs,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
      ),
    );
  }

  Widget _buildQuickActionTile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    final tokens = context.tokens;
    final enabled = onTap != null;
    final iconColor = enabled ? tokens.inkPrimary : tokens.inkMuted;
    final labelColor = enabled ? tokens.inkPrimary : tokens.inkMuted;
    return Expanded(
      child: AppPressInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 20, color: iconColor),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: labelColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: tokens.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _compactGroupLabel {
    for (final g in widget.userGroups) {
      if (g.id == _book.groupId) {
        return g.name;
      }
    }
    return '未分组';
  }

  Widget _buildQuickActionsRow(BuildContext context) {
    final tokens = context.tokens;
    final items = <Widget>[
      if (_inBookshelf) ...<Widget>[
        _buildQuickActionTile(
          context: context,
          icon: Icons.category_outlined,
          label: '类型',
          value: _mediaTypeLabel(_book.mediaType),
          onTap: widget.onUpdateBook == null ? null : _showPickMediaTypeSheet,
        ),
        _buildQuickActionTile(
          context: context,
          icon: Icons.layers_outlined,
          label: '分组',
          value: _compactGroupLabel,
          onTap: widget.onUpdateBook == null ? null : _showPickGroupSheet,
        ),
      ],
      _buildQuickActionTile(
        context: context,
        icon: Icons.link_rounded,
        label: '书籍地址',
        value: _primaryBookAddress.isEmpty ? '暂无' : '查看/复制',
        onTap: _showBookAddressSheet,
      ),
      _buildQuickActionTile(
        context: context,
        icon: Icons.bar_chart_outlined,
        label: '阅读记录',
        value: '查看',
        onTap: widget.onLoadBookReadRecords == null
            ? null
            : _showBookReadRecordsSheet,
      ),
    ];

    final children = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) {
        children.add(
          Container(
            width: tokens.hairlineWidth,
            height: 32,
            color: tokens.hairlineBorder,
          ),
        );
      }
      children.add(items[i]);
    }

    return FloatingCard(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(children: children),
    );
  }

  String _formatReadTime(int ms) {
    if (ms <= 0) {
      return '未开始';
    }
    final minutes = (ms / 60000).floor();
    if (minutes < 1) {
      return '不足 1 分钟';
    }
    if (minutes < 60) {
      return '$minutes 分钟';
    }
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return rem == 0 ? '$hours 小时' : '$hours 小时 $rem 分钟';
  }

  List<String> get _kindTags {
    if (_book.kind.trim().isEmpty) {
      return const <String>[];
    }
    return _book.kind
        .split(RegExp(r'[,，|/\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(5)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(
        title: const Text('书籍详情'),
        actions: <Widget>[
          if (_loadingDetail)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: tokens.accent,
                ),
              ),
            )
          else if (widget.onRefreshDetail != null && !_book.isLocal)
            IconButton(
              tooltip: '刷新详情',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        notificationPredicate: (_) =>
            widget.onRefreshDetail != null && !_book.isLocal,
        color: tokens.accent,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: <Widget>[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Top detail panel (ll_detail_panel)
                    FloatingCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          MinimalBookCover(
                            title: _book.title,
                            author: _book.author,
                            mediaLabel: _book.mediaType.name.toUpperCase(),
                            coverUrl: _book.effectiveCoverUrl,
                            local: _book.isLocal,
                            width: 96,
                            height: 130,
                            allowUnifiedCover: _inBookshelf ||
                                (BookCoverImageScope.maybeOf(context)
                                        ?.applyUnifiedCoverToUnadded ??
                                    false),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  _book.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _book.author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '阅读时长: ${_formatReadTime(_book.readTimeMs)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (_kindTags.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: _kindTags
                                        .map(
                                          (tag) => MinimalPill(
                                            label: tag,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                          ),
                                        )
                                        .toList(growable: false),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildQuickActionsRow(context),
                    const SizedBox(height: 14),
                    // Book actions and reading progress.
                    FloatingCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Column(
                        children: <Widget>[
                          MinimalSettingRow(
                            icon: Icons.swap_horiz_rounded,
                            title: '来源: ${_book.originName}',
                            trailing: _book.isLocal
                                ? const MinimalPill(label: '本地')
                                : MinimalPill(
                                    label: '换源',
                                    selected: true,
                                    onTap: _openChangeSourceSheet,
                                  ),
                          ),
                          const HairlineDivider(),
                          MinimalSettingRow(
                            icon: Icons.format_list_bulleted_rounded,
                            title: '目录：$_latestChapter',
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _chapterCount == 0
                                      ? '章数未知'
                                      : '共 $_chapterCount 章',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: tokens.inkMuted,
                                ),
                              ],
                            ),
                            onTap: _openCatalog,
                          ),
                          const HairlineDivider(),
                          MinimalSettingRow(
                            icon: Icons.bookmark_outline_rounded,
                            title: '进度：$_readingPosition',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_errorText != null) ...<Widget>[
                      FloatingCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _errorText!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: <Widget>[
                                if (_challengeUrl != null &&
                                    widget.onVerifyInWebView != null)
                                  MinimalPill(
                                    label: '打开 WebView 验证',
                                    icon: Icons.verified_user_outlined,
                                    selected: true,
                                    onTap: _verifyingWebView
                                        ? null
                                        : () => unawaited(_verifyAndRefresh()),
                                  ),
                                MinimalPill(
                                  label: '重试',
                                  selected:
                                      _challengeUrl == null ||
                                      widget.onVerifyInWebView == null,
                                  onTap: _loadingDetail
                                      ? null
                                      : () => unawaited(_refresh()),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    FloatingCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            '简介',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _book.intro.trim().isEmpty
                                ? '暂无简介内容'
                                : _book.intro.trim(),
                            style: Theme.of(
                              context,
                            ).textTheme.bodyMedium?.copyWith(height: 1.65),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: FloatingCard(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _busyAction ||
                              (_inBookshelf
                                  ? widget.onRemoveFromBookshelf == null
                                  : widget.onAddToBookshelf == null)
                          ? null
                          : _toggleBookshelf,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        side: BorderSide(
                          color: tokens.hairlineBorder,
                          width: tokens.hairlineWidth,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(_inBookshelf ? '移出书架' : '放入书架'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busyAction || widget.onStartReading == null
                          ? null
                          : () => _startReading(),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        backgroundColor: tokens.accent,
                        foregroundColor: tokens.cardSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(_hasReadingProgress ? '继续阅读' : '开始阅读'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
