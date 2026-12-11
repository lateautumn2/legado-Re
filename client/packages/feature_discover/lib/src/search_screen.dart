import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:feature_discover/src/search_title_match.dart';
import 'package:material_ui/material_ui.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.bookshelfBooks,
    required this.historyKeywords,
    required this.availableSources,
    this.onSearch,
    this.onSearchWithGuard,
    required this.onRecordKeyword,
    this.onRemoveKeyword,
    this.onClearKeywords,
    this.onOpenBookshelfBook,
    this.onOpenResult,
  }) : assert(onSearch != null || onSearchWithGuard != null);

  final List<Book> bookshelfBooks;
  final List<SearchKeyword> historyKeywords;
  final List<BookSource> availableSources;
  final Future<List<DiscoverSearchBook>> Function(
    String keyword, {
    Set<String>? sourceUrls,
  })?
  onSearch;
  final Future<List<DiscoverSearchBook>> Function(
    String keyword, {
    Set<String>? sourceUrls,
    required bool Function() keepRunning,
  })?
  onSearchWithGuard;
  final Future<void> Function(String keyword) onRecordKeyword;
  final Future<void> Function(String word)? onRemoveKeyword;
  final Future<void> Function()? onClearKeywords;
  final ValueChanged<Book>? onOpenBookshelfBook;
  final ValueChanged<DiscoverSearchBook>? onOpenResult;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Set<String>? _selectedSources;
  int _searchVersion = 0;
  bool _searching = false;
  String? _pendingKeyword;
  Set<String>? _pendingScope;
  bool _showInputHelp = true;
  String? _errorMessage;
  Map<BookSearchMatch, List<DiscoverSearchBook>> _matches = const {};
  BookSearchMatch _activeMatch = BookSearchMatch.exact;

  static const _tabLabels = {
    BookSearchMatch.exact: '精准匹配',
    BookSearchMatch.contains: '包含匹配',
    BookSearchMatch.fuzzy: '模糊匹配',
  };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<Book> get _matchingShelfBooks {
    final query = _controller.text.trim().toLowerCase();
    if (query.isEmpty) {
      return const <Book>[];
    }
    return widget.bookshelfBooks
        .where(
          (b) =>
              b.title.toLowerCase().contains(query) ||
              b.author.toLowerCase().contains(query),
        )
        .take(5)
        .toList(growable: false);
  }

  bool _sameScope(Set<String>? a, Set<String>? b) {
    if (a == null || b == null) return a == b;
    return a.length == b.length && a.containsAll(b);
  }

  Future<void> _submit([String? presetWord]) async {
    final keyword = (presetWord ?? _controller.text).trim();
    if (keyword.isEmpty) {
      return;
    }
    final scope = _selectedSources;
    if (_searching &&
        _pendingKeyword == keyword &&
        _sameScope(_pendingScope, scope)) {
      return;
    }
    _pendingKeyword = keyword;
    _pendingScope = scope;
    if (presetWord != null) {
      _controller.text = keyword;
    }
    FocusScope.of(context).unfocus();

    setState(() {
      _searching = true;
      _showInputHelp = false;
      _errorMessage = null;
      _matches = const {};
      _activeMatch = BookSearchMatch.exact;
    });

    final version = ++_searchVersion;
    unawaited(widget.onRecordKeyword(keyword));
    try {
      final guardedSearch = widget.onSearchWithGuard;
      final results = await (guardedSearch == null
          ? widget.onSearch!(keyword, sourceUrls: scope)
          : guardedSearch(
              keyword,
              sourceUrls: scope,
              keepRunning: () => mounted && version == _searchVersion,
            ));
      if (!mounted || version != _searchVersion) {
        return;
      }
      final matches = <BookSearchMatch, List<DiscoverSearchBook>>{
        for (final type in BookSearchMatch.values) type: [],
      };
      for (final result in results) {
        matches[classifyBookSearchTitle(result.title, keyword)]!.add(result);
      }
      final firstMatch = BookSearchMatch.values.firstWhere(
        (type) => matches[type]!.isNotEmpty,
        orElse: () => BookSearchMatch.exact,
      );
      setState(() {
        _matches = matches;
        _activeMatch = firstMatch;
        _searching = false;
      });
    } catch (error) {
      if (!mounted || version != _searchVersion) {
        return;
      }
      setState(() {
        _searching = false;
        _errorMessage = '搜索异常: $error';
      });
    }
  }

  Future<void> _showScopeSelector() async {
    FocusScope.of(context).unfocus();
    final selection = await showFloatingSheet<Set<String>>(
      context: context,
      title: '筛选搜索书源',
      builder: (_) => _SearchSourcePicker(
        sources: widget.availableSources.where(_canSearch).toList(),
        selected: _selectedSources,
      ),
    );
    if (!mounted || selection == null) return;
    final nextScope = selection.isEmpty ? null : Set<String>.unmodifiable(selection);
    if (_sameScope(_selectedSources, nextScope)) return;
    final shouldSearch = !_showInputHelp && _controller.text.trim().isNotEmpty;
    setState(() {
      _selectedSources = nextScope;
      _matches = const {};
    });
    if (shouldSearch) await _submit();
  }

  static bool _canSearch(BookSource source) =>
      source.enabled && (source.searchUrl?.trim().isNotEmpty ?? false);

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final shelfMatches = _matchingShelfBooks;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 12, 8),
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: '返回',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: FloatingCard(
                      elevated: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      borderRadius: 99,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: tokens.inkMuted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _controller,
                              autofocus: true,
                              textInputAction: TextInputAction.search,
                              onChanged: (_) => setState(() {
                                _showInputHelp = true;
                              }),
                              onSubmitted: (_) => unawaited(_submit()),
                              decoration: InputDecoration(
                                hintText: _selectedSources == null
                                    ? '搜书名或作者'
                                    : '搜索已选书源（${_selectedSources!.length}）',
                                hintStyle: TextStyle(
                                  color: tokens.inkMuted,
                                  fontSize: 13.5,
                                ),
                                border: InputBorder.none,
                                isDense: true,
                              ),
                              style: TextStyle(
                                color: tokens.inkPrimary,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (_controller.text.isNotEmpty)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.close_rounded,
                                size: 17,
                                color: tokens.inkMuted,
                              ),
                              onPressed: () {
                                _controller.clear();
                                ++_searchVersion;
                                setState(() {
                                  _showInputHelp = true;
                                  _searching = false;
                                  _matches = const {};
                                  _errorMessage = null;
                                });
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: '搜索范围',
                    onPressed: _showScopeSelector,
                    icon: Icon(
                      Icons.filter_alt_outlined,
                      color: _selectedSources == null
                          ? tokens.inkPrimary
                          : tokens.accent,
                    ),
                  ),
                ],
              ),
            ),
            const HairlineDivider(),
            Expanded(
              child: _showInputHelp
                  ? _buildInputHelp(context, shelfMatches)
                  : _buildResultsBody(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputHelp(BuildContext context, List<Book> shelfMatches) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: <Widget>[
        if (shelfMatches.isNotEmpty) ...<Widget>[
          FloatingCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('书架匹配', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 10),
                ...shelfMatches.map(
                  (book) => MinimalSettingRow(
                    title: book.title,
                    subtitle: '${book.author} - ${book.originName}',
                    onTap: widget.onOpenBookshelfBook == null
                        ? null
                        : () => widget.onOpenBookshelfBook!(book),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MinimalSectionHeader(
                title: '搜索历史',
                trailingLabel:
                    widget.historyKeywords.isEmpty ||
                        widget.onClearKeywords == null
                    ? null
                    : '清空',
                onTrailingTap: () => unawaited(widget.onClearKeywords!()),
              ),
              const SizedBox(height: 10),
              if (widget.historyKeywords.isEmpty)
                Text(
                  '暂无搜索记录，输入关键词回车即可在已启用书源中聚合检索。',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.historyKeywords
                      .map(
                        (kw) => GestureDetector(
                          onLongPress: widget.onRemoveKeyword == null
                              ? null
                              : () =>
                                    unawaited(widget.onRemoveKeyword!(kw.word)),
                          child: MinimalPill(
                            label: kw.word,
                            onTap: () => unawaited(_submit(kw.word)),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResultsBody(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final match in BookSearchMatch.values)
                Expanded(
                  child: MinimalFlatTab(
                    label: _tabLabels[match]!,
                    count: _searching || _errorMessage != null
                        ? null
                        : '${_matches[match]?.length ?? 0}',
                    selected: _activeMatch == match,
                    showIndicator: true,
                    onTap: () => setState(() => _activeMatch = match),
                  ),
                ),
            ],
          ),
        ),
        const HairlineDivider(),
        Expanded(child: _buildMatchList(context)),
      ],
    );
  }

  Widget _buildMatchList(BuildContext context) {
    if (_searching) {
      return const CenteredLoading(semanticLabel: '正在搜索书籍');
    }
    final results = _matches[_activeMatch] ?? const <DiscoverSearchBook>[];
    if (_errorMessage != null || results.isEmpty) {
      final anyResults = _matches.values.any((rows) => rows.isNotEmpty);
      final message =
          _errorMessage ??
          (anyResults
              ? '没有${_tabLabels[_activeMatch]}的书籍，可查看其他标签。'
              : '没有找到匹配的书籍。试试其他关键词或更换书源。');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: FloatingCard(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ),
      );
    }

    return ListView.separated(
      key: ValueKey((_searchVersion, _activeMatch)),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = results[index];
        return BookSearchResultCard(
          title: item.title,
          author: item.author,
          sourceName: item.sourceName,
          coverUrl: item.coverUrl,
          latestChapter: item.latestChapter,
          intro: item.intro,
          onTap: widget.onOpenResult == null
              ? null
              : () => widget.onOpenResult!(item),
        );
      },
    );
  }
}

class _SearchSourcePicker extends StatefulWidget {
  const _SearchSourcePicker({required this.sources, required this.selected});

  final List<BookSource> sources;
  final Set<String>? selected;

  @override
  State<_SearchSourcePicker> createState() => _SearchSourcePickerState();
}

class _SearchSourcePickerState extends State<_SearchSourcePicker> {
  late final Set<String> _selected = {
    for (final source in widget.sources)
      if (widget.selected?.contains(source.url) ?? false) source.url,
  };
  final GlobalKey _formatAnchor = GlobalKey(debugLabel: 'search-source-format');
  String _query = '';
  String _format = 'all';

  static String _formatLabel(BookSourceFormat? format) => switch (format) {
    null => '全部格式',
    BookSourceFormat.legado => '阅读书源',
    BookSourceFormat.qysg => '轻悦时光',
  };

  Future<void> _chooseFormat() async {
    final picked = await showFloatingMenu<String>(
      context: context,
      anchorKey: _formatAnchor,
      minWidth: 156,
      maxWidth: 210,
      items: [
        FloatingMenuItem(
          value: 'all',
          label: _formatLabel(null),
          selected: _format == 'all',
        ),
        for (final format in BookSourceFormat.values)
          FloatingMenuItem(
            value: format.name,
            label: _formatLabel(format),
            selected: _format == format.name,
          ),
      ],
    );
    if (mounted && picked != null) setState(() => _format = picked);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final activeFormat = BookSourceFormat.values
        .where((format) => format.name == _format)
        .firstOrNull;
    final visible = widget.sources
        .where((source) {
          return (_format == 'all' || source.format.name == _format) &&
              source.name.toLowerCase().contains(_query);
        })
        .toList(growable: false);
    final view = MediaQuery.of(context);
    final height = (view.size.height - view.viewInsets.bottom) * 0.48;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          onChanged: (value) =>
              setState(() => _query = value.trim().toLowerCase()),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: '搜索书源名称',
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            key: _formatAnchor,
            onTap: _chooseFormat,
            borderRadius: BorderRadius.circular(999),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatLabel(activeFormat),
                    style: TextStyle(
                      color: tokens.inkPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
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
        ),
        SizedBox(
          height: height.clamp(100.0, 440.0),
          child: visible.isEmpty
              ? const Center(child: Text('没有匹配的可搜索书源'))
              : ListView.builder(
                  primary: false,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final source = visible[index];
                    return CheckboxListTile(
                      key: ValueKey(source.url),
                      contentPadding: EdgeInsets.zero,
                      title: Text(source.name),
                      subtitle: Text(
                        '${_formatLabel(source.format)} · ${source.url}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      value: _selected.contains(source.url),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selected.add(source.url);
                        } else {
                          _selected.remove(source.url);
                        }
                      }),
                    );
                  },
                ),
        ),
        const HairlineDivider(),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: _selected.isEmpty
                  ? null
                  : () => setState(_selected.clear),
              child: const Text('清除选择'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(Set<String>.of(_selected)),
              child: Text(
                _selected.isEmpty ? '搜索全部书源' : '应用（${_selected.length}）',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
