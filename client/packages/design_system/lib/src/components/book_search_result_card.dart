import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/book_cover_images.dart';
import 'package:design_system/src/components/floating_card.dart';
import 'package:design_system/src/components/minimal_book_cover.dart';
import 'package:design_system/src/components/minimal_pill.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:material_ui/material_ui.dart';

/// A detailed result used by both book search and the change-source sheet.
class BookSearchResultCard extends StatelessWidget {
  const BookSearchResultCard({
    super.key,
    required this.title,
    required this.author,
    required this.sourceName,
    this.coverUrl,
    this.latestChapter = '',
    this.intro = '',
    this.onTap,
  });

  final String title;
  final String author;
  final String sourceName;
  final String? coverUrl;
  final String latestChapter;
  final String intro;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final finish = AppComponentStyle.of(context);
    final (double coverWidth, double coverHeight) = switch (finish.style) {
      AppStyle.editorial || AppStyle.aurora => (68, 96),
      _ => (60, 84),
    };
    return FloatingCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          MinimalBookCover(
            title: title,
            author: author,
            mediaLabel: sourceName,
            coverUrl: coverUrl,
            width: coverWidth,
            height: coverHeight,
            compact: true,
            showMediaBadge: false,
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
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      flex: 2,
                      child: Tooltip(
                        message: sourceName,
                        child: MinimalPill(
                          label: sourceName,
                          selected: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  author.isEmpty ? '作者未知' : author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (latestChapter.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    '最新: ${latestChapter}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (intro.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    intro,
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
