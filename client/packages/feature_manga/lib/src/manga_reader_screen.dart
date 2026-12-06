import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class MangaReaderScreen extends StatefulWidget {
  const MangaReaderScreen({
    super.key,
    required this.book,
  });

  final Book book;

  @override
  State<MangaReaderScreen> createState() => _MangaReaderScreenState();
}

class _MangaReaderScreenState extends State<MangaReaderScreen> {
  bool _showControls = true;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Scaffold(
      backgroundColor: tokens.canvasBg,
      body: Stack(
        children: <Widget>[
          GestureDetector(
            onTap: () => setState(() => _showControls = !_showControls),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 84, 20, 96),
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                return FloatingCard(
                  elevated: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 72,
                  ),
                  child: Column(
                    children: <Widget>[
                      Icon(
                        Icons.image_outlined,
                        size: 30,
                        color: tokens.inkMuted,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${widget.book.title} - 第 ${index + 1} 页图像画布',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'M4 将接入书源图集预加载与双指缩放视图',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          if (_showControls) ...<Widget>[
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: FloatingCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    borderRadius: 16,
                    child: Row(
                      children: <Widget>[
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded, size: 20),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const MinimalPill(label: '条漫模式'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: FloatingCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        borderRadius: tokens.radiusDock,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              widget.book.currentChapterTitle.isEmpty
                                  ? '第 1 话'
                                  : widget.book.currentChapterTitle,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const MinimalPill(label: '目录 / 设置', selected: true),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
