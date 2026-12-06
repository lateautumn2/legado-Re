import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class BookshelfScreen extends StatefulWidget {
  const BookshelfScreen({
    super.key,
    required this.books,
    required this.layout,
    required this.onToggleLayout,
    required this.onOpenBook,
    required this.onOpenSearch,
  });

  final List<Book> books;
  final BookshelfLayout layout;
  final VoidCallback onToggleLayout;
  final ValueChanged<Book> onOpenBook;
  final VoidCallback onOpenSearch;

  @override
  State<BookshelfScreen> createState() => _BookshelfScreenState();
}

class _BookshelfScreenState extends State<BookshelfScreen> {
  BookMediaType? _selectedFilter;

  List<Book> get _filteredBooks {
    final filter = _selectedFilter;
    if (filter == null) {
      return widget.books;
    }
    if (filter == BookMediaType.text) {
      return widget.books
          .where(
            (book) =>
                book.mediaType == BookMediaType.text ||
                book.mediaType == BookMediaType.epub,
          )
          .toList(growable: false);
    }
    return widget.books
        .where((book) => book.mediaType == filter)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bottomPadding = MediaQuery.paddingOf(context).bottom + 20;
    final visibleBooks = _filteredBooks;

    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '书架',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${widget.books.length} 本藏书 - 极简多端工作区',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    MinimalPill(
                      label: '搜索',
                      icon: Icons.search_rounded,
                      onTap: widget.onOpenSearch,
                    ),
                    const SizedBox(width: 8),
                    FloatingCard(
                      padding: const EdgeInsets.all(9),
                      borderRadius: tokens.radiusPill,
                      elevated: false,
                      onTap: widget.onToggleLayout,
                      child: Icon(
                        widget.layout == BookshelfLayout.grid
                            ? Icons.view_agenda_outlined
                            : Icons.grid_view_outlined,
                        size: 18,
                        color: tokens.inkPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      MinimalPill(
                        label: '全部',
                        selected: _selectedFilter == null,
                        onTap: () => setState(() => _selectedFilter = null),
                      ),
                      const SizedBox(width: 8),
                      MinimalPill(
                        label: '小说',
                        selected: _selectedFilter == BookMediaType.text,
                        onTap: () => setState(
                          () => _selectedFilter = BookMediaType.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      MinimalPill(
                        label: '漫画',
                        selected: _selectedFilter == BookMediaType.manga,
                        onTap: () => setState(
                          () => _selectedFilter = BookMediaType.manga,
                        ),
                      ),
                      const SizedBox(width: 8),
                      MinimalPill(
                        label: '听书',
                        selected: _selectedFilter == BookMediaType.audio,
                        onTap: () => setState(
                          () => _selectedFilter = BookMediaType.audio,
                        ),
                      ),
                      const SizedBox(width: 8),
                      MinimalPill(
                        label: '视频',
                        selected: _selectedFilter == BookMediaType.video,
                        onTap: () => setState(
                          () => _selectedFilter = BookMediaType.video,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (visibleBooks.isEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, bottomPadding),
            sliver: SliverToBoxAdapter(
              child: FloatingCard(
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.menu_book_outlined,
                      size: 28,
                      color: tokens.inkMuted,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '当前分类暂无书目',
                      style: TextStyle(color: tokens.inkSecondary),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (widget.layout == BookshelfLayout.grid)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, bottomPadding),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 230,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.86,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _BookGridCard(
                  book: visibleBooks[index],
                  onTap: () => widget.onOpenBook(visibleBooks[index]),
                ),
                childCount: visibleBooks.length,
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, bottomPadding),
            sliver: SliverList.separated(
              itemCount: visibleBooks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _BookListCard(
                book: visibleBooks[index],
                onTap: () => widget.onOpenBook(visibleBooks[index]),
              ),
            ),
          ),
      ],
    );
  }
}

class _BookGridCard extends StatelessWidget {
  const _BookGridCard({
    required this.book,
    required this.onTap,
  });

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return FloatingCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              _MediaBadge(mediaType: book.mediaType),
              const Spacer(),
              Text(
                '${(book.progress * 100).round()}%',
                style: TextStyle(
                  color: tokens.inkMuted,
                  fontSize: 11,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.inkPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.inkMuted,
              fontSize: 12,
            ),
          ),
          const Spacer(),
          Text(
            book.currentChapterTitle.isEmpty
                ? book.latestChapterTitle
                : book.currentChapterTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tokens.inkSecondary,
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 8),
          _HairlineProgress(value: book.progress),
        ],
      ),
    );
  }
}

class _BookListCard extends StatelessWidget {
  const _BookListCard({
    required this.book,
    required this.onTap,
  });

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return FloatingCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    _MediaBadge(mediaType: book.mediaType),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.inkPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${book.author} / ${book.currentChapterTitle}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.inkSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 10),
                _HairlineProgress(value: book.progress),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(
            '${(book.progress * 100).round()}%',
            style: TextStyle(
              color: tokens.inkMuted,
              fontSize: 12,
              fontFeatures: const <FontFeature>[
                FontFeature.tabularFigures(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaBadge extends StatelessWidget {
  const _MediaBadge({required this.mediaType});

  final BookMediaType mediaType;

  String get _label {
    switch (mediaType) {
      case BookMediaType.text:
        return 'TXT';
      case BookMediaType.epub:
        return 'EPUB';
      case BookMediaType.manga:
        return '漫画';
      case BookMediaType.audio:
        return '听书';
      case BookMediaType.video:
        return '视频';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.cardSurfaceSubtle,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: tokens.hairlineBorder,
          width: tokens.hairlineWidth,
        ),
      ),
      child: Text(
        _label,
        style: TextStyle(
          color: tokens.inkSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _HairlineProgress extends StatelessWidget {
  const _HairlineProgress({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 2.2,
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0),
          backgroundColor: tokens.hairlineBorder,
          valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
        ),
      ),
    );
  }
}
