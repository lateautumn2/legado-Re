import 'package:design_system/src/components/floating_card.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

/// Compact icon + label action button used in the TOC sheet subbar.
class TocSubbarAction extends StatelessWidget {
  const TocSubbarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = active ? tokens.accent : tokens.inkSecondary;
    return AppPressInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      splashColor: tokens.accentSoft,
      highlightColor: tokens.accentSoft,
      hoverColor: tokens.accentSoft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sleek 2px full-width reading progress indicator bar.
class TocReadingProgressBar extends StatelessWidget {
  const TocReadingProgressBar({
    super.key,
    required this.progress,
  });

  /// Reading progress clamped to `0.0..1.0`.
  final double progress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduced = AppMotion.reduced(context);
    final clamped = progress.isFinite ? progress.clamp(0.0, 1.0) : 0.0;
    return Semantics(
      label: '阅读进度',
      value: '${(clamped * 100).round()}%',
      child: SizedBox(
        height: 2,
        width: double.infinity,
        child: ColoredBox(
          color: tokens.hairlineBorder.withValues(alpha: 0.45),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: AnimatedFractionallySizedBox(
              duration: reduced
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: AppMotion.settle,
              widthFactor: clamped,
              heightFactor: 1,
              child: ColoredBox(color: tokens.accent),
            ),
          ),
        ),
      ),
    );
  }
}

/// Collapsible pill-styled search bar for the TOC sheet header.
class TocCollapsibleSearchBar extends StatelessWidget {
  const TocCollapsibleSearchBar({
    super.key,
    required this.visible,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    required this.onClear,
  });

  final bool visible;
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduced = AppMotion.reduced(context);
    return AnimatedSize(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 200),
      curve: AppMotion.settle,
      alignment: Alignment.topCenter,
      child: visible
          ? Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: FloatingCard(
                elevated: false,
                borderRadius: 99,
                backgroundColor: tokens.cardSurfaceSubtle.withValues(
                  alpha: 0.92,
                ),
                borderColor: tokens.hairlineBorder,
                padding: const EdgeInsets.fromLTRB(12, 2, 6, 2),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.search_rounded,
                      size: 16,
                      color: tokens.inkMuted,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: controller,
                        onChanged: onChanged,
                        textInputAction: TextInputAction.search,
                        style: TextStyle(
                          color: tokens.inkPrimary,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText: hintText,
                          hintStyle: TextStyle(
                            color: tokens.inkMuted,
                            fontSize: 12.5,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: '清空搜索',
                      onPressed: onClear,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: tokens.inkMuted,
                      ),
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
