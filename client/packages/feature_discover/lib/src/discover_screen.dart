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
    this.onRefreshExploreKinds,
    this.onResolveLoginUi,
    this.onResolveLoginWebUrl,
    this.onExecuteLoginAction,
    this.onExecuteExploreAction,
    this.onSaveSourceVariable,
    this.onExplore,
    this.onExploreGuarded,
    this.onVerifyInWebView,
    this.onOpenBookInfo,
    this.initialSelectedSourceUrl,
    this.onSelectedSourceChanged,
  });

  final List<BookSource> sources;
  final VoidCallback onOpenSources;
  final VoidCallback? onOpenSearch;
  final Future<List<ExploreKind>> Function(BookSource source)?
      onResolveExploreKinds;
  final Future<List<ExploreKind>> Function(BookSource source)?
      onRefreshExploreKinds;
  final Future<List<RowUiItem>> Function(BookSource source)? onResolveLoginUi;
  final Future<String?> Function(BookSource source)? onResolveLoginWebUrl;
  final Future<DiscoverActionFeedback> Function(
    BookSource source,
    String action,
    Map<String, String> formValues,
  )? onExecuteLoginAction;
  final Future<DiscoverActionFeedback> Function(
    BookSource source,
    ExploreKind kind,
    Map<String, String> formValues,
  )? onExecuteExploreAction;
  final Future<void> Function(BookSource source, String newVariable)?
      onSaveSourceVariable;
  final Future<List<DiscoverSearchBook>> Function(
    BookSource source,
    String exploreUrl,
    int page,
  )? onExplore;
  final Future<List<DiscoverSearchBook>> Function(
    BookSource source,
    String exploreUrl,
    int page,
    bool Function() isCurrent,
  )?
  onExploreGuarded;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onVerifyInWebView;
  final ValueChanged<DiscoverSearchBook>? onOpenBookInfo;
  final String? initialSelectedSourceUrl;
  final ValueChanged<String>? onSelectedSourceChanged;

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
  int _requestGeneration = 0;
  bool _loading = false;
  (String, String?, int)? _loadingExploreKey;
  bool _resolvingKinds = false;
  bool _verifyingWebView = false;
  bool _hasMore = false;
  String? _errorText;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};
  final Map<String, ({String key, List<ExploreKind> kinds})> _kindsCache =
      <String, ({String key, List<ExploreKind> kinds})>{};
  String? _activeSourceKey;
  List<DiscoverSearchBook> _books = const <DiscoverSearchBook>[];

  bool _isGridView = false;
  OverlayEntry? _tipEntry;
  Timer? _tipTimer;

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

  String _sourceKey(BookSource source) => jsonEncode([
    source.url,
    source.format.name,
    source.exploreUrl,
    source.loginUi,
    source.variable,
    source.qysgHtml.hashCode,
    source.jsLib.hashCode,
    source.header.hashCode,
  ]);

  String _cleanTabLabel(String raw) =>
      raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  String _resolveHttpUrl(BookSource source, String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final baseUri = Uri.tryParse(source.url.trim());
    if (baseUri != null && baseUri.hasScheme && trimmed.isNotEmpty) {
      return baseUri.resolve(trimmed).toString();
    }
    return trimmed;
  }

  ({
    List<String> banners,
    List<ExploreKind> actions,
    List<_ExplorePrimaryGroup> groups,
  }) _partitionKinds(BookSource? source) {
    if (source == null) {
      return (
        banners: const <String>[],
        actions: const <ExploreKind>[],
        groups: const <_ExplorePrimaryGroup>[],
      );
    }
    final cached = _kindsCache[source.url];
    final key = _sourceKey(source);
    final raw = (cached != null && cached.key == key)
        ? cached.kinds
        : ((source.hasJsExplore || source.isQysg)
            ? const <ExploreKind>[]
            : BookSource.parseExploreKinds(source.exploreUrl));
    if (raw.isEmpty) {
      return (
        banners: const <String>[],
        actions: const <ExploreKind>[],
        groups: const <_ExplorePrimaryGroup>[],
      );
    }

    final actions = <ExploreKind>[];
    final browseItems = <ExploreKind>[];
    for (final item in raw) {
      if (item.isSpacer) {
        continue;
      }
      if (item.isInteractiveControl || item.isWebView) {
        actions.add(item);
      } else {
        browseItems.add(item);
      }
    }

    if (browseItems.isEmpty) {
      return (
        banners: const <String>[],
        actions: actions,
        groups: const <_ExplorePrimaryGroup>[],
      );
    }

    final hasHeaders = browseItems.any((k) => !k.hasUrl);
    if (!hasHeaders) {
      return (
        banners: const <String>[],
        actions: actions,
        groups: <_ExplorePrimaryGroup>[
          _ExplorePrimaryGroup(title: '', children: browseItems),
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
        banners.add(_cleanTabLabel(title));
      }
    }

    for (final item in browseItems) {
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
        final cleaned = _cleanTabLabel(item.title);
        currentTitle = cleaned.isEmpty ? '分组' : cleaned;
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
    return (banners: banners, actions: actions, groups: groups);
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
    _selectedSourceUrl = widget.initialSelectedSourceUrl;
    unawaited(_loadInitialIfReady());
  }

  @override
  void dispose() {
    _dismissDiscoverTip();
    super.dispose();
  }

  void _dismissDiscoverTip() {
    _tipTimer?.cancel();
    _tipTimer = null;
    _tipEntry?.remove();
    _tipEntry = null;
  }

  void _showDiscoverTip(String message, {bool isError = false}) {
    final trimmed = message.trim();
    if (!mounted || trimmed.isEmpty) {
      return;
    }
    _dismissDiscoverTip();
    final overlay =
        Overlay.maybeOf(context, rootOverlay: true) ?? Overlay.maybeOf(context);
    if (overlay == null) {
      return;
    }
    final entry = OverlayEntry(
      builder: (overlayContext) => _DiscoverTipPopup(
        message: trimmed,
        isError: isError,
        onDismiss: _dismissDiscoverTip,
      ),
    );
    _tipEntry = entry;
    overlay.insert(entry);
    final duration = Duration(
      milliseconds: (isError || trimmed.length > 36) ? 4000 : 2800,
    );
    _tipTimer = Timer(duration, _dismissDiscoverTip);
  }

  @override
  void didUpdateWidget(covariant DiscoverScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedSourceUrl == null &&
        widget.initialSelectedSourceUrl != null &&
        widget.initialSelectedSourceUrl != oldWidget.initialSelectedSourceUrl) {
      _selectedSourceUrl = widget.initialSelectedSourceUrl;
    }
    final source = _selectedSource;
    if ((source == null ? null : _sourceKey(source)) != _activeSourceKey) {
      unawaited(_loadInitialIfReady());
    }
  }

  Future<void> _loadInitialIfReady({
    bool allowAutoVerify = true,
    bool refreshKinds = false,
  }) async {
    final source = _selectedSource;
    final cacheKey = source == null ? null : _sourceKey(source);
    if (refreshKinds && _resolvingKinds && _activeSourceKey == cacheKey) return;
    final gen = ++_requestGeneration;
    final oldGroups = refreshKinds && cacheKey == _activeSourceKey
        ? _buildGroups(source)
        : const <_ExplorePrimaryGroup>[];
    final oldGroupTitle = oldGroups.isEmpty
        ? null
        : oldGroups[_selectedPrimaryIdx.clamp(0, oldGroups.length - 1)].title;
    final oldKind = _currentKind(oldGroups);
    final keepVisible = oldGroups.isNotEmpty;
    setState(() {
      if (_activeSourceKey != cacheKey) {
        _selectedPrimaryIdx = 0;
        _selectedKindIdx = 0;
      }
      _activeSourceKey = cacheKey;
      if (!keepVisible) {
        _books = const <DiscoverSearchBook>[];
        _page = 1;
        _hasMore = false;
      }
      _loading = false;
      _resolvingKinds = false;
      _errorText = null;
      _challengeUrl = null;
      _challengeHeaders = const <String, String>{};
    });
    if (source == null || cacheKey == null) return;
    final cached = _kindsCache[source.url];
    if (refreshKinds || cached == null || cached.key != cacheKey) {
      final resolve = refreshKinds
          ? widget.onRefreshExploreKinds ?? widget.onResolveExploreKinds
          : widget.onResolveExploreKinds;
      if ((source.hasJsExplore || source.isQysg) && resolve != null) {
        setState(() {
          _resolvingKinds = true;
          _errorText = null;
          _challengeUrl = null;
          _challengeHeaders = const <String, String>{};
        });
        try {
          final resolved = await resolve(source);
          if (!mounted || gen != _requestGeneration) {
            return;
          }
          if (keepVisible && resolved.isEmpty) {
            _showKindsRefreshFailed();
            setState(() => _resolvingKinds = false);
          } else {
            setState(() {
              _kindsCache[source.url] = (key: cacheKey, kinds: resolved);
              _resolvingKinds = false;
              _selectedPrimaryIdx = 0;
              _selectedKindIdx = 0;
              if (oldGroupTitle != null) {
                final groups = _buildGroups(source);
                final groupIndex = groups.indexWhere(
                  (group) => group.title == oldGroupTitle,
                );
                if (groupIndex >= 0) {
                  _selectedPrimaryIdx = groupIndex;
                  final children = groups[groupIndex].children;
                  final kindIndex = children.indexWhere(
                    (kind) => kind.title == oldKind?.title,
                  );
                  if (kindIndex >= 0) _selectedKindIdx = kindIndex;
                }
              }
            });
          }
        } on AntiBotChallengeException catch (error) {
          if (!mounted || gen != _requestGeneration) {
            return;
          }
          setState(() {
            _resolvingKinds = false;
            _challengeUrl = error.challengeUrl;
            _challengeHeaders = error.headers;
            _errorText = error.message;
          });
          if (allowAutoVerify && widget.onVerifyInWebView != null) {
            await _openChallengeWebView(
              url: error.challengeUrl,
              title: '${source.name} - 人机验证',
              headers: error.headers,
              retryInitialIfVerified: true,
            );
          }
          return;
        } catch (error) {
          if (!mounted || gen != _requestGeneration) {
            return;
          }
          setState(() {
            _resolvingKinds = false;
            if (!keepVisible) _errorText = '发现分类 JS 解析失败: $error';
          });
          if (!keepVisible) return;
          _showKindsRefreshFailed();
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

    if (!mounted || gen != _requestGeneration) {
      return;
    }
    final groups = _buildGroups(source);
    final kind = _currentKind(groups);
    if (kind != null && kind.hasUrl) {
      await _loadExplore(reset: true, allowAutoVerify: allowAutoVerify);
    }
  }

  void _showKindsRefreshFailed() {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('未能更新分类，仍使用上次的分类')),
    );
  }

  bool _onExploreScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical ||
        notification.metrics.extentAfter > 240 ||
        !_hasMore ||
        _loading ||
        _errorText != null ||
        _verifyingWebView) {
      return false;
    }
    final movingForward = switch (notification) {
      ScrollUpdateNotification(:final scrollDelta) => (scrollDelta ?? 0) > 0,
      OverscrollNotification(:final overscroll) => overscroll > 0,
      _ => false,
    };
    if (movingForward) {
      final generation = _requestGeneration;
      // Notifications can arrive during layout, so defer changing state.
      scheduleMicrotask(() {
        if (mounted && generation == _requestGeneration && _errorText == null) {
          unawaited(_loadExplore(reset: false));
        }
      });
    }
    return false;
  }

  Future<void> _loadExplore({
    required bool reset,
    bool allowAutoVerify = true,
  }) async {
    final source = _selectedSource;
    if (_resolvingKinds ||
        (!reset && (_loading || !_hasMore || _verifyingWebView))) {
      return;
    }
    final handler = widget.onExplore;
    final guardedHandler = widget.onExploreGuarded;
    if (source == null || (handler == null && guardedHandler == null)) {
      return;
    }
    final groups = _buildGroups(source);
    final kind = _currentKind(groups);
    final nextPage = reset ? 1 : _page + 1;
    final requestKey = (_sourceKey(source), kind?.url, nextPage);
    if (_loading && _loadingExploreKey == requestKey) return;
    final gen = ++_requestGeneration;
    if (reset) {
      setState(() {
        _page = 1;
        _hasMore = false;
        _books = const <DiscoverSearchBook>[];
        _loading = false;
        _errorText = null;
        _challengeUrl = null;
        _challengeHeaders = const <String, String>{};
      });
    }
    if (kind == null || !kind.hasUrl) {
      return;
    }

    if (kind.isWebView && widget.onVerifyInWebView != null) {
      final resolvedUrl = _resolveHttpUrl(source, kind.url!);
      await _openChallengeWebView(
        url: resolvedUrl,
        title: _cleanTabLabel(kind.title),
        headers: const <String, String>{},
      );
      return;
    }

    setState(() {
      _loadingExploreKey = requestKey;
      _loading = true;
      _errorText = null;
      _challengeUrl = null;
      _challengeHeaders = const <String, String>{};
      if (reset) {
        _books = const <DiscoverSearchBook>[];
      }
    });

    try {
      final fetched = await (guardedHandler == null
          ? handler!(source, kind.url!, nextPage)
          : guardedHandler(
              source,
              kind.url!,
              nextPage,
              () => mounted && gen == _requestGeneration,
            ));
      if (!mounted || gen != _requestGeneration) {
        return;
      }
      setState(() {
        _page = nextPage;
        final seen = {for (final book in _books) (book.sourceUrl, book.bookUrl)};
        final added = [
          for (final book in fetched)
            if (seen.add((book.sourceUrl, book.bookUrl))) book,
        ];
        _books = <DiscoverSearchBook>[..._books, ...added];
        // Some sources return the last page again instead of an empty page.
        _hasMore = added.isNotEmpty;
        _loading = false;
      });
    } on AntiBotChallengeException catch (error) {
      if (!mounted || gen != _requestGeneration) {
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
        if (verified && mounted && gen == _requestGeneration) {
          await _loadExplore(reset: reset, allowAutoVerify: false);
        }
      }
    } catch (error) {
      if (!mounted || gen != _requestGeneration) {
        return;
      }
      setState(() {
        _loading = false;
        _errorText = '发现加载失败: $error';
      });
    }
  }

  Map<String, String> _decodeVariableStrings(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) {
      return <String, String>{};
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        return <String, String>{
          for (final entry in decoded.entries)
            if (entry.key != null && entry.value != null)
              entry.key.toString(): entry.value.toString(),
        };
      }
    } catch (_) {}
    return <String, String>{};
  }

  String _formatActionLabel(ExploreKind actionKind) {
    final cleanTitle = _cleanTabLabel(actionKind.title);
    final base = cleanTitle.isEmpty ? '操作' : cleanTitle;
    if (actionKind.isSelectControl ||
        actionKind.isToggleControl ||
        actionKind.isTextControl) {
      final rawDef = actionKind.defaultValue?.trim() ?? '';
      if (rawDef.isNotEmpty) {
        var displayVal = rawDef;
        if (rawDef.startsWith('http://') || rawDef.startsWith('https://')) {
          displayVal = Uri.tryParse(rawDef)?.host ?? rawDef;
        }
        if (displayVal.length > 16) {
          displayVal = '${displayVal.substring(0, 15)}…';
        }
        return '$base: $displayVal';
      }
    }
    return base;
  }

  Future<void> _dispatchExploreAction(
    BookSource source,
    ExploreKind actionKind,
    Map<String, String> formValues,
  ) async {
    if (widget.onExecuteExploreAction != null) {
      try {
        final feedback = await widget.onExecuteExploreAction!(
          source,
          actionKind,
          formValues,
        );
        if (!mounted) {
          return;
        }
        final toast = feedback.toasts.isNotEmpty
            ? feedback.toasts.last
            : feedback.message;
        if (toast != null && toast.trim().isNotEmpty) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(toast.trim()),
            ),
          );
        }
        if (feedback.refreshExplore || feedback.updatedVariable != null) {
          if (_selectedSource?.url != source.url) return;
          // A deliberate config action may change the available controls.
          await _loadInitialIfReady(refreshKinds: true);
        }
      } catch (error) {
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('执行操作失败: $error'),
          ),
        );
      }
      return;
    }

    if (actionKind.isInteractiveControl) {
      _openDiscoverConfigSheet(source);
    }
  }

  Future<void> _runExploreAction(
    BookSource source,
    ExploreKind actionKind,
  ) async {
    if (actionKind.isSelectControl && actionKind.chars.isNotEmpty) {
      final titleText = _cleanTabLabel(actionKind.title);
      final chosen = await showFloatingSheet<String>(
        context: context,
        title: titleText.isEmpty ? '选择选项' : '选择 $titleText',
        builder: (sheetContext) => ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final opt in actionKind.chars)
                  MinimalPill(
                    label: opt,
                    selected: opt == actionKind.defaultValue,
                    onTap: () => Navigator.of(sheetContext).pop(opt),
                  ),
              ],
            ),
          ),
        ),
      );
      if (chosen == null || !mounted) {
        return;
      }
      final form = _decodeVariableStrings(source.variable);
      form[actionKind.title] = chosen;
      await _dispatchExploreAction(source, actionKind, form);
      return;
    }

    if (actionKind.isTextControl) {
      final controller = TextEditingController(
        text: actionKind.defaultValue ?? '',
      );
      final titleText = _cleanTabLabel(actionKind.title);
      String? submitted;
      try {
        submitted = await showFloatingSheet<String>(
          context: context,
          title: titleText.isEmpty ? '输入内容' : titleText,
          builder: (sheetContext) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: controller,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: actionKind.viewName?.replaceAll("'", '') ??
                      '输入$titleText',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (val) =>
                    Navigator.of(sheetContext).pop(val.trim()),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: MinimalPill(
                  label: '应用',
                  selected: true,
                  onTap: () => Navigator.of(sheetContext)
                      .pop(controller.text.trim()),
                ),
              ),
            ],
          ),
        );
      } finally {
        controller.dispose();
      }
      if (submitted == null || !mounted) {
        return;
      }
      final form = _decodeVariableStrings(source.variable);
      form[actionKind.title] = submitted;
      await _dispatchExploreAction(source, actionKind, form);
      return;
    }

    if (actionKind.isToggleControl && actionKind.chars.isNotEmpty) {
      final idx = actionKind.chars.indexOf(actionKind.defaultValue ?? '');
      final next = actionKind.chars[(idx + 1) % actionKind.chars.length];
      final form = _decodeVariableStrings(source.variable);
      form[actionKind.title] = next;
      await _dispatchExploreAction(source, actionKind, form);
      return;
    }

    final rawAction = (actionKind.action ?? actionKind.url ?? '').trim();
    if (!source.isQysg && actionKind.isWebView && actionKind.hasUrl) {
      final resolved = _resolveHttpUrl(source, actionKind.url!);
      await _openChallengeWebView(
        url: resolved,
        title: _cleanTabLabel(actionKind.title),
        retryInitialIfVerified: true,
      );
      return;
    }

    if (!actionKind.hasJs &&
        !source.isQysg &&
        (rawAction.startsWith('http://') || rawAction.startsWith('https://')) &&
        widget.onVerifyInWebView != null) {
      await _openChallengeWebView(
        url: rawAction,
        title: _cleanTabLabel(actionKind.title),
        retryInitialIfVerified: true,
      );
      return;
    }

    await _dispatchExploreAction(
      source,
      actionKind,
      _decodeVariableStrings(source.variable),
    );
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
    final gen = _requestGeneration;
    _verifyingWebView = true;
    try {
      final verified = await verifier(url, title, headers);
      if (!mounted || gen != _requestGeneration) return false;
      if (verified) {
        setState(() {
          _errorText = null;
          _challengeUrl = null;
        });
        if (retryInitialIfVerified) {
          await _loadInitialIfReady(allowAutoVerify: false);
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
          final finish = AppComponentStyle.of(sheetContext);
          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: sources.length,
              separatorBuilder: (_, _) => finish.ruled
                  ? const HairlineDivider()
                  : const SizedBox(height: 2),
              itemBuilder: (context, index) {
                final item = sources[index];
                final isSelected = selected?.url == item.url;
                final mediaLabel = switch (item.type) {
                  BookSourceType.text => '小说',
                  BookSourceType.audio => '听书',
                  BookSourceType.manga => '漫画',
                  BookSourceType.video => '视频',
                };
                final groupText = item.group.trim();
                final includeGroup = groupText.isNotEmpty &&
                    groupText != '默认' &&
                    !(item.isQysg && groupText == '轻悦时光');
                final hostUri = Uri.tryParse(item.url.trim());
                final cleanHost = (hostUri != null &&
                        (hostUri.scheme == 'http' ||
                            hostUri.scheme == 'https') &&
                        hostUri.host.trim().isNotEmpty)
                    ? hostUri.host.trim().replaceFirst(RegExp(r'^www\.'), '')
                    : '';
                final cachedKinds = _kindsCache[item.url]?.kinds;
                final kindCount = cachedKinds == null
                    ? 0
                    : cachedKinds
                        .where(
                          (k) =>
                              k.hasUrl &&
                              !k.isInteractiveControl &&
                              !k.isSpacer,
                        )
                        .length;
                final subtitleParts = <String>[
                  mediaLabel,
                  if (includeGroup) groupText,
                  if (cleanHost.isNotEmpty)
                    cleanHost
                  else if (kindCount > 0)
                    '$kindCount 个分类',
                ];
                return AppChoiceRow(
                  label: item.name,
                  selected: isSelected,
                  subtitle: subtitleParts.join(' · '),
                  trailing: MinimalPill(
                    label: item.isQysg ? '轻悦时光' : '阅读',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2.5,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    if (isSelected) return;
                    setState(() {
                      _selectedSourceUrl = item.url;
                      _selectedPrimaryIdx = 0;
                      _selectedKindIdx = 0;
                      _books = const <DiscoverSearchBook>[];
                      _errorText = null;
                      _challengeUrl = null;
                      _challengeHeaders = const <String, String>{};
                    });
                    widget.onSelectedSourceChanged?.call(item.url);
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

  Widget _guide(
    double bottomPadding, {
    required String title,
    required String message,
    required String action,
    required IconData icon,
    required VoidCallback onTap,
  }) => BookEmptyGuide(
    bottomPadding: bottomPadding,
    title: title,
    message: message,
    action: action,
    icon: icon,
    onTap: onTap,
    secondary: widget.onOpenSearch == null
        ? null
        : TextButton.icon(
            onPressed: widget.onOpenSearch,
            icon: const Icon(Icons.search_rounded, size: 19),
            label: const Text('搜索书籍'),
          ),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final sources = _exploreSources;
    final selected = _selectedSource;
    final partitioned = _partitionKinds(selected);
    final banners = partitioned.banners;
    final actions = partitioned.actions;
    final groups = partitioned.groups;
    final activePrimaryIdx =
        groups.isEmpty ? 0 : _selectedPrimaryIdx.clamp(0, groups.length - 1);
    final secondaryKinds = groups.isEmpty
        ? const <ExploreKind>[]
        : groups[activePrimaryIdx].children;
    final showPrimaryBar =
        groups.length > 1 || (groups.length == 1 && groups.first.title.isNotEmpty);
    final activeKindIdx = secondaryKinds.isEmpty
        ? 0
        : _selectedKindIdx.clamp(0, secondaryKinds.length - 1);
    final topPadding = MediaQuery.paddingOf(context).top;
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ColoredBox(
          color: context.tokens.canvasBg,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, topPadding + 10, 12, 10),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: AppPressInkWell(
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
                                      .headlineMedium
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
                      key: const ValueKey<String>('discover-view-toggle'),
                      tooltip: _isGridView ? '切换为列表视图' : '切换为网格视图',
                      onPressed: () =>
                          setState(() => _isGridView = !_isGridView),
                      icon: Icon(
                        _isGridView
                            ? Icons.view_list_rounded
                            : Icons.grid_view_rounded,
                        size: 20,
                        color: tokens.inkPrimary,
                      ),
                    ),
                  if (selected != null)
                    IconButton(
                      tooltip: '刷新当前分类',
                      onPressed: _loading || _resolvingKinds
                          ? null
                          : () => unawaited(
                                _loadInitialIfReady(refreshKinds: true),
                              ),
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
              if (actions.isNotEmpty && selected != null) ...<Widget>[
                const SizedBox(height: 8),
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    key: ValueKey<String>('actions-${selected.url}'),
                    scrollDirection: Axis.horizontal,
                    itemCount: actions.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final actionKind = actions[index];
                      final IconData icon;
                      if (actionKind.isWebView) {
                        icon = Icons.public_outlined;
                      } else if (actionKind.isSelectControl) {
                        icon = Icons.tune_rounded;
                      } else if (actionKind.isTextControl) {
                        icon = Icons.edit_outlined;
                      } else {
                        icon = Icons.touch_app_outlined;
                      }
                      return MinimalPill(
                        label: _formatActionLabel(actionKind),
                        icon: icon,
                        selected: actionKind.isSelectControl &&
                            (actionKind.defaultValue?.trim().isNotEmpty ??
                                false),
                        onTap: () => unawaited(
                          _runExploreAction(selected, actionKind),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (showPrimaryBar) ...<Widget>[
                const SizedBox(height: 10),
                SizedBox(
                  height: 38,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: ListView.separated(
                          key: ValueKey<String>('primary-${selected?.url}'),
                          scrollDirection: Axis.horizontal,
                          itemCount: groups.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final label = _cleanTabLabel(groups[index].title);
                            return MinimalPill(
                              label: label.isEmpty ? '分组' : label,
                              selected: activePrimaryIdx == index,
                              onTap: () {
                                setState(() {
                                  _selectedPrimaryIdx = index;
                                  _selectedKindIdx = 0;
                                });
                                unawaited(_loadExplore(reset: true));
                              },
                            );
                          },
                        ),
                      ),
                      if (groups.length > 6) ...<Widget>[
                        const SizedBox(width: 8),
                        MinimalPill(
                          label: '全部 (${groups.length})',
                          icon: Icons.grid_view_rounded,
                          onTap: () => _openGroupPickerSheet(
                            groups,
                            activePrimaryIdx,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (secondaryKinds.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                SizedBox(
                  height: 38,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: ListView.separated(
                          key: ValueKey<String>(
                            'secondary-${selected?.url}-$activePrimaryIdx',
                          ),
                          scrollDirection: Axis.horizontal,
                          itemCount: secondaryKinds.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final kind = secondaryKinds[index];
                            final label = _cleanTabLabel(kind.title);
                            return MinimalPill(
                              label: label.isEmpty ? '分类' : label,
                              selected: activeKindIdx == index,
                              onTap: () {
                                setState(() => _selectedKindIdx = index);
                                unawaited(_loadExplore(reset: true));
                              },
                            );
                          },
                        ),
                      ),
                      if (secondaryKinds.length > 8) ...<Widget>[
                        const SizedBox(width: 8),
                        MinimalPill(
                          label: '全部 (${secondaryKinds.length})',
                          icon: Icons.grid_view_rounded,
                          onTap: () => _openKindPickerSheet(
                            secondaryKinds,
                            activeKindIdx,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
        const HairlineDivider(),
        Expanded(
          child: _listenForExploreScroll(RefreshIndicator(
            onRefresh: () => _loadExplore(reset: true),
            color: tokens.accent,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                if (selected == null)
                  _guide(
                    bottomPadding,
                    title: '发现更多好书',
                    message: widget.sources.isEmpty
                        ? '在书源管理中选择「导入书源」，添加支持发现的书源，就能浏览分类和榜单。'
                        : widget.sources.any((source) => source.hasExplore)
                            ? '已有书源支持发现。请在书源管理中启用书源和它的发现功能。'
                            : '现有书源没有提供分类和榜单。可以添加支持发现的书源，或直接搜索书名。',
                    action: widget.sources.isEmpty ? '添加书源' : '管理书源',
                    icon: widget.sources.isEmpty ? Icons.add_rounded : Icons.tune_rounded,
                    onTap: widget.onOpenSources,
                  )
                else if ((selected.hasJsExplore || selected.isQysg) &&
                    groups.isEmpty &&
                    actions.isEmpty &&
                    !_resolvingKinds &&
                    _errorText == null)
                  _guide(
                    bottomPadding,
                    title: '暂时没有可浏览的分类',
                    message: '「${selected.name}」还没有返回分类。可以换一个书源，或在右上角检查发现页设置。',
                    action: sources.length > 1 ? '切换书源' : '管理书源',
                    icon: Icons.swap_horiz_rounded,
                    onTap: sources.length > 1 ? _showSourcePicker : widget.onOpenSources,
                  )
                else if ((_loading || _resolvingKinds) && _books.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: bottomPadding),
                      child: const CenteredLoading(semanticLabel: '正在加载发现结果'),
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
                                        if (groups.isEmpty) {
                                          await _loadInitialIfReady(
                                            allowAutoVerify: false,
                                          );
                                        } else {
                                          await _loadExplore(
                                            reset: true,
                                            allowAutoVerify: false,
                                          );
                                        }
                                      }
                                    },
                                  ),
                                MinimalPill(
                                  label: '重试',
                                  selected: _challengeUrl == null ||
                                      widget.onVerifyInWebView == null,
                                  onTap: () async {
                                    if (groups.isEmpty) {
                                      await _loadInitialIfReady(
                                        allowAutoVerify: true,
                                        refreshKinds: true,
                                      );
                                    } else {
                                      await _loadExplore(reset: true);
                                    }
                                  },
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
                  _guide(
                    bottomPadding,
                    title: '这个分类暂时没有书',
                    message: '试试上方的其他分类，或重新加载当前分类。',
                    action: '重新加载',
                    icon: Icons.refresh_rounded,
                    onTap: () => unawaited(_loadExplore(reset: true)),
                  )
                else ...<Widget>[
                  if (_isGridView)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      sliver: _buildExploreBookGrid(context),
                    )
                  else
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
                        child: _buildPaginationFooter(context, selected),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          )),
        ),
      ],
    );
  }

  Widget _listenForExploreScroll(Widget child) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onExploreScroll,
        child: child,
      );

  Widget _buildPaginationFooter(BuildContext context, BookSource source) {
    if (_loading) {
      return const CircularProgressIndicator();
    }
    if (_errorText == null) {
      if (_hasMore) {
        return MinimalPill(
          label: '加载下一页 (第 ${_page + 1} 页)',
          onTap: () => _loadExplore(reset: false),
        );
      }
      return Text(
        '已加载全部结果',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_errorText!, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        MinimalPill(
          label: '重试加载第 ${_page + 1} 页',
          onTap: () async {
            final challengeUrl = _challengeUrl;
            if (challengeUrl != null && widget.onVerifyInWebView != null) {
              final ok = await _openChallengeWebView(
                url: challengeUrl,
                title: '${source.name} - 人机验证',
                headers: _challengeHeaders,
              );
              if (!ok || !mounted) return;
            }
            await _loadExplore(reset: false);
          },
        ),
      ],
    );
  }

  void _openGroupPickerSheet(
    List<_ExplorePrimaryGroup> groups,
    int activeIdx,
  ) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '全部分组 (${groups.length})',
        builder: (sheetContext) => ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (var i = 0; i < groups.length; i++)
                  MinimalPill(
                    label: _cleanTabLabel(groups[i].title).isEmpty
                        ? '分组'
                        : _cleanTabLabel(groups[i].title),
                    selected: i == activeIdx,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      setState(() {
                        _selectedPrimaryIdx = i;
                        _selectedKindIdx = 0;
                      });
                      unawaited(_loadExplore(reset: true));
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openKindPickerSheet(
    List<ExploreKind> kinds,
    int activeIdx,
  ) {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '全部分类 (${kinds.length})',
        builder: (sheetContext) => ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (var i = 0; i < kinds.length; i++)
                  MinimalPill(
                    label: _cleanTabLabel(kinds[i].title).isEmpty
                        ? '分类'
                        : _cleanTabLabel(kinds[i].title),
                    selected: i == activeIdx,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      setState(() => _selectedKindIdx = i);
                      unawaited(_loadExplore(reset: true));
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openDiscoverConfigSheet(BookSource source) {
    final initialItems = BookSource.parseLoginUi(source.loginUi);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        contentPadding: EdgeInsets.zero,
        builder: (sheetContext) => _DiscoverVariableSheetBody(
          source: source,
          initialItems: initialItems,
          onResolveLoginUi: widget.onResolveLoginUi == null
              ? null
              : () => widget.onResolveLoginUi!(source),
          onResolveLoginWebUrl: widget.onResolveLoginWebUrl == null
              ? null
              : () => widget.onResolveLoginWebUrl!(source),
          onExecuteLoginAction: widget.onExecuteLoginAction == null
              ? null
              : (action, formValues) =>
                  widget.onExecuteLoginAction!(source, action, formValues),
          onOpenWebUrl: widget.onVerifyInWebView == null
              ? null
              : (String targetUrl, String title) async {
                  Navigator.of(sheetContext).pop();
                  final resolved = _resolveHttpUrl(source, targetUrl);
                  if (!resolved.startsWith('http://') &&
                      !resolved.startsWith('https://')) {
                    return;
                  }
                  final ok = await _openChallengeWebView(
                    url: resolved,
                    title: title,
                    headers: const <String, String>{},
                  );
                  if (ok && mounted) {
                    if (_selectedSource?.url != source.url) return;
                    await _loadInitialIfReady(allowAutoVerify: false);
                  }
                },
          onOpenWebView: widget.onVerifyInWebView == null
              ? null
              : () async {
                  String? dynamicUrl;
                  if (widget.onResolveLoginWebUrl != null) {
                    try {
                      dynamicUrl = await widget.onResolveLoginWebUrl!(source);
                    } catch (_) {}
                  }
                  if (!sheetContext.mounted) {
                    return;
                  }
                  Navigator.of(sheetContext).pop();
                  final trimmedDyn = dynamicUrl?.trim() ?? '';
                  final useChallengeUrl = _challengeUrl != null &&
                      _challengeUrl!.trim().isNotEmpty &&
                      _selectedSource?.url == source.url;
                  final target = (!trimmedDyn.startsWith('[') &&
                          (trimmedDyn.startsWith('http://') ||
                              trimmedDyn.startsWith('https://')))
                      ? trimmedDyn
                      : (source.hasWebLoginUrl
                          ? source.loginUrl!.trim()
                          : (useChallengeUrl ? _challengeUrl! : source.url));
                  if (!target.startsWith('http://') &&
                      !target.startsWith('https://')) {
                    _showDiscoverTip('该书源使用内置弹窗界面，请直接点击上方功能按钮');
                    return;
                  }
                  final ok = await _openChallengeWebView(
                    url: target,
                    title: '${source.name} - 网页验证',
                    headers: useChallengeUrl
                        ? _challengeHeaders
                        : const <String, String>{},
                  );
                  if (ok && mounted) {
                    if (_selectedSource?.url != source.url) return;
                    await _loadInitialIfReady(allowAutoVerify: false);
                  }
                },
          onAfterActionReload: () {
            if (!mounted) {
              return;
            }
            if (_selectedSource?.url != source.url) return;
            unawaited(_loadInitialIfReady(refreshKinds: true));
          },
          onShowTip: _showDiscoverTip,
          onSaveVariable: (newVar) async {
            await widget.onSaveSourceVariable!(source, newVar);
            if (!mounted) {
              return;
            }
            if (_selectedSource?.url != source.url) return;
            unawaited(_loadInitialIfReady(refreshKinds: true));
          },
        ),
      ),
    );
  }

  Widget _buildExploreBookGrid(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final columns = screenWidth >= 900
        ? 5
        : (screenWidth >= 600 ? 4 : 3);
    const crossSpacing = 12.0;
    const horizontalPadding = 40.0;
    final tileWidth =
        ((screenWidth - horizontalPadding - (columns - 1) * crossSpacing) /
                columns)
            .clamp(72.0, 220.0);
    final coverHeight = tileWidth * 1.38;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.5);
    final mainAxisExtent = coverHeight + 8 + 68 * textScale;

    return SliverGrid.builder(
      itemCount: _books.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: crossSpacing,
        mainAxisSpacing: 16,
        mainAxisExtent: mainAxisExtent,
      ),
      itemBuilder: (context, index) => _buildExploreBookGridCard(
        _books[index],
        width: tileWidth,
        coverHeight: coverHeight,
      ),
    );
  }

  Widget _buildExploreBookGridCard(
    DiscoverSearchBook item, {
    required double width,
    required double coverHeight,
  }) {
    final tokens = context.tokens;
    return AppPressInkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: widget.onOpenBookInfo == null
          ? null
          : () => widget.onOpenBookInfo!(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MinimalBookCover(
            title: item.title,
            author: item.author,
            mediaLabel: item.sourceName,
            coverUrl: item.coverUrl,
            width: width,
            height: coverHeight,
            compact: true,
            allowUnifiedCover:
                BookCoverImageScope.maybeOf(context)
                    ?.applyUnifiedCoverToUnadded ??
                false,
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            item.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tokens.inkMuted,
                ),
          ),
        ],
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
            allowUnifiedCover:
                BookCoverImageScope.maybeOf(context)
                    ?.applyUnifiedCoverToUnadded ??
                false,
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
    required this.initialItems,
    required this.onSaveVariable,
    this.onShowTip,
    this.onResolveLoginUi,
    this.onResolveLoginWebUrl,
    this.onExecuteLoginAction,
    this.onOpenWebUrl,
    this.onOpenWebView,
    this.onAfterActionReload,
  });

  final BookSource source;
  final List<RowUiItem> initialItems;
  final Future<void> Function(String newVariable) onSaveVariable;
  final void Function(String message, {bool isError})? onShowTip;
  final Future<List<RowUiItem>> Function()? onResolveLoginUi;
  final Future<String?> Function()? onResolveLoginWebUrl;
  final Future<DiscoverActionFeedback> Function(
    String action,
    Map<String, String> formValues,
  )? onExecuteLoginAction;
  final Future<void> Function(String url, String title)? onOpenWebUrl;
  final Future<void> Function()? onOpenWebView;
  final VoidCallback? onAfterActionReload;

  @override
  State<_DiscoverVariableSheetBody> createState() =>
      _DiscoverVariableSheetBodyState();
}

class _DiscoverVariableSheetBodyState extends State<_DiscoverVariableSheetBody> {
  late final TextEditingController _rawController;
  final Map<String, TextEditingController> _fieldControllers =
      <String, TextEditingController>{};
  final Map<String, String> _selectedChoices = <String, String>{};
  late List<RowUiItem> _items;
  bool _loadingUi = false;
  bool _runningAction = false;
  int _actionSeq = 0;
  String? _runningActionLabel;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _rawController = TextEditingController(text: widget.source.variable);
    _items = widget.initialItems;
    _syncControlsFromItems(_items);
    if (widget.onResolveLoginUi != null &&
        (widget.source.hasJsLoginUi || widget.source.isQysg)) {
      unawaited(_loadDynamicLoginUi());
    }
  }

  void _syncControlsFromItems(List<RowUiItem> items) {
    final parsed = _decodeVariableMap(_rawController.text);
    for (final item in items) {
      final type = item.type.toLowerCase();
      if (type == 'button') {
        continue;
      }
      final savedVal = parsed[item.name]?.toString();
      if (type == 'toggle' || type == 'select') {
        final fallback = item.defaultValue ??
            (item.chars.isNotEmpty
                ? item.chars.first
                : (type == 'toggle' ? '开' : ''));
        final current = _selectedChoices[item.name];
        if (current == null ||
            (item.chars.isNotEmpty && !item.chars.contains(current))) {
          _selectedChoices[item.name] =
              (savedVal != null &&
                      (item.chars.isEmpty || item.chars.contains(savedVal)))
                  ? savedVal
                  : fallback;
        }
      } else {
        final existingController = _fieldControllers[item.name];
        if (existingController == null) {
          _fieldControllers[item.name] = TextEditingController(
            text: savedVal ?? item.defaultValue ?? '',
          );
        } else if (savedVal != null && existingController.text.isEmpty) {
          existingController.text = savedVal;
        }
      }
    }
  }

  Future<void> _loadDynamicLoginUi() async {
    final resolver = widget.onResolveLoginUi;
    if (resolver == null) {
      return;
    }
    setState(() => _loadingUi = true);
    try {
      final resolved = await resolver();
      if (!mounted) {
        return;
      }
      setState(() {
        _items = resolved;
        _syncControlsFromItems(resolved);
        _loadingUi = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingUi = false;
      });
      widget.onShowTip?.call('动态登录 UI 解析失败: $error', isError: true);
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

  Map<String, String> _collectFormValues() {
    final values = <String, String>{};
    for (final entry in _fieldControllers.entries) {
      values[entry.key] = entry.value.text;
    }
    for (final entry in _selectedChoices.entries) {
      values[entry.key] = entry.value;
    }
    return values;
  }

  void _applyUpdatedUiData(Map<String, String> updatedUiData) {
    for (final entry in updatedUiData.entries) {
      if (_fieldControllers.containsKey(entry.key)) {
        _fieldControllers[entry.key]!.text = entry.value;
      } else {
        _selectedChoices[entry.key] = entry.value;
      }
    }
  }

  Future<void> _handleButtonTap(RowUiItem btn) async {
    final trimmedAction = btn.action?.trim() ?? '';
    final lowerAction = trimmedAction.toLowerCase();
    if (!lowerAction.startsWith('@js') &&
        !lowerAction.startsWith('<js>') &&
        (lowerAction.startsWith('http://') ||
            lowerAction.startsWith('https://')) &&
        widget.onOpenWebUrl != null) {
      await widget.onOpenWebUrl!(
        trimmedAction,
        '${widget.source.name} · ${btn.name}',
      );
      return;
    }

    if (trimmedAction.isEmpty && !widget.source.isQysg) {
      widget.onShowTip?.call('「${btn.name}」未配置可执行动作');
      return;
    }

    final executor = widget.onExecuteLoginAction;
    if (executor == null) {
      widget.onShowTip?.call(
        trimmedAction.isEmpty
            ? '已选择动作「${btn.name}」'
            : '已触发「${btn.name}」',
      );
      return;
    }

    final seq = ++_actionSeq;
    setState(() {
      _runningAction = true;
      _runningActionLabel = btn.name;
    });
    try {
      final feedback = await executor(trimmedAction, _collectFormValues());
      if (!mounted || seq != _actionSeq) {
        return;
      }
      final toast = feedback.toasts.isNotEmpty
          ? feedback.toasts.last
          : feedback.message;
      final tipText = (toast != null && toast.trim().isNotEmpty)
          ? toast.trim()
          : '已执行「${btn.name}」';
      setState(() {
        _runningAction = false;
        _runningActionLabel = null;
        if (feedback.updatedUiData != null) {
          _applyUpdatedUiData(feedback.updatedUiData!);
        }
        if (feedback.updatedVariable != null) {
          _rawController.text = feedback.updatedVariable!;
        }
      });
      widget.onShowTip?.call(tipText);
      if (feedback.refreshUi) {
        await _loadDynamicLoginUi();
      }
      if (feedback.refreshExplore || feedback.updatedVariable != null) {
        widget.onAfterActionReload?.call();
      }
    } on TimeoutException {
      if (!mounted || seq != _actionSeq) {
        return;
      }
      setState(() {
        _runningAction = false;
        _runningActionLabel = null;
      });
      widget.onShowTip?.call(
        '执行「${btn.name}」超时，请检查网络或点击右上角改用网页验证',
        isError: true,
      );
    } catch (error) {
      if (!mounted || seq != _actionSeq) {
        return;
      }
      setState(() {
        _runningAction = false;
        _runningActionLabel = null;
      });
      widget.onShowTip?.call('执行「${btn.name}」失败: $error', isError: true);
    }
  }

  Future<void> _handleOpenWebViewTap() async {
    final opener = widget.onOpenWebView;
    if (opener == null || _runningAction || _saving) {
      return;
    }
    final seq = ++_actionSeq;
    setState(() {
      _runningAction = true;
      _runningActionLabel = '正在打开网页验证';
    });
    try {
      await opener();
    } catch (error) {
      if (mounted && seq == _actionSeq) {
        widget.onShowTip?.call('打开网页验证失败: $error', isError: true);
      }
    } finally {
      if (mounted && seq == _actionSeq) {
        setState(() {
          _runningAction = false;
          _runningActionLabel = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _rawController.dispose();
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
    });
    try {
      var nextValue = '';
      if (_fieldControllers.isNotEmpty || _selectedChoices.isNotEmpty) {
        final merged = _decodeVariableMap(_rawController.text);
        for (final entry in _fieldControllers.entries) {
          final value = entry.value.text;
          if (value.isEmpty) {
            merged.remove(entry.key);
          } else {
            merged[entry.key] = value;
          }
        }
        for (final entry in _selectedChoices.entries) {
          if (entry.value.isEmpty) {
            merged.remove(entry.key);
          } else {
            merged[entry.key] = entry.value;
          }
        }
        nextValue = merged.isEmpty ? '' : jsonEncode(merged);
      } else {
        nextValue = _rawController.text.trim();
      }
      await widget.onSaveVariable(nextValue);
      if (mounted) {
        widget.onShowTip?.call('已保存配置并刷新');
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
        });
        widget.onShowTip?.call(
          '保存失败: $error',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final hasNonButtonControl =
        _items.any((item) => item.type.toLowerCase() != 'button');

    final orderedChildren = <Widget>[];
    final pendingButtons = <RowUiItem>[];

    void flushButtons() {
      if (pendingButtons.isEmpty) {
        return;
      }
      final snapshot = List<RowUiItem>.from(pendingButtons);
      pendingButtons.clear();
      orderedChildren.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: snapshot
              .map(
                (btn) => MinimalPill(
                  label: btn.name,
                  onTap: (_saving || _runningAction)
                      ? null
                      : () => unawaited(_handleButtonTap(btn)),
                ),
              )
              .toList(growable: false),
        ),
      );
      orderedChildren.add(const SizedBox(height: 12));
    }

    for (final item in _items) {
      final itemType = item.type.toLowerCase();
      if (itemType == 'button') {
        final act = item.action?.trim() ?? '';
        if (act.isEmpty &&
            (item.name.contains('===') ||
                item.name.contains('---') ||
                item.name.contains('───'))) {
          flushButtons();
          orderedChildren.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Center(
                child: Text(
                  item.name,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.inkMuted,
                      ),
                ),
              ),
            ),
          );
          continue;
        }
        pendingButtons.add(item);
        continue;
      }

      flushButtons();
      orderedChildren.add(
        Text(
          item.name,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.inkPrimary,
                fontWeight: FontWeight.w600,
              ),
        ),
      );
      orderedChildren.add(const SizedBox(height: 6));
      if (itemType == 'toggle') {
        final options =
            item.chars.isNotEmpty ? item.chars : const <String>['开', '关'];
        final current = _selectedChoices[item.name] ?? options.first;
        orderedChildren.add(
          MinimalPill(
            label: '$current (点击切换)',
            selected: true,
            onTap: () {
              final idx = options.indexOf(current);
              final next = options[(idx + 1) % options.length];
              setState(() => _selectedChoices[item.name] = next);
            },
          ),
        );
      } else if (itemType == 'select') {
        orderedChildren.add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final opt in item.chars)
                MinimalPill(
                  label: opt,
                  selected: _selectedChoices[item.name] == opt,
                  onTap: () => setState(() => _selectedChoices[item.name] = opt),
                ),
            ],
          ),
        );
      } else {
        orderedChildren.add(
          TextField(
            controller: _fieldControllers[item.name],
            obscureText: itemType == 'password',
            decoration: InputDecoration(
              hintText: '输入 ${item.name}',
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        );
      }
      orderedChildren.add(const SizedBox(height: 10));
    }
    flushButtons();

    final finish = AppComponentStyle.of(context);
    final maxSheetHeight = (MediaQuery.sizeOf(context).height * 0.78).clamp(280.0, 520.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.source.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: 18,
                      fontFamily: finish.serif ? 'serif' : null,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.onOpenWebView != null)
                  IconButton(
                    tooltip: '网页 / 人机验证',
                    onPressed: (_saving || _runningAction)
                        ? null
                        : () => unawaited(_handleOpenWebViewTap()),
                    icon: Icon(
                      Icons.verified_user_outlined,
                      size: 19,
                      color: tokens.inkSecondary,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  tooltip: '保存并刷新',
                  onPressed:
                      (_saving || _runningAction) ? null : () => _save(),
                  icon: _saving
                      ? SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: tokens.accent,
                          ),
                        )
                      : Icon(
                          Icons.check_rounded,
                          size: 19,
                          color: tokens.accent,
                        ),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: tokens.inkMuted,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          const HairlineDivider(),
          if (_loadingUi || _runningAction) ...<Widget>[
            const LinearProgressIndicator(minHeight: 2),
            if (_runningAction)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(
                  '正在执行「${_runningActionLabel ?? '操作'}」…',
                  style: TextStyle(
                    color: tokens.accent,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  ...orderedChildren,
                  if (!hasNonButtonControl) ...<Widget>[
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
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverTipPopup extends StatefulWidget {
  const _DiscoverTipPopup({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  State<_DiscoverTipPopup> createState() => _DiscoverTipPopupState();
}

class _DiscoverTipPopupState extends State<_DiscoverTipPopup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.dialog,
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.settle,
    );
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.14),
      end: Offset.zero,
    ).animate(curved);
    _controller.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context) && _controller.isAnimating) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final finish = AppComponentStyle.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final toneColor = widget.isError ? errorColor : tokens.accent;
    final badgeBg = widget.isError
        ? errorColor.withValues(alpha: 0.14)
        : tokens.accentSoft;
    final radius = finish.radius(tokens, AppSurfaceRole.menu);
    final topOffset = MediaQuery.paddingOf(context).top + 16;

    return Positioned(
      top: topOffset,
      left: 20,
      right: 20,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 220),
          child: FadeTransition(
            opacity: _opacity,
            child: SlideTransition(
              position: _slide,
              child: DecoratedBox(
                key: const Key('discover-tip-popup'),
                decoration: finish.decoration(
                  tokens,
                  AppSurfaceRole.menu,
                  elevated: true,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  shape: RoundedRectangleBorder(borderRadius: radius),
                  clipBehavior: Clip.antiAlias,
                  child: finish.adorn(
                    tokens,
                    AppSurfaceRole.menu,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 28,
                            height: 28,
                            margin: const EdgeInsets.only(top: 1),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              widget.isError
                                  ? Icons.error_outline_rounded
                                  : Icons.tips_and_updates_outlined,
                              size: 16,
                              color: toneColor,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            fit: FlexFit.loose,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  widget.isError ? '操作失败' : '操作提示',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        color: toneColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Flexible(
                                  fit: FlexFit.loose,
                                  child: SingleChildScrollView(
                                    child: Text(
                                      widget.message,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: tokens.inkPrimary,
                                            height: 1.4,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            onPressed: widget.onDismiss,
                            tooltip: '关闭提示',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: tokens.inkMuted,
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
        ),
      ),
    );
  }
}
