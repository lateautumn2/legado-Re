import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class AllBookmarksScreen extends StatelessWidget {
  const AllBookmarksScreen({
    super.key,
    required this.bookmarks,
    required this.booksById,
    required this.onOpenBookmark,
    required this.onDeleteBookmark,
  });

  final List<Bookmark> bookmarks;
  final Map<String, Book> booksById;
  final ValueChanged<Bookmark> onOpenBookmark;
  final Future<void> Function(Bookmark bookmark) onDeleteBookmark;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      appBar: AppBar(title: const Text('全部书签')),
      body: bookmarks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: FloatingCard(
                  padding: const EdgeInsets.all(22),
                  child: Text(
                    '暂无书签记录，在阅读器中点击顶部书签按钮即可添加。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              itemCount: bookmarks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final bm = bookmarks[index];
                final bookTitle = booksById[bm.bookId]?.title ?? bm.bookId;
                return FloatingCard(
                  onTap: () => onOpenBookmark(bm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              bookTitle,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              bm.chapterTitle,
                              style: TextStyle(
                                color: tokens.accent,
                                fontSize: 12.5,
                              ),
                            ),
                            if (bm.excerpt.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 6),
                              Text(
                                bm.excerpt,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: '删除书签',
                        onPressed: () => unawaited(onDeleteBookmark(bm)),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
