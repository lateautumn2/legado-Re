import 'dart:async';
import 'dart:convert';

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:material_ui/material_ui.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({
    super.key,
    required this.sources,
    required this.onOpenSources,
    this.onOpenSearch,
    this.onResolveExploreKinds,
    this.onSaveSourceVariable,
    this.onExplore,
    this.onVerifyInWebView,
    this.onOpenBookInfo,
  });

  final List<BookSource> sources;
  final VoidCallback onOpenSources;
  final VoidCallback? onOpenSearch;
  final Future<List<ExploreKind>> Function(BookSource source)?
      onResolveExploreKinds;
  final Future<void> Function(BookSource source, String newVariable)?
      onSaveSourceVariable;
  final Future<List<DiscoverSearchBook>> Function(
    BookSource source,
    String exploreUrl,
    int page,
  )? onExplore;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onVerifyInWebView;
  final ValueChanged<DiscoverSearchBook>? onOpenBookInfo;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _ExplorePrimaryGroup {
  const _ExplorePrimaryGroup({
    required this.title,
    required this.children,
  });

  final String title;
  final List<ExploreKind> children;
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  String? _selectedSourceUrl;
  int _selectedPrimaryIdx = 0;
  int _selectedKindIdx = 0;
  int _page = 1;
  bool _loading = false;
  bool _resolvingKinds = false;
  bool _verifyingWebView = false;
  bool _hasMore = false;
  String? _errorText;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};
  final Map<String, ({String key, List<ExploreKind> kinds})> _kindsCache =
      <String, ({String key, List<ExploreKind> kinds})>{};
  String? _lastLoadedKey;
  List<DiscoverSearchBook> _books = const <DiscoverSearchBook>[];

  List<BookSource> get _exploreSources => widget.sources
      .where((s) => s.enabled && s.enabledExplore && s.hasExplore)
      .toList(growable: false);

  BookSource? get _selectedSource {
    final available = _exploreSources;
    if (available.isEmpty) {
      return null;
    }
    for (final s in available) {
      if (s.url == _selectedSourceUrl) {
        return s;
      }
    }
    return available.first;
  }

  String _sourceKey(BookSource source) =>
      '${source.url}|${source.variable}|${source.exploreUrl}';

  ({List<String> banners, List<_ExplorePrimaryGroup> groups}) _partitionKinds(
    BookSource? source,
  ) {
    if (source == null) {
      return (
        banners: const <String>[],
        groups: const <_ExplorePrimaryGroup>[],
      );
    }
    final cached = _kindsCache[source.url];
    final key = _sourceKey(source);
    final raw = (cached != null && cached.key == key)
        ? cached.kinds
        : (source.hasJsExplore
            ? const <ExploreKind>[]
            : BookSource.parseExploreKinds(source.exploreUrl));
    if (raw.isEmpty) {
      return (
        banners: const <String>[],
        groups: const <_ExplorePrimaryGroup>[],
      );
    }
    final hasHeaders = raw.any((k) => !k.hasUrl);
    if (!hasHeaders) {
      return (
        banners: const <String>[],
        groups: <_ExplorePrimaryGroup>[
          _ExplorePrimaryGroup(title: '', children: raw),
        ],
      );
    }

    final banners = <String>[];
    final groups = <_ExplorePrimaryGroup>[];
    var currentTitle = '默认';
    var currentChildren = <ExploreKind>[];
    var seenHeader = false;

    void recordBanner(String title) {
      final clean = title.replaceAll(RegExp(r'^[-─=*]+|[-─=*]+$'), '').trim();
      if (clean.isEmpty) {
        return;
      }
      if (clean != '书库' && banners.length < 2) {
        banners.add(title.trim());
      }
    }

    for (final item in raw) {
      if (!item.hasUrl) {
        if (currentChildren.isNotEmpty) {
          groups.add(
            _ExplorePrimaryGroup(
              title: currentTitle,
              children: currentChildren,
            ),
          );
        } else if (seenHeader) {
          recordBanner(currentTitle);
        }
        seenHeader = true;
        currentTitle = item.title;
        currentChildren = <ExploreKind>[];
      } else {
        currentChildren.add(item);
      }
    }
    if (currentChildren.isNotEmpty) {
      groups.add(
        _ExplorePrimaryGroup(
          title: currentTitle,
          children: currentChildren,
        ),
      );
    } else if (seenHeader) {
      recordBanner(currentTitle);
    }
    return (banners: banners, groups: groups);
  }

  List<_ExplorePrimaryGroup> _buildGroups(BookSource? source) =>
      _partitionKinds(source).groups;

  ExploreKind? _currentKind(List<_ExplorePrimaryGroup> groups) {
    if (groups.isEmpty) {
      return null;
    }
    final pIdx = _selectedPrimaryIdx.clamp(0, groups.length - 1);
    final children = groups[pIdx].children;
    if (children.isEmpty) {
      return null;
    }
    final kIdx = _selectedKindIdx.clamp(0, children.length - 1);
    return children[kIdx];
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadInitialIfReady());
  }

  @override
  void didUpdateWidget(covariant DiscoverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sources != widget.sources) {
      final selected = _selectedSource;
      final currentKey = selected == null ? null : _sourceKey(selected);
      if (selected != null && currentKey != _lastLoadedKey && !_loading) {
        unawaited(_loadInitialIfReady());
      }
    }
  }

  Future<void> _loadInitialIfReady() async {
    final source = _selectedSource;
    if (source == null) {
      return;
    }
    final cacheKey = _sourceKey(source);
    final cached = _kindsCache[source.url];
    if (cached == null || cached.key != cacheKey) {
      if (source.hasJsExplore && widget.onResolveExploreKinds != null) {
        setState(() {
          _resolvingKinds = true;
          _errorText = null;
        });
        try {
          final resolved = await widget.onResolveExploreKinds!(source);
          if (!mounted) {
            return;
          }
          setState(() {
            _kindsCache[source.url] = (key: cacheKey, kinds: resolved);
            _resolvingKinds = false;
            _selectedPrimaryIdx = 0;
            _selectedKindIdx = 0;
          });
        } on AntiBotChallengeException catch (error) {
          if (!mounted) {
            return;
          }
          setState(() {
            _resolvingKinds = false;
            _challengeUrl = error.challengeUrl;
            _challengeHeaders = error.headers;
            _errorText = error.message;
          });
          await _openChallengeWebView(
            url: error.challengeUrl,
            title: '${source.name} - 人机验证',
            headers: error.headers,
            retryInitialIfVerified: true,
          );
          return;
        } catch (error) {
          if (!mounted) {
            return;
          }
          setState(() {
            _resolvingKinds = false;
            _errorText = '发现分类 JS 解析失败: $error';
          });
          return;
        }
      } else {
        setState(() {
          _kindsCache[source.url] = (
            key: cacheKey,
            kinds: BookSource.parseExploreKinds(source.exploreUrl),
          );
          _selectedPrimaryIdx = 0;
          _selectedKindIdx = 0;
        });
      }
    }

    _lastLoadedKey = cacheKey;
    final groups = _buildGroups(source);
    final kind = _currentKind(groups);
    if (kind != null && kind.hasUrl) {
      await _loadExplore(reset: true);
    }
  }

  Future<void> _loadExplore({
    required bool reset,
    bool allowAutoVerify = true,
  }) async {
    final source = _selectedSource;
    final handler = widget.onExplore;
    if (source == null || handler == null) {
      return;
    }
    final groups = _buildGroups(source);
    final kind = _currentKind(groups);
    if (kind == null || !kind.hasUrl) {
      return;
    }

    if (kind.isWebView && widget.onVerifyInWebView != null) {
      final rawUrl = kind.url!.trim();
      final resolvedUrl = rawUrl.startsWith('http://') ||
              rawUrl.startsWith('https://')
          ? rawUrl
          : '${source.url.replaceFirst(RegExp(r'/+$'), '')}/${rawUrl.replaceFirst(RegExp(r'^/+'), '')}';
      await _openChallengeWebView(
        url: resolvedUrl,
        title: kind.title,
        headers: const <String, String>{},
      );
      return;
    }

    final nextPage = reset ? 1 : _page + 1;
    setState(() {
      _loading = true;
      _errorText = null;
      _challengeUrl = null;
      _challengeHeaders = const <String, String>{};
      if (reset) {
        _books = const <DiscoverSearchBook>[];
      }
    });

    try {
      final fetched = await handler(source, kind.url!, nextPage);
      if (!mounted) {
        return;
      }
      setState(() {
        _page = nextPage;
        _books = reset ? fetched : <DiscoverSearchBook>[..._books, ...fetched];
        _hasMore = fetched.isNotEmpty;
        _loading = false;
      });
    } on AntiBotChallengeException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _challengeUrl = error.challengeUrl;
        _challengeHeaders = error.headers;
        _errorText = error.message;
      });
      if (allowAutoVerify && widget.onVerifyInWebView != null) {
        final verified = await _openChallengeWebView(
          url: error.challengeUrl,
          title: '${source.name} - 人机验证',
          headers: error.headers,
        );
        if (verified && mounted) {
          await _loadExplore(reset: reset, allowAutoVerify: false);
        }
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _errorText = '发现加载失败: $error';
      });
    }
  }

  Future<bool> _openChallengeWebView({
    required String url,
    required String title,
    Map<String, String> headers = const <String, String>{},
    bool retryInitialIfVerified = false,
  }) async {
    final verifier = widget.onVerifyInWebView;
    if (verifier == null || _verifyingWebView) {
      return false;
    }
    _verifyingWebView = true;
    try {
      final verified = await verifier(url, title, headers);
      if (verified && mounted) {
        setState(() => _errorText = null);
        if (retryInitialIfVerified) {
          _lastLoadedKey = null;
          await _loadInitialIfReady();
        }
      }
      return verified;
    } finally {
      _verifyingWebView = false;
    }
  }

  void _showSourcePicker() {
    final sources = _exploreSources;
    if (sources.isEmpty) {
      return;
    }
    final selected = _selectedSource;
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '切换发现书源 (${sources.length})',
        builder: (sheetContext) {
          final tokens = sheetContext.tokens;
          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: sources.length,
              separatorBuilder: (_, _) => const HairlineDivider(),
              itemBuilder: (context, index) {
                final item = sources[index];
                final isSelected = selected?.url == item.url;
                return MinimalSettingRow(
                  title: item.name,
                  subtitle: item.isQysg
                      ? '${item.group} - 轻悦时光 WebView 书源'
                      : (item.hasJsExplore
                          ? '${item.group} - JS 脚本发现'
                          : '${item.group} - ${item.url}'),
                  trailing: isSelected
                      ? Icon(Icons.check_rounded, size: 18, color: tokens.accent)
                      : null,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    setState(() {
                      _selectedSourceUrl = item.url;
                      _selectedPrimaryIdx = 0;
                      _selectedKindIdx = 0;
                      _books = const <DiscoverSearchBook>[];
                      _errorText = null;
                      _challengeUrl = null;
                      _challengeHeaders = const <String, String>{};
                    });
                    unawaited(_loadInitialIfReady());
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final sources = _exploreSources;
    final selected = _selectedSource;
    final partitioned = _partitionKinds(selected);
    final banners = partitioned.banners;
    final groups = partitioned.groups;
    final activePrimaryIdx =
        groups.isEmpty ? 0 : _selectedPrimaryIdx.clamp(0, groups.length - 1);
    final secondaryKinds = groups.isEmpty
        ? const <ExploreKind>[]
        : groups[activePrimaryIdx].children;
    final showPrimaryBar =
        groups.length > 1 || (groups.length == 1 && groups.first.title.isNotEmpty);
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: InkWell(
                        onTap: sources.isEmpty ? null : _showSourcePicker,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  selected?.name ?? '发现',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              if (sources.isNotEmpty) ...<Widget>[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 22,
                                  color: tokens.inkPrimary,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (selected != null)
                    IconButton(
                      tooltip: '刷新当前分类',
                      onPressed: _loading
                          ? null
                          : () {
                              _kindsCache.remove(selected.url);
                              _lastLoadedKey = null;
                              unawaited(_loadInitialIfReady());
                            },
                      icon: Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: tokens.inkPrimary,
                      ),
                    ),
                  if (selected != null && widget.onSaveSourceVariable != null)
                    IconButton(
                      tooltip: '发现页管理',
                      onPressed: () => _openDiscoverConfigSheet(selected),
                      icon: Icon(
                        Icons.tune_rounded,
                        size: 20,
                        color: tokens.inkPrimary,
                      ),
                    ),
                  IconButton(
                    tooltip: '书源管理',
                    onPressed: widget.onOpenSources,
                    icon: Icon(
                      Icons.extension_outlined,
                      size: 20,
                      color: tokens.inkPrimary,
                    ),
                  ),
                ],
              ),
              if (banners.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  banners.first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                      ),
                ),
              ],
              if (showPrimaryBar) ...<Widget>[
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: groups.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => MinimalPill(
                      label: groups[index].title,
                      selected: activePrimaryIdx == index,
                      onTap: () {
                        setState(() {
                          _selectedPrimaryIdx = index;
                          _selectedKindIdx = 0;
                        });
                        unawaited(_loadExplore(reset: true));
                      },
                    ),
                  ),
                ),
              ],
              if (secondaryKinds.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                SizedBox(
                  height: 32,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: secondaryKinds.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final kind = secondaryKinds[index];
                      final activeKindIdx = _selectedKindIdx.clamp(
                        0,
                        secondaryKinds.length - 1,
                      );
                      return MinimalPill(
                        label: kind.title,
                        selected: activeKindIdx == index,
                        onTap: () {
                          setState(() => _selectedKindIdx = index);
                          unawaited(_loadExplore(reset: true));
                        },
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        const HairlineDivider(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _loadExplore(reset: true),
            color: tokens.accent,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                if (selected == null)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                    sliver: SliverToBoxAdapter(
                      child: FloatingCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '暂无可用发现书源',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '请前往「我的 -> 书源管理」导入包含 exploreUrl 的 Legado 书源，或使用底部搜索栏查找书籍。',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 16),
                            MinimalPill(
                              label: '前往书源管理',
                              icon: Icons.extension_outlined,
                              selected: true,
                              onTap: widget.onOpenSources,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (selected.hasJsExplore &&
                    groups.isEmpty &&
                    !_resolvingKinds &&
                    _errorText == null)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                    sliver: SliverToBoxAdapter(
                      child: FloatingCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '该 JS 发现分类为空',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '「${selected.name}」的动态发现脚本未返回可用分类，可点击右上角「发现页管理」调整变量或切换其他书源。',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              children: <Widget>[
                                MinimalPill(
                                  label: '切换书源',
                                  selected: true,
                                  onTap: _showSourcePicker,
                                ),
                                if (widget.onOpenSearch != null)
                                  MinimalPill(
                                    label: '去搜索',
                                    icon: Icons.search_rounded,
                                    onTap: widget.onOpenSearch,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if ((_loading || _resolvingKinds) && _books.isEmpty)
                  const SliverPadding(
                    padding: EdgeInsets.only(top: 64),
                    sliver: SliverToBoxAdapter(
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (_errorText != null && _books.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                    sliver: SliverToBoxAdapter(
                      child: FloatingCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _errorText!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 12),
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
                                    onTap: () async {
                                      final ok = await _openChallengeWebView(
                                        url: _challengeUrl!,
                                        title: '${selected.name} - 人机验证',
                                        headers: _challengeHeaders,
                                      );
                                      if (ok && mounted) {
                                        await _loadExplore(
                                          reset: true,
                                          allowAutoVerify: false,
                                        );
                                      }
                                    },
                                  ),
                                MinimalPill(
                                  label: '重试',
                                  selected: _challengeUrl == null ||
                                      widget.onVerifyInWebView == null,
                                  onTap: () => _loadExplore(reset: true),
                                ),
                                if (sources.length > 1)
                                  MinimalPill(
                                    label: '切换书源',
                                    onTap: _showSourcePicker,
                                  ),
                                if (widget.onSaveSourceVariable != null)
                                  MinimalPill(
                                    label: '发现页管理',
                                    onTap: () =>
                                        _openDiscoverConfigSheet(selected),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (_books.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                    sliver: SliverToBoxAdapter(
                      child: FloatingCard(
                        child: Text(
                          '当前分类暂无发现结果，可点击上方分类标签或下拉刷新。',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                  )
                else ...<Widget>[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                    sliver: SliverList.separated(
                      itemCount: _books.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _buildExploreBookCard(_books[index]),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, bottomPadding),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: _loading
                            ? const CircularProgressIndicator()
                            : (_hasMore
                                ? MinimalPill(
                                    label: '加载下一页 (第 ${_page + 1} 页)',
                                    onTap: () => _loadExplore(reset: false),
                                  )
                                : Text(
                                    '已加载全部结果',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  )),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _openDiscoverConfigSheet(BookSource source) {
    final rowItems = BookSource.parseLoginUi(source.loginUi);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '发现页管理',
        builder: (sheetContext) => _DiscoverVariableSheetBody(
          source: source,
          rowItems: rowItems,
          onOpenWebView: widget.onVerifyInWebView == null
              ? null
              : () async {
                  Navigator.of(sheetContext).pop();
                  final target = (source.loginUrl != null &&
                          source.loginUrl!.trim().startsWith('http'))
                      ? source.loginUrl!.trim()
                      : (_challengeUrl ?? source.url);
                  if (!target.startsWith('http://') &&
                      !target.startsWith('https://')) {
                    return;
                  }
                  final ok = await _openChallengeWebView(
                    url: target,
                    title: '${source.name} - 网页验证',
                    headers: _challengeHeaders,
                  );
                  if (ok && mounted) {
                    _kindsCache.remove(source.url);
                    _lastLoadedKey = null;
                    await _loadInitialIfReady();
                  }
                },
          onSaveVariable: (newVar) async {
            await widget.onSaveSourceVariable!(source, newVar);
            if (!mounted) {
              return;
            }
            _kindsCache.remove(source.url);
            _lastLoadedKey = null;
            unawaited(_loadInitialIfReady());
          },
        ),
      ),
    );
  }

  Widget _buildExploreBookCard(DiscoverSearchBook item) {
    final tags = item.kind
        .split(RegExp(r'[,，|/\s]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(3)
        .toList(growable: false);

    return FloatingCard(
      padding: const EdgeInsets.all(14),
      onTap: widget.onOpenBookInfo == null
          ? null
          : () => widget.onOpenBookInfo!(item),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MinimalBookCover(
            title: item.title,
            author: item.author,
            mediaLabel: item.sourceName,
            coverUrl: item.coverUrl,
            width: 64,
            height: 88,
            compact: true,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '作者: ${item.author}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (tags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: tags
                        .map(
                          (tag) => MinimalPill(
                            label: tag,
                            selected: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
                if (item.latestChapter.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    '最新: ${item.latestChapter}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ] else if (item.intro.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    item.intro,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverVariableSheetBody extends StatefulWidget {
  const _DiscoverVariableSheetBody({
    required this.source,
    required this.rowItems,
    required this.onSaveVariable,
    this.onOpenWebView,
  });

  final BookSource source;
  final List<RowUiItem> rowItems;
  final Future<void> Function(String newVariable) onSaveVariable;
  final Future<void> Function()? onOpenWebView;

  @override
  State<_DiscoverVariableSheetBody> createState() =>
      _DiscoverVariableSheetBodyState();
}

class _DiscoverVariableSheetBodyState extends State<_DiscoverVariableSheetBody> {
  late final TextEditingController _rawController;
  final Map<String, TextEditingController> _fieldControllers =
      <String, TextEditingController>{};
  bool _saving = false;
  String? _statusText;

  @override
  void initState() {
    super.initState();
    _rawController = TextEditingController(text: widget.source.variable);
    final parsed = _decodeVariableMap(widget.source.variable);
    for (final item in widget.rowItems) {
      if (item.type.toLowerCase() != 'button') {
        _fieldControllers[item.name] = TextEditingController(
          text: parsed[item.name]?.toString() ?? '',
        );
      }
    }
  }

  Map<String, Object?> _decodeVariableMap(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) {
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final result = <String, Object?>{};
        for (final entry in decoded.entries) {
          if (entry.key is String) {
            result[entry.key as String] = entry.value;
          }
        }
        return result;
      }
    } catch (_) {}
    return <String, Object?>{};
  }

  @override
  void dispose() {
    _rawController.dispose();
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save({bool clear = false}) async {
    setState(() {
      _saving = true;
      _statusText = null;
    });
    try {
      var nextValue = '';
      if (!clear) {
        if (_fieldControllers.isNotEmpty) {
          final merged = _decodeVariableMap(_rawController.text);
          for (final entry in _fieldControllers.entries) {
            final value = entry.value.text;
            if (value.isEmpty) {
              merged.remove(entry.key);
            } else {
              merged[entry.key] = value;
            }
          }
          nextValue = merged.isEmpty ? '' : jsonEncode(merged);
        } else {
          nextValue = _rawController.text.trim();
        }
      }
      await widget.onSaveVariable(nextValue);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _statusText = '保存失败: $error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final buttonItems = widget.rowItems
        .where((item) => item.type.toLowerCase() == 'button')
        .toList(growable: false);
    final inputItems = widget.rowItems
        .where((item) => item.type.toLowerCase() != 'button')
        .toList(growable: false);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 460),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '书源「${widget.source.name}」变量配置 (source.getVariable / setVariable)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (buttonItems.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: buttonItems
                    .map(
                      (btn) => MinimalPill(
                        label: btn.name,
                        onTap: () {
                          final trimmedAction = btn.action?.trim() ?? '';
                          setState(() {
                            _statusText = trimmedAction.isEmpty
                                ? '已选择动作「${btn.name}」'
                                : '已触发「${btn.name}」(${trimmedAction.length > 48 ? '${trimmedAction.substring(0, 48)}...' : trimmedAction})';
                          });
                        },
                      ),
                    )
                    .toList(growable: false),
              ),
              const SizedBox(height: 12),
            ],
            for (final item in inputItems) ...<Widget>[
              Text(
                item.name,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.inkPrimary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _fieldControllers[item.name],
                obscureText: item.type.toLowerCase() == 'password',
                decoration: InputDecoration(
                  hintText: '输入 ${item.name}',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (inputItems.isEmpty) ...<Widget>[
              TextField(
                controller: _rawController,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: '源变量 (JSON 或文本)',
                  hintText: '{"pageSize": 20}',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_statusText != null) ...<Widget>[
              Text(
                _statusText!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.accent,
                    ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: <Widget>[
                if (widget.onOpenWebView != null)
                  MinimalPill(
                    label: '网页 / 人机验证',
                    icon: Icons.verified_user_outlined,
                    onTap: _saving ? null : () => unawaited(widget.onOpenWebView!()),
                  ),
                const Spacer(),
                MinimalPill(
                  label: '清空变量',
                  onTap: _saving ? null : () => _save(clear: true),
                ),
                const SizedBox(width: 8),
                MinimalPill(
                  label: _saving ? '保存中...' : '保存并刷新',
                  selected: true,
                  onTap: _saving ? null : () => _save(),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
