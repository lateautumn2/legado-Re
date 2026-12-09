import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class BookSourceCandidate {
  const BookSourceCandidate({
    required this.bookUrl,
    required this.sourceUrl,
    required this.sourceName,
    this.latestChapter = '',
    this.intro = '',
  });

  final String bookUrl;
  final String sourceUrl;
  final String sourceName;
  final String latestChapter;
  final String intro;
}

class BookInfoScreen extends StatefulWidget {
  const BookInfoScreen({
    super.key,
    required this.initialBook,
    required this.initialChapters,
    required this.isInBookshelf,
    required this.userGroups,
    this.initialCandidates = const <BookSourceCandidate>[],
    this.onRefreshDetail,
    this.onLoadCandidates,
    this.onSwitchSource,
    this.onChangeGroup,
    this.onAddToBookshelf,
    this.onRemoveFromBookshelf,
    this.onStartReading,
    this.onVerifyInWebView,
    this.initialError,
    this.initialChallengeUrl,
    this.initialChallengeHeaders = const <String, String>{},
    this.autoOpenChangeSource = false,
  });

  final Book initialBook;
  final List<BookChapter> initialChapters;
  final bool isInBookshelf;
  final List<BookGroup> userGroups;
  final List<BookSourceCandidate> initialCandidates;
  final Future<({Book book, List<BookChapter> chapters})> Function(Book book)?
      onRefreshDetail;
  final Future<List<BookSourceCandidate>> Function(Book book)? onLoadCandidates;
  final Future<({Book book, List<BookChapter> chapters})> Function(
    Book currentBook,
    BookSourceCandidate candidate,
  )? onSwitchSource;
  final Future<void> Function(Book book, String groupId)? onChangeGroup;
  final Future<void> Function(Book book, List<BookChapter> chapters)?
      onAddToBookshelf;
  final Future<void> Function(Book book)? onRemoveFromBookshelf;
  final Future<void> Function(
    Book book,
    List<BookChapter> chapters, {
    int? chapterIndex,
  })? onStartReading;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onVerifyInWebView;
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
  int _selectedTab = 0; // 0: 简介, 1: 目录
  bool _loadingDetail = false;
  bool _verifyingWebView = false;
  bool _busyAction = false;
  String? _errorText;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};

  @override
  void initState() {
    super.initState();
    _book = widget.initialBook;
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
        _book = refreshed.book;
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

  Future<void> _openGroupPicker() async {
    await showFloatingSheet<void>(
      context: context,
      title: '修改分组',
      builder: (sheetContext) {
        final tokens = sheetContext.tokens;
        final options = <({String id, String name})>[
          (id: 'default', name: '默认'),
          for (final g in widget.userGroups) (id: g.id, name: g.name),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: options.map((opt) {
            final selected = _book.groupId == opt.id;
            return MinimalSettingRow(
              title: opt.name,
              trailing: selected
                  ? Icon(Icons.check_rounded, size: 18, color: tokens.accent)
                  : null,
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final next = _book.copyWith(groupId: opt.id);
                setState(() => _book = next);
                if (widget.onChangeGroup != null && _inBookshelf) {
                  await widget.onChangeGroup!(next, opt.id);
                }
              },
            );
          }).toList(growable: false),
        );
      },
    );
  }

  Future<void> _openChangeSourceSheet() async {
    List<BookSourceCandidate> candidates = widget.initialCandidates;
    if (widget.onLoadCandidates != null) {
      setState(() => _loadingDetail = true);
      try {
        final fetched = await widget.onLoadCandidates!(_book);
        if (fetched.isNotEmpty) {
          candidates = fetched;
        }
      } finally {
        if (mounted) {
          setState(() => _loadingDetail = false);
        }
      }
    }
    if (!mounted) {
      return;
    }

    await showFloatingSheet<void>(
      context: context,
      title: '切换书源 (${candidates.length})',
      builder: (sheetContext) {
        if (candidates.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '未在其他已启用书源中匹配到同名书籍',
              style: Theme.of(sheetContext).textTheme.bodySmall,
            ),
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: candidates.length,
            separatorBuilder: (_, _) => const HairlineDivider(),
            itemBuilder: (context, index) {
              final cand = candidates[index];
              final isCurrent = cand.sourceUrl == _book.sourceUrl ||
                  cand.sourceName == _book.originName;
              return MinimalSettingRow(
                title: cand.sourceName,
                subtitle: cand.latestChapter.isEmpty
                    ? cand.bookUrl
                    : '最新: ${cand.latestChapter}',
                trailing: isCurrent
                    ? const MinimalPill(label: '当前', selected: true)
                    : const MinimalPill(label: '切换'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  await _switchToCandidate(cand);
                },
              );
            },
          ),
        );
      },
    );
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

  String _groupName(String id) {
    for (final g in widget.userGroups) {
      if (g.id == id) {
        return g.name;
      }
    }
    return '默认';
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
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _book.author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _book.latestChapterTitle.isEmpty
                                      ? '共 ${_chapters.length} 章'
                                      : '最新: ${_book.latestChapterTitle}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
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
                    // Middle info panel (ll_info_page: 分组 + 换源)
                    FloatingCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      child: Column(
                        children: <Widget>[
                          MinimalSettingRow(
                            icon: Icons.groups_outlined,
                            title: '分组: ${_groupName(_book.groupId)}',
                            trailing: MinimalPill(
                              label: '换分组',
                              selected: true,
                              onTap: _openGroupPicker,
                            ),
                          ),
                          const HairlineDivider(),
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
                                  selected: _challengeUrl == null ||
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
                    // Bottom detail tabs (简介 / 目录)
                    FloatingCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: MinimalPill(
                                  label: '简介',
                                  selected: _selectedTab == 0,
                                  onTap: () =>
                                      setState(() => _selectedTab = 0),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: MinimalPill(
                                  label: '目录 (${_chapters.length})',
                                  selected: _selectedTab == 1,
                                  onTap: () =>
                                      setState(() => _selectedTab = 1),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (_selectedTab == 0)
                            Text(
                              _book.intro.trim().isEmpty
                                  ? '暂无简介内容'
                                  : _book.intro.trim(),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(height: 1.65),
                            )
                          else if (_chapters.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                _loadingDetail
                                    ? '正在加载目录...'
                                    : (_errorText != null
                                        ? '目录加载失败，请点击上方重试或完成验证'
                                        : '暂无目录数据'),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_selectedTab == 1 && _chapters.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                sliver: SliverList.separated(
                  itemCount: _chapters.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final chapter = _chapters[index];
                    final isCurrent = index == _book.currentChapterIndex;
                    return FloatingCard(
                      elevated: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      backgroundColor: isCurrent
                          ? tokens.accentSoft
                          : tokens.cardSurface,
                      onTap: () => _startReading(index),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              chapter.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isCurrent
                                    ? tokens.accent
                                    : tokens.inkPrimary,
                                fontSize: 13.5,
                                fontWeight: isCurrent
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                          if (isCurrent)
                            const MinimalPill(
                              label: '当前',
                              selected: true,
                              padding: EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          decoration: BoxDecoration(
            color: tokens.cardSurface,
            border: Border(
              top: BorderSide(
                color: tokens.hairlineBorder,
                width: tokens.hairlineWidth,
              ),
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _busyAction ? null : _toggleBookshelf,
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
                  onPressed: _busyAction ? null : () => _startReading(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    backgroundColor: tokens.accent,
                    foregroundColor: tokens.cardSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _book.currentChapterIndex > 0 || _book.progress > 0
                        ? '继续阅读'
                        : '开始阅读',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
