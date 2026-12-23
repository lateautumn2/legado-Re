import 'dart:async';

import 'package:design_system/design_system.dart';
import 'package:feature_discover/src/discover_models.dart';
import 'package:material_ui/material_ui.dart';

const double _kGridCrossSpacing = 12.0;
const double _kGridMainSpacing = 16.0;
const double _kGridCoverAspectRatio = 1.38;
const double _kListSeparatorHeight = 12.0;
const double _kListCoverWidth = 64.0;
const double _kListCoverHeight = 88.0;
final RegExp _kTagSplitPattern = RegExp(r'[,，|/\s]+');

class _DiscoverGridMetrics {
  const _DiscoverGridMetrics({
    required this.columns,
    required this.tileWidth,
    required this.coverHeight,
    required this.mainAxisExtent,
  });

  final int columns;
  final double tileWidth;
  final double coverHeight;
  final double mainAxisExtent;

  factory _DiscoverGridMetrics.fromExtent(
    BuildContext context,
    double crossAxisExtent,
  ) {
    final columns = crossAxisExtent >= 860
        ? 5
        : (crossAxisExtent >= 560 ? 4 : 3);
    final rawWidth =
        (crossAxisExtent - (columns - 1) * _kGridCrossSpacing) / columns;
    final tileWidth = rawWidth > 0 ? rawWidth : 72.0;
    final coverHeight = tileWidth * _kGridCoverAspectRatio;

    final textScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 2.0);
    final textTheme = Theme.of(context).textTheme;
    final titleFontSize = textTheme.bodyMedium?.fontSize ?? 14.0;
    final metaFontSize = textTheme.bodySmall?.fontSize ?? 12.0;
    // Allow generous room up to 2.0x text scale so large system fonts never clip.
    final titleHeight = titleFontSize * 1.25 * 2;
    final metaHeight = metaFontSize * 1.35;
    final textHeight = (titleHeight + metaHeight + 10.0) * textScale;
    final mainAxisExtent = coverHeight + 6.0 + 2.0 + textHeight;

    return _DiscoverGridMetrics(
      columns: columns,
      tileWidth: tileWidth,
      coverHeight: coverHeight,
      mainAxisExtent: mainAxisExtent,
    );
  }
}

class DiscoverBookListCard extends StatelessWidget {
  const DiscoverBookListCard({
    super.key,
    required this.item,
    this.onTap,
    this.onLongPress,
  });

  final DiscoverSearchBook item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final author = item.author.trim();
    final wordCount = item.wordCount.trim();
    final metaText = switch ((author.isNotEmpty, wordCount.isNotEmpty)) {
      (true, true) => '$author · $wordCount',
      (true, false) => author,
      (false, true) => wordCount,
      (false, false) => '',
    };

    final tags = item.kind
        .split(_kTagSplitPattern)
        .map((segment) => segment.trim())
        .where((segment) => segment.isNotEmpty)
        .take(3)
        .toList(growable: false);

    final intro = item.intro.trim();
    final latestChapter = item.latestChapter.trim();
    final allowUnifiedCover =
        BookCoverImageScope.maybeOf(context)?.applyUnifiedCoverToUnadded ??
        false;

    return FloatingCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MinimalBookCover(
            title: item.title,
            author: item.author,
            mediaLabel: item.sourceName,
            coverUrl: item.coverUrl,
            width: _kListCoverWidth,
            height: _kListCoverHeight,
            compact: true,
            allowUnifiedCover: allowUnifiedCover,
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
                  style: textTheme.titleSmall?.copyWith(
                    color: tokens.inkPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (metaText.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    metaText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkSecondary,
                    ),
                  ),
                ],
                if (tags.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: <Widget>[
                      for (final tag in tags)
                        MinimalPill(
                          label: tag,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                        ),
                    ],
                  ),
                ],
                if (intro.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    intro,
                    maxLines: latestChapter.isNotEmpty ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.inkMuted,
                      height: 1.35,
                    ),
                  ),
                ],
                if (latestChapter.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.update_rounded,
                        size: 13,
                        color: tokens.inkMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '最新: $latestChapter',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: tokens.inkMuted,
                          ),
                        ),
                      ),
                    ],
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

class DiscoverBookGridCard extends StatelessWidget {
  const DiscoverBookGridCard({
    super.key,
    required this.item,
    required this.width,
    required this.coverHeight,
    this.onTap,
    this.onLongPress,
  });

  final DiscoverSearchBook item;
  final double width;
  final double coverHeight;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final author = item.author.trim();
    final wordCount = item.wordCount.trim();
    final metaText = switch ((author.isNotEmpty, wordCount.isNotEmpty)) {
      (true, true) => '$author · $wordCount',
      (true, false) => author,
      (false, true) => wordCount,
      (false, false) => '',
    };
    final allowUnifiedCover =
        BookCoverImageScope.maybeOf(context)?.applyUnifiedCoverToUnadded ??
        false;

    return AppPressInkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
            allowUnifiedCover: allowUnifiedCover,
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              color: tokens.inkPrimary,
              fontWeight: FontWeight.w600,
              height: 1.25,
            ),
          ),
          if (metaText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              metaText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: tokens.inkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Widget buildDiscoverBookGridSliver(
  BuildContext context, {
  required List<DiscoverSearchBook> books,
  ValueChanged<DiscoverSearchBook>? onOpenBookInfo,
  ValueChanged<DiscoverSearchBook>? onLongPressBook,
}) {
  return SliverLayoutBuilder(
    builder: (context, constraints) {
      final metrics = _DiscoverGridMetrics.fromExtent(
        context,
        constraints.crossAxisExtent,
      );
      return SliverGrid.builder(
        itemCount: books.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: metrics.columns,
          crossAxisSpacing: _kGridCrossSpacing,
          mainAxisSpacing: _kGridMainSpacing,
          mainAxisExtent: metrics.mainAxisExtent,
        ),
        itemBuilder: (context, index) {
          final book = books[index];
          return DiscoverBookGridCard(
            item: book,
            width: metrics.tileWidth,
            coverHeight: metrics.coverHeight,
            onTap: onOpenBookInfo == null ? null : () => onOpenBookInfo(book),
            onLongPress: onLongPressBook == null
                ? null
                : () => onLongPressBook(book),
          );
        },
      );
    },
  );
}

class DiscoverSkeletonSliver extends StatefulWidget {
  const DiscoverSkeletonSliver({
    super.key,
    required this.isGridView,
    this.itemCount,
  });

  final bool isGridView;
  final int? itemCount;

  @override
  State<DiscoverSkeletonSliver> createState() => _DiscoverSkeletonSliverState();
}

class _DiscoverSkeletonSliverState extends State<DiscoverSkeletonSliver>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _opacity = Tween<double>(begin: 0.45, end: 0.90).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = AppMotion.reduced(context);
    if (reduced == _reducedMotion && (_controller.isAnimating || reduced)) {
      return;
    }
    _reducedMotion = reduced;
    if (reduced) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.itemCount ?? (widget.isGridView ? 9 : 6);
    final tokens = context.tokens;

    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final content = widget.isGridView
            ? _buildGridSkeleton(
                context,
                tokens,
                _DiscoverGridMetrics.fromExtent(
                  context,
                  constraints.crossAxisExtent,
                ),
                count,
              )
            : _buildListSkeleton(tokens, count);

        return SliverToBoxAdapter(
          child: Semantics(
            label: '正在加载发现结果',
            excludeSemantics: true,
            child: _reducedMotion
                ? Opacity(opacity: 0.7, child: content)
                : AnimatedBuilder(
                    animation: _opacity,
                    builder: (context, child) => Opacity(
                      opacity: _opacity.value,
                      child: child,
                    ),
                    child: content,
                  ),
          ),
        );
      },
    );
  }

  Widget _buildListSkeleton(AppTokens tokens, int count) {
    final barColor = tokens.cardSurfaceSubtle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < count; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: _kListSeparatorHeight),
          FloatingCard(
            elevated: false,
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _SkeletonBox(
                  width: _kListCoverWidth,
                  height: _kListCoverHeight,
                  borderRadius: 6,
                  color: barColor,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      FractionallySizedBox(
                        widthFactor: i.isEven ? 0.62 : 0.74,
                        child: _SkeletonBox(
                          height: 15,
                          borderRadius: 4,
                          color: barColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FractionallySizedBox(
                        widthFactor: 0.38,
                        child: _SkeletonBox(
                          height: 12,
                          borderRadius: 4,
                          color: barColor,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          _SkeletonBox(
                            width: 44,
                            height: 20,
                            borderRadius: 999,
                            color: barColor,
                          ),
                          const SizedBox(width: 6),
                          _SkeletonBox(
                            width: 52,
                            height: 20,
                            borderRadius: 999,
                            color: barColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _SkeletonBox(
                        height: 12,
                        borderRadius: 4,
                        color: barColor,
                      ),
                      const SizedBox(height: 6),
                      FractionallySizedBox(
                        widthFactor: 0.56,
                        child: _SkeletonBox(
                          height: 12,
                          borderRadius: 4,
                          color: barColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildGridSkeleton(
    BuildContext context,
    AppTokens tokens,
    _DiscoverGridMetrics metrics,
    int count,
  ) {
    final barColor = tokens.cardSurfaceSubtle;
    final rowCount = (count + metrics.columns - 1) ~/ metrics.columns;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var r = 0; r < rowCount; r++) ...<Widget>[
          if (r > 0) const SizedBox(height: _kGridMainSpacing),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var c = 0; c < metrics.columns; c++) ...<Widget>[
                if (c > 0) const SizedBox(width: _kGridCrossSpacing),
                Expanded(
                  child: (r * metrics.columns + c) >= count
                      ? const SizedBox.shrink()
                      : SizedBox(
                          height: metrics.mainAxisExtent,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _SkeletonBox(
                                width: metrics.tileWidth,
                                height: metrics.coverHeight,
                                borderRadius: 6,
                                color: barColor,
                              ),
                              const SizedBox(height: 8),
                              _SkeletonBox(
                                height: 13,
                                borderRadius: 4,
                                color: barColor,
                              ),
                              const SizedBox(height: 6),
                              FractionallySizedBox(
                                widthFactor: 0.65,
                                child: _SkeletonBox(
                                  height: 11,
                                  borderRadius: 4,
                                  color: barColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    this.width,
    required this.height,
    required this.borderRadius,
    required this.color,
  });

  final double? width;
  final double height;
  final double borderRadius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

class DiscoverPaginationFooter extends StatelessWidget {
  const DiscoverPaginationFooter({
    super.key,
    required this.loading,
    required this.hasMore,
    required this.currentPage,
    this.errorText,
    required this.onLoadNext,
    required this.onRetry,
  });

  final bool loading;
  final bool hasMore;
  final int currentPage;
  final String? errorText;
  final VoidCallback onLoadNext;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bodySmall = Theme.of(context).textTheme.bodySmall;

    if (loading) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: tokens.accent,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '正在加载…',
            style: bodySmall?.copyWith(color: tokens.inkMuted),
          ),
        ],
      );
    }

    if (errorText != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            errorText!,
            textAlign: TextAlign.center,
            style: bodySmall?.copyWith(color: tokens.inkSecondary),
          ),
          const SizedBox(height: 8),
          MinimalPill(
            label: '重试加载第 ${currentPage + 1} 页',
            onTap: onRetry,
          ),
        ],
      );
    }

    if (hasMore) {
      return MinimalPill(
        label: '加载下一页 (第 ${currentPage + 1} 页)',
        onTap: onLoadNext,
      );
    }

    return Text(
      '已加载全部结果',
      style: bodySmall?.copyWith(color: tokens.inkMuted),
    );
  }
}

Future<void> showDiscoverBookQuickMenu({
  required BuildContext context,
  required DiscoverSearchBook book,
  VoidCallback? onOpenInfo,
  VoidCallback? onAddToBookshelf,
  VoidCallback? onSearchSameTitle,
}) {
  final tokens = context.tokens;
  final author = book.author.trim();
  final sourceName = book.sourceName.trim();
  final subtitleParts = <String>[
    if (author.isNotEmpty) author,
    if (sourceName.isNotEmpty) sourceName,
  ];
  final subtitle = subtitleParts.join(' · ');

  return showFloatingSheet<void>(
    context: context,
    title: book.title,
    contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
    builder: (sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (subtitle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                color: tokens.inkMuted,
              ),
            ),
          ),
        AppChoiceRow(
          label: '查看详情',
          icon: Icons.menu_book_outlined,
          onTap: () {
            Navigator.of(sheetContext).pop();
            onOpenInfo?.call();
          },
        ),
        if (onAddToBookshelf != null)
          AppChoiceRow(
            label: '加入书架',
            icon: Icons.bookmark_add_outlined,
            onTap: () {
              Navigator.of(sheetContext).pop();
              onAddToBookshelf();
            },
          ),
        if (onSearchSameTitle != null)
          AppChoiceRow(
            label: '搜索同名书',
            icon: Icons.search_rounded,
            onTap: () {
              Navigator.of(sheetContext).pop();
              onSearchSameTitle();
            },
          ),
      ],
    ),
  );
}
