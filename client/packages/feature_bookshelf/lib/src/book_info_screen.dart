import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class BookInfoScreen extends StatefulWidget {
  const BookInfoScreen({
    super.key,
    required this.initialBook,
    required this.initialChapters,
    required this.isInBookshelf,
    this.savedBook,
    this.initialCandidates = const <BookSourceCandidate>[],
    this.onRefreshDetail,
    this.onLoadCandidates,
    this.onSwitchSource,
    this.onAddToBookshelf,
    this.onRemoveFromBookshelf,
    this.onStartReading,
    this.onDownload,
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
  final Future<String?> Function(
    Book book,
    List<BookChapter> chapters,
    ValueChanged<({int completed, int total})> onProgress,
    bool Function() isCancelled,
  )?
  onDownload;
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
  bool _downloading = false;
  bool _cancelDownload = false;
  ({int completed, int total})? _downloadProgress;
  String? _downloadMessage;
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
        _chapters = refreshed.chapters;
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
    if (_book.isLocal || _choosingSource || _downloading) return;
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
    if (switcher == null || _downloading) {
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
        _downloadMessage = null;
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
      if (mounted) {
        setState(() => _inBookshelf = true);
      }
    } finally {
      if (mounted) {
        setState(() => _busyAction = false);
      }
    }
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

  Future<void> _downloadBook() async {
    final download = widget.onDownload;
    if (download == null || _downloading) return;
    setState(() {
      _downloading = true;
      _cancelDownload = false;
      _downloadProgress = null;
      _downloadMessage = null;
    });

    try {
      final path = await download(_book, _chapters, (progress) {
        if (mounted && !_cancelDownload) {
          setState(() => _downloadProgress = progress);
        }
      }, () => !mounted || _cancelDownload);
      if (!mounted) return;
      setState(() => _downloadMessage = path == null ? '下载已取消' : '已下载：$path');
    } catch (error) {
      if (mounted) setState(() => _downloadMessage = '下载失败：$error');
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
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
                            coverUrl: _book.coverUrl,
                            width: 96,
                            height: 130,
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
                                    onTap: _downloading
                                        ? null
                                        : _openChangeSourceSheet,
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
                          if (widget.onDownload != null &&
                              !_book.isLocal &&
                              _book.mediaType == BookMediaType.text) ...[
                            const HairlineDivider(),
                            MinimalSettingRow(
                              icon: Icons.download_outlined,
                              title: '下载书籍',
                              subtitle: _downloading
                                  ? _cancelDownload
                                        ? '正在取消…'
                                        : _downloadProgress == null
                                        ? '正在获取目录…'
                                        : '${_downloadProgress!.completed} / ${_downloadProgress!.total} 章'
                                  : _downloadMessage ?? '保存当前目录中的章节为 TXT',
                              trailing: _downloading
                                  ? TextButton(
                                      onPressed: _cancelDownload
                                          ? null
                                          : () => setState(
                                              () => _cancelDownload = true,
                                            ),
                                      child: const Text('取消'),
                                    )
                                  : null,
                              onTap: _downloading || _loadingDetail
                                  ? null
                                  : _downloadBook,
                            ),
                            if (_downloading)
                              LinearProgressIndicator(
                                value: _downloadProgress == null
                                    ? null
                                    : _downloadProgress!.completed /
                                          _downloadProgress!.total,
                              ),
                          ],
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
