import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

extension StyleDescription on AppStyle {
  (String, String, IconData) get _details => switch (this) {
    AppStyle.liquidGlass => ('液态玻璃', '深海蓝 · 浮层高光', Icons.water_drop_outlined),
    AppStyle.material => ('Material 设计', '松石绿 · 柔和色阶', Icons.category_outlined),
    AppStyle.aurora => ('Arc 柔彩', '暮紫杏桃 · 非对称弧角', Icons.view_quilt_rounded),
    AppStyle.editorial => ('Re 书志', '暖墨麦金 · 细线分栏', Icons.menu_book_outlined),
    AppStyle.floating => ('悬浮空间', '雾蓝浮岛 · 留白分组', Icons.view_in_ar_outlined),
    AppStyle.geometric => ('几何视窗', '石墨朱红 · 硬朗块面', Icons.grid_view_rounded),
    AppStyle.daylight => ('纯净昼白', '纸白钴蓝 · 内缩细线', Icons.grid_4x4_rounded),
    AppStyle.classic => ('Re 原色', '沿用纸色 · 舒展分组', Icons.auto_stories_outlined),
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
      appStyle: style,
      platformBrightness: MediaQuery.platformBrightnessOf(context),
    );
    final radius = BorderRadius.circular(active.radiusCard.clamp(10, 22));
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 190);
    final fill = Color.alphaBlend(active.accentSoft, active.cardSurface);

    return Semantics(
      button: true,
      selected: selected,
      label: '${style.title}，${style.caption}',
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? fill : active.cardSurface,
          borderRadius: radius,
          border: Border.all(
            color: selected ? active.accent : Colors.transparent,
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
                                Row(
                                  children: [
                                    Expanded(
                                      child: MinimalFlatTab(
                                        label: '小说',
                                        selected: true,
                                        showIndicator: true,
                                        onTap: () {},
                                      ),
                                    ),
                                    Expanded(
                                      child: MinimalFlatTab(
                                        label: '笔记',
                                        selected: false,
                                        showIndicator: true,
                                        onTap: () {},
                                      ),
                                    ),
                                  ],
                                ),
                                AppChoiceRow(
                                  label: '阅读示例',
                                  icon: style.icon,
                                  selected: true,
                                ),
                                if (selected) const SizedBox(height: 2),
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
