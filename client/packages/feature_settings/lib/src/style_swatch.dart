import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

extension StyleDescription on AppStyle {
  (String, String, IconData) get _details => switch (this) {
    AppStyle.liquidGlass => ('液态玻璃', '镜面高光 · 流动光泽', Icons.water_drop_outlined),
    AppStyle.frostedGlass => ('柔雾玻璃', '浅海雾色 · 柔和漫射', Icons.blur_on_rounded),
    AppStyle.material => (
      'Material 设计',
      '色阶容器 · 圆润轮廓',
      Icons.category_outlined,
    ),
    AppStyle.cinema => ('沉浸影院', '暖金聚光 · 深棕暗房', Icons.movie_outlined),
    AppStyle.aurora => ('Arc 柔彩', '极光渐变 · 柔彩胶囊', Icons.view_quilt_rounded),
    AppStyle.editorial => ('Re 书志', '衬线标题 · 细框装裱', Icons.menu_book_outlined),
    AppStyle.floating => ('悬浮空间', '冰蓝光晕 · 悬浮景深', Icons.view_in_ar_outlined),
    AppStyle.geometric => ('几何视窗', '几何块面 · 黑红撞色', Icons.grid_view_rounded),
    AppStyle.daylight => ('纯净昼白', '留白网格 · 纸白钴蓝', Icons.grid_4x4_rounded),
    AppStyle.classic => ('Re 原色', '跟随纸张 · 自选强调色', Icons.auto_stories_outlined),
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
    final preview = AppTheme.resolveTokens(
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
            color: selected ? active.accent : active.hairlineBorder,
            width: selected ? 1.8 : .9,
          ),
        ),
        padding: EdgeInsets.all(selected ? .2 : 1.1),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SurfaceSample(
                    tokens: preview,
                    style: style,
                    selected: selected,
                    duration: duration,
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

class _SurfaceSample extends StatelessWidget {
  const _SurfaceSample({
    required this.tokens,
    required this.style,
    required this.selected,
    required this.duration,
  });

  final AppTokens tokens;
  final AppStyle style;
  final bool selected;
  final Duration duration;

  Gradient? get background {
    final glow = switch (style) {
      AppStyle.liquidGlass => const Color(0xFF996940),
      AppStyle.frostedGlass => const Color(0xFF417A79),
      AppStyle.cinema => const Color(0xFF92652C),
      AppStyle.aurora => const Color(0xFF9165A8),
      AppStyle.floating => const Color(0xFF659CC2),
      _ => null,
    };
    if (glow == null) return null;
    return RadialGradient(
      center: style == AppStyle.floating
          ? Alignment.bottomCenter
          : const Alignment(-.66, -.5),
      radius: .98,
      colors: [glow, tokens.canvasBg],
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = Theme.of(context).colorScheme;
    final framed = style == AppStyle.editorial || style == AppStyle.geometric;
    final glass =
        style == AppStyle.liquidGlass || style == AppStyle.frostedGlass;
    final radius = BorderRadius.circular(framed ? 4 : 12);
    return Container(
      height: 50,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.canvasBg,
        gradient: background,
        borderRadius: radius,
        border: Border.all(
          color: framed ? tokens.hairlineBorder : context.tokens.hairlineBorder,
          width: .6,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedPositioned(
            duration: duration,
            curve: Curves.easeOutCubic,
            left: 9,
            right: selected ? 38 : 9,
            top: 10,
            bottom: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: glass
                    ? tokens.cardSurface.withValues(alpha: .55)
                    : tokens.cardSurface,
                gradient: glass ? null : tokens.surfaceGradient,
                borderRadius: BorderRadius.circular(tokens.radiusPill),
                border: Border.all(
                  color: glass ? Colors.white38 : tokens.hairlineBorder,
                ),
                boxShadow: [
                  BoxShadow(
                    color: tokens.shadowColor,
                    offset: const Offset(0, 3),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: Row(
                  children: [
                    Icon(style.icon, size: 13, color: tokens.accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        width: 37,
                        height: 4,
                        decoration: BoxDecoration(
                          color: tokens.inkPrimary.withValues(alpha: .5),
                          borderRadius: BorderRadius.circular(framed ? .5 : 3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (style == AppStyle.geometric)
            Positioned(
              right: -10,
              top: -10,
              child: Transform.rotate(
                angle: .7854,
                child: ColoredBox(
                  color: tokens.accent,
                  child: const SizedBox.square(dimension: 20),
                ),
              ),
            ),
          Positioned(
            right: 9,
            child: AnimatedScale(
              scale: selected ? 1 : 0,
              duration: duration,
              curve: Curves.easeOutCubic,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active.primary,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: active.onPrimary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
