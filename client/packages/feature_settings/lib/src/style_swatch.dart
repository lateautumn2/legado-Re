import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

extension StyleDescription on AppStyle {
  (String, String, IconData) get _details => switch (this) {
    AppStyle.liquidGlass => ('液态玻璃', '通透折光 · 镜面高光', Icons.water_drop_outlined),
    AppStyle.aurora => ('Arc 柔彩', '悬浮弧卡 · 柔和渐层', Icons.view_quilt_rounded),
    AppStyle.editorial => ('Re 书志', '衬线排版 · 细线分栏', Icons.menu_book_outlined),
    AppStyle.classic => ('Re 原色', '舒展分组 · 简洁卡片', Icons.auto_stories_outlined),
  };

  String get title => _details.$1;
  String get caption => _details.$2;
  IconData get icon => _details.$3;
}

class StyleSwatch extends StatelessWidget {
  const StyleSwatch({
    super.key,
    required this.style,
    required this.settings,
    required this.onTap,
  });

  final AppStyle style;
  final AppSettings settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = context.tokens;
    final selected = style == settings.appStyle;
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final previewTheme = AppTheme.build(
      settings.themePreset,
      settings.accentPreset,
      customAccentRgb: settings.activeAccentRgb,
      appStyle: style,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    final radius = BorderRadius.circular(active.radiusCard.clamp(10, 22));
    final duration = reduce ? Duration.zero : AppMotion.tab;
    final fill = Color.alphaBlend(active.accentSoft, active.cardSurface);

    return Semantics(
      button: true,
      selected: selected,
      label: '${style.title}，${style.caption}',
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.settle,
        decoration: BoxDecoration(
          color: selected ? fill : active.cardSurface,
          borderRadius: radius,
          border: Border.all(
            color: selected
                ? active.accent
                : active.hairlineBorder.withValues(alpha: .45),
            width: selected ? 1.8 : .9,
          ),
        ),
        padding: EdgeInsets.all(selected ? .2 : 1.1),
        child: Material(
          type: MaterialType.transparency,
          child: AppPressInkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SurfaceSample(
                    theme: previewTheme,
                    style: style,
                    selected: selected,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    style.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: active.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    style.caption,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: active.inkMuted,
                    ),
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

/// The preview is built out of the real card, option and tab widgets.
class _SurfaceSample extends StatelessWidget {
  const _SurfaceSample({
    required this.theme,
    required this.style,
    required this.selected,
  });

  final ThemeData theme;
  final AppStyle style;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final tokens = theme.extension<AppTokens>()!;
    return Theme(
      data: theme,
      child: MediaQuery.withNoTextScaling(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.canvasBg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: SizedBox(
            height: 102,
            child: Stack(
              children: [
                if (style == AppStyle.liquidGlass)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: RadialGradient(
                          center: const Alignment(-0.55, -0.45),
                          radius: 0.95,
                          colors: [
                            tokens.accent.withValues(alpha: .32),
                            const Color(0xFF4F7CFF).withValues(alpha: .14),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.all(5),
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: SizedBox(
                          width: 180,
                          child: FloatingCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 3,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: tokens.cardSurfaceSubtle,
                                    borderRadius: BorderRadius.circular(
                                      tokens.radiusPill,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tokens.accentSoft,
                                            borderRadius: BorderRadius.circular(
                                              tokens.radiusPill,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            '小说',
                                            style: TextStyle(
                                              color: tokens.accent,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 4,
                                          ),
                                          child: Text(
                                            '笔记',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: tokens.inkMuted,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 3),
                                AppChoiceRow(
                                  label: '阅读示例',
                                  icon: style.icon,
                                  selected: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    right: 4,
                    top: 4,
                    child: CircleAvatar(
                      radius: 10,
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      child: const Icon(Icons.check_rounded, size: 13),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
