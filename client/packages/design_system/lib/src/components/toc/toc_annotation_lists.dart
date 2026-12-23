import 'dart:async';

import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/components/floating_card.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

String formatTocShortTime(int epochMs) {
  if (epochMs <= 0) {
    return '';
  }
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$m-$d $hh:$mm';
}

class TocEmptyState extends StatelessWidget {
  const TocEmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 28, color: tokens.inkMuted),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

class TocBookmarkList extends StatelessWidget {
  const TocBookmarkList({
    super.key,
    required this.bookmarks,
    required this.emptyMessage,
    this.onSelectBookmark,
    this.onDeleteBookmark,
  });

  final List<Bookmark> bookmarks;
  final String emptyMessage;
  final ValueChanged<Bookmark>? onSelectBookmark;
  final ValueChanged<Bookmark>? onDeleteBookmark;

  @override
  Widget build(BuildContext context) {
    if (bookmarks.isEmpty) {
      return TocEmptyState(
        icon: Icons.bookmark_border_rounded,
        message: emptyMessage,
      );
    }

    final tokens = context.tokens;
    final isLiquid = AppComponentStyle.of(context).style == AppStyle.liquidGlass;
    final isDark =
        ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    final cardColor = isLiquid
        ? tokens.cardSurface.withValues(alpha: isDark ? 0.34 : 0.42)
        : tokens.cardSurfaceSubtle;
    final cardBorderColor = isLiquid
        ? Colors.white.withValues(alpha: isDark ? 0.16 : 0.55)
        : null;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: bookmarks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (itemCtx, idx) {
        final bm = bookmarks[idx];
        return FloatingCard(
          elevated: false,
          backgroundColor: cardColor,
          borderColor: cardBorderColor,
          borderRadius: 13,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          onTap: onSelectBookmark == null
              ? null
              : () {
                  Navigator.of(context).pop();
                  onSelectBookmark!.call(bm);
                },
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      bm.chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      bm.excerpt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (bm.createdAtEpochMs > 0) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        formatTocShortTime(bm.createdAtEpochMs),
                        style: TextStyle(
                          color: tokens.inkMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: '删除书签',
                onPressed: onDeleteBookmark == null
                    ? null
                    : () => onDeleteBookmark!.call(bm),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: tokens.inkMuted,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        );
      },
    );
  }
}

class TocHighlightList extends StatelessWidget {
  const TocHighlightList({
    super.key,
    required this.highlights,
    required this.emptyMessage,
    this.onSelectHighlight,
    this.onEditHighlight,
    this.onDeleteHighlight,
  });

  final List<ReadingHighlight> highlights;
  final String emptyMessage;
  final ValueChanged<ReadingHighlight>? onSelectHighlight;
  final Future<void> Function(ReadingHighlight highlight)? onEditHighlight;
  final ValueChanged<ReadingHighlight>? onDeleteHighlight;

  @override
  Widget build(BuildContext context) {
    if (highlights.isEmpty) {
      return TocEmptyState(
        icon: Icons.edit_note_rounded,
        message: emptyMessage,
      );
    }

    final tokens = context.tokens;
    final isLiquid = AppComponentStyle.of(context).style == AppStyle.liquidGlass;
    final isDark =
        ThemeData.estimateBrightnessForColor(tokens.canvasBg) ==
        Brightness.dark;
    final cardColor = isLiquid
        ? tokens.cardSurface.withValues(alpha: isDark ? 0.34 : 0.42)
        : tokens.cardSurfaceSubtle;
    final cardBorderColor = isLiquid
        ? Colors.white.withValues(alpha: isDark ? 0.16 : 0.55)
        : null;
    final noteColor = isLiquid
        ? tokens.cardSurface.withValues(alpha: isDark ? 0.28 : 0.48)
        : tokens.cardSurface;
    final noteBorderColor = isLiquid
        ? Colors.white.withValues(alpha: isDark ? 0.14 : 0.50)
        : tokens.hairlineBorder;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      itemCount: highlights.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (itemCtx, idx) {
        final hl = highlights[idx];
        final swatch = tokens.highlightPalette.byIndex(hl.colorIndex);
        return FloatingCard(
          elevated: false,
          backgroundColor: cardColor,
          borderColor: cardBorderColor,
          borderRadius: 13,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          onTap: onSelectHighlight == null
              ? null
              : () {
                  Navigator.of(context).pop();
                  onSelectHighlight!.call(hl);
                },
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  width: 3.5,
                  decoration: BoxDecoration(
                    color: swatch.underline,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        hl.selectedText.replaceAll('\u3000', '').trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.inkPrimary,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                      if (hl.hasNote) ...<Widget>[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: noteColor,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: noteBorderColor,
                              width: tokens.hairlineWidth,
                            ),
                          ),
                          child: Text(
                            hl.note.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkSecondary,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              '${hl.chapterTitle}${hl.createdAtEpochMs > 0 ? ' · ${formatTocShortTime(hl.createdAtEpochMs)}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: tokens.inkMuted,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _HighlightActionButton(
                            icon: Icons.edit_outlined,
                            label: '编辑',
                            color: tokens.accent,
                            fontWeight: FontWeight.w500,
                            splashColor: tokens.accentSoft,
                            onTap: onEditHighlight == null
                                ? null
                                : () {
                                    Navigator.of(context).pop();
                                    unawaited(onEditHighlight!.call(hl));
                                  },
                          ),
                          const SizedBox(width: 8),
                          _HighlightActionButton(
                            icon: Icons.delete_outline_rounded,
                            label: '删除',
                            color: tokens.inkMuted,
                            splashColor: tokens.accentSoft,
                            onTap: onDeleteHighlight == null
                                ? null
                                : () => onDeleteHighlight!.call(hl),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HighlightActionButton extends StatelessWidget {
  const _HighlightActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.splashColor,
    required this.onTap,
    this.fontWeight,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color splashColor;
  final VoidCallback? onTap;
  final FontWeight? fontWeight;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      splashColor: splashColor,
      highlightColor: splashColor.withValues(alpha: 0.45),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: fontWeight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
