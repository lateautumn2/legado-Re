import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:core_domain/core_domain.dart';
import 'package:core_network/core_network.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/src/discover_kind_partitioner.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:feature_discover/src/widgets/discover_book_items.dart';
import 'package:feature_discover/src/widgets/discover_config_sheet.dart';
import 'package:feature_discover/src/widgets/discover_kind_picker.dart';
import 'package:feature_discover/src/widgets/discover_source_picker.dart';
import 'package:feature_discover/src/widgets/discover_tip_popup.dart';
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
    this.onAddToBookshelf,
    this.onSearchSameTitle,
    this.initialSelectedSourceUrl,
    this.onSelectedSourceChanged,
    this.initialGridView,
    this.onGridViewChanged,
    this.recentSourceUrls = const <String>[],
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
  )? onExploreGuarded;
  final Future<bool> Function(
    String url,
    String title,
    Map<String, String> headers,
  )? onVerifyInWebView;
  final ValueChanged<DiscoverSearchBook>? onOpenBookInfo;
  final ValueChanged<DiscoverSearchBook>? onAddToBookshelf;
  final ValueChanged<DiscoverSearchBook>? onSearchSameTitle;
  final String? initialSelectedSourceUrl;
  final ValueChanged<String>? onSelectedSourceChanged;
  final bool? initialGridView;
  final ValueChanged<bool>? onGridViewChanged;
  final List<String> recentSourceUrls;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<double> _scrollOffsetNotifier = ValueNotifier<double>(0);
  final DiscoverSnapshotCache _snapshots = DiscoverSnapshotCache(maxEntries: 6);
  final Map<
    String,
    ({String key, List<ExploreKind> kinds, PartitionedExploreKinds partitioned})
  >
  _kindsCache =
      <
        String,
        ({
          String key,
          List<ExploreKind> kinds,
          PartitionedExploreKinds partitioned,
        })
      >{};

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
  bool _showScrollTop = false;
  bool _isScrolled = false;
  bool _showFloatingCategories = true;
  double _lastScrollOffset = 0;
  String? _errorText;
  String? _challengeUrl;
  Map<String, String> _challengeHeaders = const <String, String>{};
  String? _activeSourceKey;
  List<DiscoverSearchBook> _books = const <DiscoverSearchBook>[];
  String? _activeSnapshotKindUrl;

  late bool _isGridView;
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

  PartitionedExploreKinds _partitionFor(BookSource? source) {
    if (source == null) {
      return (
        banners: const <String>[],
        actions: const <ExploreKind>[],
        groups: const <ExplorePrimaryGroup>[],
      );
    }
    final key = computeDiscoverSourceKey(source);
    final cached = _kindsCache[source.url];
    if (cached != null && cached.key == key) {
      return cached.partitioned;
    }
    final fallbackRaw = (source.hasJsExplore || source.isQysg)
        ? const <ExploreKind>[]
        : BookSource.parseExploreKinds(source.exploreUrl);
    if (fallbackRaw.isEmpty) {
      return (
        banners: const <String>[],
        actions: const <ExploreKind>[],
        groups: const <ExplorePrimaryGroup>[],
      );
    }
    return partitionExploreKinds(source, fallbackRaw);
  }

  void _storeKinds(BookSource source, String cacheKey, List<ExploreKind> kinds) {
    _kindsCache[source.url] = (
      key: cacheKey,
      kinds: kinds,
      partitioned: partitionExploreKinds(source, kinds),
    );
  }

  @override
  void initState() {
    super.initState();
    _selectedSourceUrl = widget.initialSelectedSourceUrl;
    _isGridView = widget.initialGridView ?? false;
    _scrollController.addListener(_handleScrollChange);
    unawaited(_loadInitialIfReady());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScrollChange)
      ..dispose();
    _scrollOffsetNotifier.dispose();
    _dismissDiscoverTip();
    super.dispose();
  }

  void _handleScrollChange() {
    if (!_scrollController.hasClients) return;
    final offset = _scrollController.offset.clamp(0.0, double.infinity);
    final delta = offset - _lastScrollOffset;
    _lastScrollOffset = offset;
    _scrollOffsetNotifier.value = offset;

    final shouldShowTop = offset > 480;
    final scrolled = offset > 8;
    var nextShowCats = _showFloatingCategories;
    if (offset <= 80) {
      nextShowCats = true;
    } else if (delta > 6) {
      nextShowCats = false;
    } else if (delta < -6) {
      nextShowCats = true;
    }

    if ((shouldShowTop != _showScrollTop ||
            scrolled != _isScrolled ||
            nextShowCats != _showFloatingCategories) &&
        mounted) {
      setState(() {
        _showScrollTop = shouldShowTop;
        _isScrolled = scrolled;
        _showFloatingCategories = nextShowCats;
      });
    }
    final sourceKey = _activeSourceKey;
    final kindUrl = _activeSnapshotKindUrl;
    if (sourceKey != null && kindUrl != null && _books.isNotEmpty) {
      _snapshots.updateScrollOffset(sourceKey, kindUrl, offset);
    }
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    if (AppMotion.reduced(context)) {
      _scrollController.jumpTo(0);
    } else {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 280),
          curve: AppMotion.settle,
        ),
      );
    }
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
      builder: (_) => DiscoverTipPopup(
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
    if (widget.initialGridView != null &&
        widget.initialGridView != oldWidget.initialGridView &&
        widget.initialGridView != _isGridView) {
      _isGridView = widget.initialGridView!;
    }
    final source = _selectedSource;
    final nextKey = source == null ? null : computeDiscoverSourceKey(source);
    if (nextKey != _activeSourceKey) {
      unawaited(_loadInitialIfReady());
    }
  }

  Future<void> _loadInitialIfReady({
    bool allowAutoVerify = true,
    bool refreshKinds = false,
  }) async {
    final source = _selectedSource;
    final cacheKey = source == null ? null : computeDiscoverSourceKey(source);
    if (refreshKinds && _resolvingKinds && _activeSourceKey == cacheKey) return;
    final gen = ++_requestGeneration;
    final oldGroups = refreshKinds && cacheKey == _activeSourceKey
        ? _partitionFor(source).groups
        : const <ExplorePrimaryGroup>[];
    final oldGroupTitle = oldGroups.isEmpty
        ? null
        : oldGroups[_selectedPrimaryIdx.clamp(0, oldGroups.length - 1)].title;
    final oldKind = currentExploreKind(
      oldGroups,
      _selectedPrimaryIdx,
      _selectedKindIdx,
    );
    final keepVisible = oldGroups.isNotEmpty;

    setState(() {
      if (_activeSourceKey != cacheKey) {
        _selectedPrimaryIdx = 0;
        _selectedKindIdx = 0;
      }
      _activeSourceKey = cacheKey;
      if (!keepVisible) {
        _books = const <DiscoverSearchBook>[];
        _activeSnapshotKindUrl = null;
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
            _showDiscoverTip('未能更新分类，仍使用上次的分类', isError: true);
            setState(() => _resolvingKinds = false);
          } else {
            if (refreshKinds) {
              _snapshots.removeForSource(cacheKey);
            }
            setState(() {
              _storeKinds(source, cacheKey, resolved);
              _resolvingKinds = false;
              _selectedPrimaryIdx = 0;
              _selectedKindIdx = 0;
              if (oldGroupTitle != null) {
                final groups = _partitionFor(source).groups;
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
          _showDiscoverTip('未能更新分类，仍使用上次的分类', isError: true);
        }
      } else {
        setState(() {
          _storeKinds(
            source,
            cacheKey,
            BookSource.parseExploreKinds(source.exploreUrl),
          );
          _selectedPrimaryIdx = 0;
          _selectedKindIdx = 0;
        });
      }
    }

    if (!mounted || gen != _requestGeneration) {
      return;
    }
    final kind = currentExploreKind(
      _partitionFor(source).groups,
      _selectedPrimaryIdx,
      _selectedKindIdx,
    );
    if (kind != null && kind.hasUrl) {
      await _loadExplore(
        reset: true,
        allowAutoVerify: allowAutoVerify,
        useSnapshot: !refreshKinds,
      );
    }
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
    bool useSnapshot = false,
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
    final sourceKey = computeDiscoverSourceKey(source);
    final kind = currentExploreKind(
      _partitionFor(source).groups,
      _selectedPrimaryIdx,
      _selectedKindIdx,
    );
    final kindUrl = kind?.url;
    final nextPage = reset ? 1 : _page + 1;
    final requestKey = (sourceKey, kindUrl, nextPage);
    if (_loading && _loadingExploreKey == requestKey) return;
    final gen = ++_requestGeneration;

    // Stale-while-revalidate: immediately paint cached snapshot so switching
    // between sources/categories feels instant, then revalidate quietly.
    DiscoverPageSnapshot? snapshot;
    if (reset && useSnapshot && kindUrl != null && kindUrl.isNotEmpty) {
      snapshot = _snapshots.get(sourceKey, kindUrl);
    }

    if (reset) {
      setState(() {
        _showFloatingCategories = true;
        _activeSnapshotKindUrl = kindUrl;
        if (snapshot != null && snapshot.books.isNotEmpty) {
          _page = snapshot.page;
          _hasMore = snapshot.hasMore;
          _books = snapshot.books;
        } else {
          _page = 1;
          _hasMore = false;
          _books = const <DiscoverSearchBook>[];
        }
        _loading = false;
        _errorText = null;
        _challengeUrl = null;
        _challengeHeaders = const <String, String>{};
      });
      if (_scrollController.hasClients) {
        final targetOffset = snapshot?.scrollOffset ?? 0.0;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || gen != _requestGeneration) return;
          if (_scrollController.hasClients) {
            final clamped = targetOffset.clamp(
              0.0,
              _scrollController.position.maxScrollExtent,
            );
            _scrollController.jumpTo(clamped);
          }
        });
      }
    }

    if (kind == null || kindUrl == null || !kind.hasUrl) {
      return;
    }

    if (kind.isWebView && widget.onVerifyInWebView != null) {
      final resolvedUrl = resolveDiscoverHttpUrl(source, kindUrl);
      await _openChallengeWebView(
        url: resolvedUrl,
        title: cleanDiscoverTabLabel(kind.title),
      );
      return;
    }

    final revalidatingSnapshot = reset && snapshot != null && snapshot.books.isNotEmpty;
    setState(() {
      _loadingExploreKey = requestKey;
      _loading = true;
      _errorText = null;
      _challengeUrl = null;
      _challengeHeaders = const <String, String>{};
      if (reset && !revalidatingSnapshot) {
        _books = const <DiscoverSearchBook>[];
      }
    });

    try {
      final fetched = await (guardedHandler == null
          ? handler!(source, kindUrl, nextPage)
          : guardedHandler(
              source,
              kindUrl,
              nextPage,
              () => mounted && gen == _requestGeneration,
            ));
      if (!mounted || gen != _requestGeneration) {
        return;
      }
      setState(() {
        final baseBooks = reset ? const <DiscoverSearchBook>[] : _books;
        final seen = {
          for (final book in baseBooks) (book.sourceUrl, book.bookUrl),
        };
        final added = [
          for (final book in fetched)
            if (seen.add((book.sourceUrl, book.bookUrl))) book,
        ];
        final nextBooks = <DiscoverSearchBook>[...baseBooks, ...added];
        _page = nextPage;
        _books = nextBooks;
        _hasMore = added.isNotEmpty;
        _loading = false;
        _activeSnapshotKindUrl = kindUrl;
        if (nextBooks.isNotEmpty) {
          _snapshots.put(
            sourceKey,
            kindUrl,
            DiscoverPageSnapshot(
              books: nextBooks,
              page: nextPage,
              hasMore: added.isNotEmpty,
              scrollOffset: _scrollController.hasClients
                  ? _scrollController.offset
                  : 0.0,
            ),
          );
        }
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
        if (!revalidatingSnapshot) {
          _errorText = '发现加载失败: $error';
        }
      });
      if (revalidatingSnapshot) {
        _showDiscoverTip('刷新失败，仍展示缓存结果', isError: true);
      }
    }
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
        if (!mounted) return;
        final toast = feedback.toasts.isNotEmpty
            ? feedback.toasts.last
            : feedback.message;
        if (toast != null && toast.trim().isNotEmpty) {
          _showDiscoverTip(toast.trim());
        }
        if (feedback.refreshExplore || feedback.updatedVariable != null) {
          if (_selectedSource?.url != source.url) return;
          await _loadInitialIfReady(refreshKinds: true);
        }
      } catch (error) {
        if (!mounted) return;
        _showDiscoverTip('执行操作失败: $error', isError: true);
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
      final titleText = cleanDiscoverTabLabel(actionKind.title);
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
      if (chosen == null || !mounted) return;
      final form = decodeDiscoverVariableStrings(source.variable);
      form[actionKind.title] = chosen;
      await _dispatchExploreAction(source, actionKind, form);
      return;
    }

    if (actionKind.isTextControl) {
      final tokens = context.tokens;
      final controller = TextEditingController(
        text: actionKind.defaultValue ?? '',
      );
      final titleText = cleanDiscoverTabLabel(actionKind.title);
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
                  hintText:
                      actionKind.viewName?.replaceAll("'", '') ??
                      '输入$titleText',
                  filled: true,
                  fillColor: tokens.cardSurfaceSubtle,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: tokens.hairlineBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: tokens.hairlineBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: tokens.accent),
                  ),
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
                  onTap: () => Navigator.of(
                    sheetContext,
                  ).pop(controller.text.trim()),
                ),
              ),
            ],
          ),
        );
      } finally {
        controller.dispose();
      }
      if (submitted == null || !mounted) return;
      final form = decodeDiscoverVariableStrings(source.variable);
      form[actionKind.title] = submitted;
      await _dispatchExploreAction(source, actionKind, form);
      return;
    }

    if (actionKind.isToggleControl && actionKind.chars.isNotEmpty) {
      final idx = actionKind.chars.indexOf(actionKind.defaultValue ?? '');
      final next = actionKind.chars[(idx + 1) % actionKind.chars.length];
      final form = decodeDiscoverVariableStrings(source.variable);
      form[actionKind.title] = next;
      await _dispatchExploreAction(source, actionKind, form);
      return;
    }

    final rawAction = (actionKind.action ?? actionKind.url ?? '').trim();
    if (!source.isQysg && actionKind.isWebView && actionKind.hasUrl) {
      await _openChallengeWebView(
        url: resolveDiscoverHttpUrl(source, actionKind.url!),
        title: cleanDiscoverTabLabel(actionKind.title),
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
        title: cleanDiscoverTabLabel(actionKind.title),
        retryInitialIfVerified: true,
      );
      return;
    }

    await _dispatchExploreAction(
      source,
      actionKind,
      decodeDiscoverVariableStrings(source.variable),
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

  void _toggleViewMode() {
    final next = !_isGridView;
    setState(() => _isGridView = next);
    widget.onGridViewChanged?.call(next);
  }

  void _selectSource(BookSource item) {
    setState(() {
      _selectedSourceUrl = item.url;
      _selectedPrimaryIdx = 0;
      _selectedKindIdx = 0;
      _books = const <DiscoverSearchBook>[];
      _activeSnapshotKindUrl = null;
      _errorText = null;
      _challengeUrl = null;
      _challengeHeaders = const <String, String>{};
    });
    widget.onSelectedSourceChanged?.call(item.url);
    unawaited(_loadInitialIfReady());
  }

  void _showSourcePicker() {
    final sources = _exploreSources;
    if (sources.isEmpty) return;
    final kindCounts = <String, int>{
      for (final entry in _kindsCache.entries)
        entry.key: countBrowseableKinds(entry.value.kinds),
    };
    unawaited(
      showDiscoverSourcePicker(
        context: context,
        sources: sources,
        selectedSource: _selectedSource,
        kindCountsByUrl: kindCounts,
        recentSourceUrls: widget.recentSourceUrls,
        onSelected: _selectSource,
      ),
    );
  }

  void _openDiscoverConfigSheet(BookSource source) {
    final initialItems = BookSource.parseLoginUi(source.loginUi);
    unawaited(
      showFloatingSheet<void>(
        context: context,
        contentPadding: EdgeInsets.zero,
        builder: (sheetContext) => DiscoverVariableSheetBody(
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
                  final resolved = resolveDiscoverHttpUrl(source, targetUrl);
                  if (!resolved.startsWith('http://') &&
                      !resolved.startsWith('https://')) {
                    return;
                  }
                  final ok = await _openChallengeWebView(
                    url: resolved,
                    title: title,
                  );
                  if (ok && mounted && _selectedSource?.url == source.url) {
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
                  if (!sheetContext.mounted) return;
                  Navigator.of(sheetContext).pop();
                  final trimmedDyn = dynamicUrl?.trim() ?? '';
                  final useChallengeUrl =
                      _challengeUrl != null &&
                      _challengeUrl!.trim().isNotEmpty &&
                      _selectedSource?.url == source.url;
                  final target =
                      (!trimmedDyn.startsWith('[') &&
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
                  if (ok && mounted && _selectedSource?.url == source.url) {
                    await _loadInitialIfReady(allowAutoVerify: false);
                  }
                },
          onAfterActionReload: () {
            if (!mounted || _selectedSource?.url != source.url) return;
            unawaited(_loadInitialIfReady(refreshKinds: true));
          },
          onShowTip: _showDiscoverTip,
          onSaveVariable: (newVar) async {
            await widget.onSaveSourceVariable!(source, newVar);
            if (!mounted || _selectedSource?.url != source.url) return;
            unawaited(_loadInitialIfReady(refreshKinds: true));
          },
        ),
      ),
    );
  }

  void _openBookQuickMenu(DiscoverSearchBook book) {
    unawaited(
      showDiscoverBookQuickMenu(
        context: context,
        book: book,
        onOpenInfo: widget.onOpenBookInfo == null
            ? null
            : () => widget.onOpenBookInfo!(book),
        onAddToBookshelf: widget.onAddToBookshelf == null
            ? null
            : () => widget.onAddToBookshelf!(book),
        onSearchSameTitle: widget.onSearchSameTitle == null
            ? null
            : () => widget.onSearchSameTitle!(book),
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
    final isLiquid = tokens.appStyle == AppStyle.liquidGlass;
    final sources = _exploreSources;
    final selected = _selectedSource;
    final partitioned = _partitionFor(selected);
    final banners = partitioned.banners;
    final actions = partitioned.actions;
    final groups = partitioned.groups;
    final activePrimaryIdx = groups.isEmpty
        ? 0
        : _selectedPrimaryIdx.clamp(0, groups.length - 1);
    final secondaryKinds = groups.isEmpty
        ? const <ExploreKind>[]
        : groups[activePrimaryIdx].children;
    final showPrimaryBar =
        groups.length > 1 ||
        (groups.length == 1 && groups.first.title.isNotEmpty);
    final activeKindIdx = secondaryKinds.isEmpty
        ? 0
        : _selectedKindIdx.clamp(0, secondaryKinds.length - 1);
    final topPadding = MediaQuery.paddingOf(context).top;
    final bottomPadding =
        MediaQuery.paddingOf(context).bottom +
        AdaptiveShell.floatingDockReserveHeight +
        24;

    const toolbarHeight = 56.0;
    final topBarTotalHeight = topPadding + toolbarHeight;
    final hasBanner = banners.isNotEmpty;
    final hasActions = actions.isNotEmpty && selected != null;
    final hasCollapsibleControls = hasBanner || hasActions;
    final collapsibleHeight =
        (hasBanner ? 22.0 : 0.0) +
        (hasBanner && hasActions ? 8.0 : 0.0) +
        (hasActions ? 38.0 : 0.0) +
        (hasCollapsibleControls ? 8.0 : 0.0);

    final hasCategoryBars = showPrimaryBar || secondaryKinds.isNotEmpty;
    final categoryBarHeight =
        (showPrimaryBar ? 38.0 : 0.0) +
        (showPrimaryBar && secondaryKinds.isNotEmpty ? 8.0 : 0.0) +
        (secondaryKinds.isNotEmpty ? 38.0 : 0.0) +
        (hasCategoryBars ? 12.0 : 0.0);

    final reducedMotion = AppMotion.reduced(context);

    final categoryBarContent = hasCategoryBars
        ? Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 16, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (showPrimaryBar) ...<Widget>[
                  SizedBox(
                    height: 38,
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: ListView.separated(
                            key: ValueKey<String>('primary-${selected?.url}'),
                            scrollDirection: Axis.horizontal,
                            itemCount: groups.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final label = cleanDiscoverTabLabel(
                                groups[index].title,
                              );
                              return MinimalPill(
                                label: label.isEmpty ? '分组' : label,
                                selected: activePrimaryIdx == index,
                                onTap: () {
                                  setState(() {
                                    _selectedPrimaryIdx = index;
                                    _selectedKindIdx = 0;
                                  });
                                  unawaited(
                                    _loadExplore(
                                      reset: true,
                                      useSnapshot: true,
                                    ),
                                  );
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
                            onTap: () => unawaited(
                              showDiscoverGroupPicker(
                                context: context,
                                groupTitles: [
                                  for (final g in groups)
                                    cleanDiscoverTabLabel(g.title),
                                ],
                                activeIndex: activePrimaryIdx,
                                onSelected: (i) {
                                  setState(() {
                                    _selectedPrimaryIdx = i;
                                    _selectedKindIdx = 0;
                                  });
                                  unawaited(
                                    _loadExplore(
                                      reset: true,
                                      useSnapshot: true,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (secondaryKinds.isNotEmpty) const SizedBox(height: 8),
                ],
                if (secondaryKinds.isNotEmpty)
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
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final kind = secondaryKinds[index];
                              final label = cleanDiscoverTabLabel(kind.title);
                              return MinimalPill(
                                label: label.isEmpty ? '分类' : label,
                                selected: activeKindIdx == index,
                                onTap: () {
                                  setState(() => _selectedKindIdx = index);
                                  unawaited(
                                    _loadExplore(
                                      reset: true,
                                      useSnapshot: true,
                                    ),
                                  );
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
                            onTap: () => unawaited(
                              showDiscoverKindPicker(
                                context: context,
                                kindTitles: [
                                  for (final k in secondaryKinds)
                                    cleanDiscoverTabLabel(k.title),
                                ],
                                activeIndex: activeKindIdx,
                                onSelected: (i) {
                                  setState(() => _selectedKindIdx = i);
                                  unawaited(
                                    _loadExplore(
                                      reset: true,
                                      useSnapshot: true,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          )
        : const SizedBox.shrink();

    return Stack(
      children: <Widget>[
        // Back layer: full-height scrollable content.
        NotificationListener<ScrollNotification>(
          onNotification: _onExploreScroll,
          child: RefreshIndicator(
            onRefresh: () => _loadExplore(reset: true, useSnapshot: false),
            color: tokens.accent,
            edgeOffset: topBarTotalHeight + (hasCategoryBars ? categoryBarHeight : 0),
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                // Exact space reserved for the pinned frosted top bar.
                SliverToBoxAdapter(
                  child: SizedBox(height: topBarTotalHeight),
                ),

                // Collapsible banner + interactive actions (scroll away cleanly).
                if (hasCollapsibleControls)
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: collapsibleHeight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (hasBanner) ...<Widget>[
                              SizedBox(
                                height: 22,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    banners.first,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: tokens.inkMuted),
                                  ),
                                ),
                              ),
                              if (hasActions) const SizedBox(height: 8),
                            ],
                            if (hasActions)
                              SizedBox(
                                height: 38,
                                child: ListView.separated(
                                  key: ValueKey<String>(
                                    'actions-${selected.url}',
                                  ),
                                  scrollDirection: Axis.horizontal,
                                  itemCount: actions.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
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
                                      label: formatDiscoverActionLabel(
                                        actionKind,
                                      ),
                                      icon: icon,
                                      selected:
                                          actionKind.isSelectControl &&
                                          (actionKind.defaultValue
                                                  ?.trim()
                                                  .isNotEmpty ??
                                              false),
                                      onTap: () => unawaited(
                                        _runExploreAction(selected, actionKind),
                                      ),
                                    );
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // Exact space reserved for the floating category bar at scroll 0.
                if (hasCategoryBars)
                  SliverToBoxAdapter(
                    child: SizedBox(height: categoryBarHeight),
                  ),

                // Content area.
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
                    icon: widget.sources.isEmpty
                        ? Icons.add_rounded
                        : Icons.tune_rounded,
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
                    onTap: sources.length > 1
                        ? _showSourcePicker
                        : widget.onOpenSources,
                  )
                else if ((_loading || _resolvingKinds) && _books.isEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
                    sliver: DiscoverSkeletonSliver(isGridView: _isGridView),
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
                                  selected:
                                      _challengeUrl == null ||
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
                      sliver: buildDiscoverBookGridSliver(
                        context,
                        books: _books,
                        onOpenBookInfo: widget.onOpenBookInfo,
                        onLongPressBook: _openBookQuickMenu,
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      sliver: SliverList.separated(
                        itemCount: _books.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final book = _books[index];
                          return DiscoverBookListCard(
                            item: book,
                            onTap: widget.onOpenBookInfo == null
                                ? null
                                : () => widget.onOpenBookInfo!(book),
                            onLongPress: () => _openBookQuickMenu(book),
                          );
                        },
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, bottomPadding),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: DiscoverPaginationFooter(
                          loading: _loading,
                          hasMore: _hasMore,
                          currentPage: _page,
                          errorText: _errorText,
                          onLoadNext: () =>
                              unawaited(_loadExplore(reset: false)),
                          onRetry: () async {
                            final challengeUrl = _challengeUrl;
                            if (challengeUrl != null &&
                                widget.onVerifyInWebView != null) {
                              final ok = await _openChallengeWebView(
                                url: challengeUrl,
                                title: '${selected.name} - 人机验证',
                                headers: _challengeHeaders,
                              );
                              if (!ok || !mounted) return;
                            }
                            await _loadExplore(reset: false);
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // Middle layer: floating frosted category bar anchored strictly BELOW
        // the top bar (never hidden behind status bar or AppBar!).
        if (hasCategoryBars)
          ValueListenableBuilder<double>(
            valueListenable: _scrollOffsetNotifier,
            builder: (context, offset, child) {
              final followDelta =
                  (collapsibleHeight - offset).clamp(0.0, collapsibleHeight);
              final hiddenByDirection =
                  offset > collapsibleHeight + 4 && !_showFloatingCategories;
              return Positioned(
                top: topBarTotalHeight + followDelta,
                left: 0,
                right: 0,
                child: ClipRect(
                  child: AnimatedSlide(
                    offset: hiddenByDirection
                        ? const Offset(0, -1.05)
                        : Offset.zero,
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: AnimatedOpacity(
                      opacity: hiddenByDirection ? 0.0 : 1.0,
                      duration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      child: IgnorePointer(
                        ignoring: hiddenByDirection,
                        child: child,
                      ),
                    ),
                  ),
                ),
              );
            },
            child: ClipRect(
              child: BackdropFilter(
                enabled: isLiquid,
                filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isLiquid
                        ? tokens.canvasBg.withValues(alpha: 0.78)
                        : tokens.canvasBg,
                    border: Border(
                      bottom: BorderSide(
                        color: tokens.hairlineBorder,
                        width: tokens.hairlineWidth,
                      ),
                    ),
                  ),
                  child: categoryBarContent,
                ),
              ),
            ),
          ),

        // Top layer: pinned frosted source title bar.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topBarTotalHeight,
          child: ClipRect(
            child: BackdropFilter(
              enabled: isLiquid,
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: isLiquid
                      ? tokens.canvasBg.withValues(
                          alpha: _isScrolled ? 0.74 : 0.94,
                        )
                      : tokens.canvasBg,
                  border: Border(
                    bottom: BorderSide(
                      color: (_isScrolled && !_showFloatingCategories) ||
                              (!hasCollapsibleControls && !hasCategoryBars)
                          ? tokens.hairlineBorder
                          : Colors.transparent,
                      width: tokens.hairlineWidth,
                    ),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, topPadding, 4, 0),
                  child: Row(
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
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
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
                      if (selected != null)
                        IconButton(
                          key: const ValueKey<String>('discover-view-toggle'),
                          tooltip: _isGridView ? '切换为列表视图' : '切换为网格视图',
                          onPressed: _toggleViewMode,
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
                      if (selected != null &&
                          widget.onSaveSourceVariable != null)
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
                ),
              ),
            ),
          ),
        ),

        if (_showScrollTop)
          Positioned(
            right: 16,
            bottom:
                MediaQuery.paddingOf(context).bottom +
                AdaptiveShell.floatingDockReserveHeight +
                16,
            child: ClipOval(
              child: BackdropFilter(
                enabled: isLiquid,
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Material(
                  color: isLiquid
                      ? tokens.cardSurface.withValues(alpha: 0.56)
                      : tokens.cardSurface,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: isLiquid
                          ? Colors.white.withValues(alpha: 0.36)
                          : tokens.hairlineBorder,
                      width: tokens.hairlineWidth,
                    ),
                  ),
                  child: IconButton(
                    key: const ValueKey<String>('discover-scroll-top'),
                    tooltip: '回到顶部',
                    onPressed: _scrollToTop,
                    icon: Icon(
                      Icons.arrow_upward_rounded,
                      size: 20,
                      color: tokens.inkPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
