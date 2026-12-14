import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/book_search_result_card.dart';
import 'package:design_system/src/components/capsule_tab_bar.dart';
import 'package:design_system/src/components/centered_loading.dart';
import 'package:design_system/src/components/floating_sheet.dart';
import 'package:design_system/src/components/hairline_divider.dart';
import 'package:design_system/src/components/minimal_pill.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

Future<BookSourceCandidate?> showChangeSourceSheet({
  required BuildContext context,
  required Book book,
  List<BookSourceCandidate> initialCandidates = const [],
  Future<List<BookSourceCandidate>> Function()? findCandidates,
}) => showFloatingSheet<BookSourceCandidate>(
  context: context,
  title: '更换书源',
  builder: (context) => _ChangeSourceSheet(
    book: book,
    initialCandidates: initialCandidates,
    findCandidates: findCandidates,
  ),
);

class _ChangeSourceSheet extends StatefulWidget {
  const _ChangeSourceSheet({
    required this.book,
    required this.initialCandidates,
    this.findCandidates,
  });

  final Book book;
  final List<BookSourceCandidate> initialCandidates;
  final Future<List<BookSourceCandidate>> Function()? findCandidates;

  @override
  State<_ChangeSourceSheet> createState() => _ChangeSourceSheetState();
}

class _ChangeSourceSheetState extends State<_ChangeSourceSheet> {
  ChangeSourceMatch _active = ChangeSourceMatch.exact;
  Future<List<BookSourceCandidate>>? _search;

  @override
  void initState() {
    super.initState();
    _search = _runSearch();
  }

  Future<List<BookSourceCandidate>>? _runSearch() {
    final load = widget.findCandidates;
    return load == null ? null : Future.sync(load);
  }

  Future<void> _choose(BookSourceCandidate candidate) async {
    if (_active != ChangeSourceMatch.exact) {
      final confirmed = await showAppDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认换源'),
          content: Text(
            '「${_title(candidate)}」 · ${_author(candidate.author)}\n'
            '书源：${_sourceName(candidate)}\n\n'
            '这条结果可能不是同一本书。切换后会使用新目录，保留原书架记录、书签与笔记。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('确认切换'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    if (mounted) Navigator.of(context).pop(candidate);
  }

  String _title(BookSourceCandidate candidate) =>
      _textOr(candidate.title, widget.book.title);

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final currentSource = _textOr(book.originName, '未知书源');
    final latest = _compactText(book.latestChapterTitle);
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.cardSurfaceSubtle,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SourceLine(
                  _compactText(book.title),
                  color: tokens.inkPrimary,
                  weight: FontWeight.w600,
                ),
                const SizedBox(height: 4),
                _SourceLine(
                  '当前书源：$currentSource · ${_author(book.author)}',
                  color: tokens.inkSecondary,
                  size: 12,
                ),
                if (latest.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  _SourceLine('最新：$latest', color: tokens.inkMuted, size: 12),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        FutureBuilder<List<BookSourceCandidate>>(
          future: _search,
          builder: (context, snapshot) {
            final grouped = {
              for (final tab in ChangeSourceMatch.values)
                tab: <BookSourceCandidate>[],
            };
            final used = <(String, String)>{};
            for (final candidate in [
              ...?snapshot.data,
              ...widget.initialCandidates,
            ]) {
              if (candidate.isCurrentFor(book) ||
                  candidate.bookUrl.trim().isEmpty ||
                  candidate.sourceUrl.trim().isEmpty) {
                continue;
              }
              final tab = candidate.matchFor(book);
              if (tab != null &&
                  used.add((candidate.sourceUrl, candidate.bookUrl))) {
                grouped[tab]!.add(candidate);
              }
            }
            final loading = snapshot.connectionState == ConnectionState.waiting;
            final showCounts = !loading && !snapshot.hasError;
            final candidates = grouped[_active]!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CapsuleTabBar(
                  selectedIndex: ChangeSourceMatch.values.indexOf(_active),
                  onSelect: (index) =>
                      setState(() => _active = ChangeSourceMatch.values[index]),
                  items: [
                    for (final tab in ChangeSourceMatch.values)
                      CapsuleTabItem(
                        label: tab.label,
                        count: showCounts
                            ? grouped[tab]!.length.toString()
                            : null,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const HairlineDivider(),
                if (loading && candidates.isEmpty)
                  const SizedBox(
                    height: 132,
                    child: CenteredLoading(semanticLabel: '正在搜索书源'),
                  )
                else if (loading || snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (loading) ...[
                          const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            loading ? '正在搜索书源…' : '书源搜索失败',
                            style: TextStyle(
                              color: tokens.inkSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        if (snapshot.hasError) ...[
                          const SizedBox(width: 8),
                          MinimalPill(
                            label: '重试',
                            onTap: () => setState(() => _search = _runSearch()),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (candidates.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height * .52)
                          .clamp(140.0, 400.0),
                    ),
                    child: ListView.separated(
                      key: ValueKey(_active),
                      primary: false,
                      shrinkWrap: true,
                      itemCount: candidates.length,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final candidate = candidates[index];
                        return BookSearchResultCard(
                          title: _title(candidate),
                          author: _compactText(candidate.author),
                          sourceName: _sourceName(candidate),
                          coverUrl: candidate.coverUrl,
                          latestChapter: _compactText(candidate.latestChapter),
                          intro: candidate.intro.trim(),
                          onTap: () => _choose(candidate),
                        );
                      },
                    ),
                  )
                else if (!loading && !snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 22),
                    child: Text(
                      switch (_active) {
                        ChangeSourceMatch.exact => '未找到书名和作者都匹配的书籍',
                        ChangeSourceMatch.differentAuthor => '没有同名但作者不同或未知的书籍',
                        ChangeSourceMatch.similarTitle => '未找到名称相似的书籍',
                      },
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: tokens.inkSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _SourceLine extends StatelessWidget {
  const _SourceLine(
    this.text, {
    required this.color,
    this.size = 14,
    this.weight,
  });

  final String text;
  final Color color;
  final double size;
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: size, fontWeight: weight),
    );
  }
}

final _whitespace = RegExp(r'\s+');
String _compactText(String value) => value.trim().replaceAll(_whitespace, ' ');
String _textOr(String value, String fallback) {
  final text = _compactText(value);
  return text.isEmpty ? fallback : text;
}

String _author(String value) => _textOr(value, '作者未知');
String _sourceName(BookSourceCandidate candidate) =>
    _textOr(candidate.sourceName, '未命名书源');
