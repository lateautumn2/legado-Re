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
        Text('阅读框架', style: text.titleSmall),
        const SizedBox(height: 4),
        Text('只换边框和装饰，纸张颜色不变。', style: text.bodySmall),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
            final twoColumns = constraints.maxWidth >= 260 * scale;
            final cardWidth = twoColumns
                ? (constraints.maxWidth - gap) / 2
                : constraints.maxWidth;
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
      ReaderStyle.paper => ('无框', '保留原有页面', Icons.layers_outlined),
      ReaderStyle.realistic => ('仿真', '装订线与叠页边', Icons.auto_stories_outlined),
      ReaderStyle.ebook => ('电纸书', '圆角描边', Icons.book_outlined),
    };
    return Semantics(
      label: '$label，$detail',
      button: true,
      selected: selected,
      child: Material(
        color: tokens.canvasBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusPill),
          side: BorderSide(
            color: selected ? tokens.accent : tokens.hairlineBorder,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: AppPressInkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 39,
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
                      Icon(icon, size: 15, color: tokens.accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            color: tokens.inkPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (selected)
                        Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: tokens.accent,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    detail,
                    style: TextStyle(color: tokens.inkMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
