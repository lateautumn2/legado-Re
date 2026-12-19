import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

class ReaderStylePicker extends StatelessWidget {
  const ReaderStylePicker({
    super.key,
    required this.tokens,
    required this.style,
    required this.onSelect,
  });

  final AppTokens tokens;
  final ReaderStyle style;
  final ValueChanged<ReaderStyle> onSelect;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('阅读背景', style: text.titleSmall),
        const SizedBox(height: 4),
        Text('背景装饰跟随纸张配色，不改变正文排版。', style: text.bodySmall),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
            final columns = constraints.maxWidth >= 416 * scale
                ? 4
                : constraints.maxWidth >= 200 * scale
                ? 2
                : 1;
            final cardWidth =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final choice in ReaderStyle.values)
                  SizedBox(
                    width: cardWidth,
                    child: _StylePreview(
                      key: ValueKey('reader-style-${choice.name}'),
                      choice: choice,
                      tokens: tokens,
                      selected: choice == style,
                      onTap: () => onSelect(choice),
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

class _StylePreview extends StatelessWidget {
  const _StylePreview({
    super.key,
    required this.choice,
    required this.tokens,
    required this.selected,
    required this.onTap,
  });

  final ReaderStyle choice;
  final AppTokens tokens;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, detail, icon) = switch (choice) {
      ReaderStyle.paper => ('无框', '纯净原纸', Icons.layers_outlined),
      ReaderStyle.realistic => ('仿真', '书脊叠页', Icons.auto_stories_outlined),
      ReaderStyle.ebook => ('电纸书', '墨屏窄边', Icons.book_outlined),
      ReaderStyle.classical => ('古典', '双线回纹', Icons.history_edu_outlined),
    };
    final reduceMotion = AppMotion.reduced(context);
    final fill = selected
        ? Color.alphaBlend(tokens.accentSoft, tokens.canvasBg)
        : tokens.canvasBg;
    return Semantics(
      label: '$label，$detail',
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: reduceMotion ? Duration.zero : AppMotion.tab,
        curve: AppMotion.settle,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          border: Border.all(
            color: selected ? tokens.accent : tokens.hairlineBorder,
            width: selected ? 1.8 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: AppPressInkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(tokens.radiusPill),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 8, 9, 8),
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 40,
                      child: CustomPaint(
                        painter: ReaderFramePainter(
                          style: choice,
                          ink: tokens.inkMuted,
                          accent: tokens.accent,
                          writingMargin: 8,
                        ),
                        child: Center(
                          child: SizedBox(
                            width: 32,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Divider(height: 5, color: tokens.inkMuted),
                                Divider(height: 5, color: tokens.inkMuted),
                                SizedBox(
                                  width: 20,
                                  child: Divider(
                                    height: 5,
                                    color: tokens.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(icon, size: 14, color: tokens.accent),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.inkPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: tokens.accent,
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: tokens.inkMuted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
