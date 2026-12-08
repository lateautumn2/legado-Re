import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:material_ui/material_ui.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.bookshelfBooks,
    required this.historyKeywords,
    required this.availableSourceGroups,
    required this.onSearch,
    required this.onRecordKeyword,
    this.onRemoveKeyword,
    this.onClearKeywords,
    this.onOpenBookshelfBook,
    this.onOpenAggregatedResult,
  });

  final List<Book> bookshelfBooks;
  final List<SearchKeyword> historyKeywords;
  final List<String> availableSourceGroups;
  final Future<List<AggregatedSearchBook>> Function(
    String keyword, {
    String? groupFilter,
  }) onSearch;
  final Future<void> Function(String keyword) onRecordKeyword;
  final Future<void> Function(String word)? onRemoveKeyword;
  final Future<void> Function()? onClearKeywords;
  final ValueChanged<Book>? onOpenBookshelfBook;
  final ValueChanged<AggregatedSearchBook>? onOpenAggregatedResult;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _selectedGroupFilter;
  bool _searching = false;
  bool _showInputHelp = true;
  String? _errorMessage;
  List<AggregatedSearchBook> _results = const <AggregatedSearchBook>[];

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

  Future<void> _submit([String? presetWord]) async {
    final keyword = (presetWord ?? _controller.text).trim();
    if (keyword.isEmpty) {
      return;
    }
    if (presetWord != null) {
      _controller.text = keyword;
    }
    FocusScope.of(context).unfocus();

    setState(() {
      _searching = true;
      _showInputHelp = false;
      _errorMessage = null;
    });

    unawaited(widget.onRecordKeyword(keyword));
    try {
      final results = await widget.onSearch(
        keyword,
        groupFilter: _selectedGroupFilter,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _searching = false;
        _errorMessage = '搜索异常: $error';
      });
    }
  }

  void _showScopeSelector() {
    unawaited(
      showFloatingSheet<void>(
        context: context,
        title: '搜索书源范围',
        builder: (sheetContext) {
          final tokens = sheetContext.tokens;
          final options = <String?>[null, ...widget.availableSourceGroups];
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: options.map((group) {
              final selected = _selectedGroupFilter == group;
              return MinimalSettingRow(
                title: group ?? '全部已启用书源',
                trailing: selected
                    ? Icon(Icons.check_rounded, size: 18, color: tokens.accent)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  setState(() => _selectedGroupFilter = group);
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
                                hintText: _selectedGroupFilter == null
                                    ? '搜索书名、作者'
                                    : '在「$_selectedGroupFilter」中搜索',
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
                                setState(() {
                                  _showInputHelp = true;
                                  _results = const <AggregatedSearchBook>[];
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
                      color: _selectedGroupFilter == null
                          ? tokens.inkPrimary
                          : tokens.accent,
                    ),
                  ),
                ],
              ),
            ),
            if (_searching)
              LinearProgressIndicator(
                minHeight: 2,
                color: tokens.accent,
                backgroundColor: tokens.hairlineBorder,
              )
            else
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
                    widget.historyKeywords.isEmpty || widget.onClearKeywords == null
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
                              : () => unawaited(widget.onRemoveKeyword!(kw.word)),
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
    if (_searching && _results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: FloatingCard(
            child: Text(_errorMessage!, style: Theme.of(context).textTheme.bodySmall),
          ),
        ),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: FloatingCard(
            child: Text(
              '未在已启用且支持纯规则解析的书源中搜索到相关结果。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final agg = _results[index];
        final item = agg.primary;
        return FloatingCard(
          padding: const EdgeInsets.all(14),
          onTap: widget.onOpenAggregatedResult == null
              ? null
              : () => widget.onOpenAggregatedResult!(agg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MinimalBookCover(
                title: item.title,
                author: item.author,
                mediaLabel: item.sourceName,
                coverUrl: item.coverUrl,
                width: 60,
                height: 84,
                compact: true,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        MinimalPill(
                          label: agg.candidates.length > 1
                              ? '${agg.candidates.length} 个书源'
                              : item.sourceName,
                          selected: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.author} - ${item.sourceName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (item.latestChapter.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        '最新: ${item.latestChapter}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                    if (item.intro.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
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
      },
    );
  }
}
