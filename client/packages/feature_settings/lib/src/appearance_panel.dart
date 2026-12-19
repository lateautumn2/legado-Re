import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:feature_settings/src/custom_accent_picker.dart';
import 'package:feature_settings/src/style_swatch.dart';
import 'package:material_ui/material_ui.dart';

class AppearancePanel extends StatelessWidget {
  const AppearancePanel({
    super.key,
    required this.settings,
    required this.onUpdateSettings,
  });

  final AppSettings settings;
  final ValueChanged<AppSettings> onUpdateSettings;

  String _themeLabel(ThemePreset preset) {
    switch (preset) {
      case ThemePreset.system:
        return '跟随系统';
      case ThemePreset.paperLight:
        return '纯净昼白';
      case ThemePreset.warmPaper:
        return '护眼暖纸';
      case ThemePreset.inkDark:
        return '暗夜深色';
    }
  }

  String _accentLabel(AccentPreset accent) {
    switch (accent) {
      case AccentPreset.slateTeal:
        return '青黛';
      case AccentPreset.terracotta:
        return '陶土';
      case AccentPreset.indigoInk:
        return '靛蓝';
      case AccentPreset.forestMoss:
        return '苔绿';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isDark =
        settings.themePreset == ThemePreset.inkDark ||
        settings.themePreset == ThemePreset.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '应用风格',
          style: Theme.of(
            context,
          ).textTheme.titleSmall?.copyWith(color: tokens.inkSecondary),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            const gap = 10.0;
            final columns = width < 274 || (scale > 1.3 && width < 420)
                ? 1
                : (width ~/ (180 * scale.clamp(1, 2))).clamp(2, 4);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final style in AppStyle.values)
                  SizedBox(
                    width: (width - gap * (columns - 1)) / columns,
                    child: StyleSwatch(
                      key: ValueKey('app-style-${style.name}'),
                      style: style,
                      settings: settings,
                      onTap: () {
                        if (settings.appStyle != style) {
                          onUpdateSettings(settings.copyWith(appStyle: style));
                        }
                      },
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        FloatingCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('阅读纸张', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                '用于「Re 原色」和不跟随应用风格的阅读页',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Column(
                children: <Widget>[
                  for (
                    var i = 0;
                    i < ThemePreset.values.length;
                    i += 2
                  ) ...<Widget>[
                    if (i > 0) const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        for (
                          var j = i;
                          j < i + 2 && j < ThemePreset.values.length;
                          j++
                        ) ...<Widget>[
                          if (j > i) const SizedBox(width: 10),
                          Expanded(
                            child: PaperThemeSwatch(
                              preset: ThemePreset.values[j],
                              accentPreset: settings.accentPreset,
                              customAccentRgb: settings.activeAccentRgb,
                              label: _themeLabel(ThemePreset.values[j]),
                              selected:
                                  settings.themePreset == ThemePreset.values[j],
                              onTap: () => onUpdateSettings(
                                settings.copyWith(
                                  themePreset: ThemePreset.values[j],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              const HairlineDivider(),
              const SizedBox(height: 12),
              Text('低饱和强调色', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 10),
              Row(
                children: AccentPreset.values
                    .map((accent) {
                      final selected =
                          settings.activeAccentRgb == null &&
                          settings.accentPreset == accent;
                      final swatch = AppTokens.accentSwatchColor(
                        accent,
                        isDark: isDark,
                      );
                      return Expanded(
                        child: AppPressInkWell(
                          onTap: () => onUpdateSettings(
                            settings.copyWith(
                              accentPreset: accent,
                              useCustomAccent: false,
                            ),
                          ),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              children: <Widget>[
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: tokens.cardSurface,
                                    border: Border.all(
                                      color: selected
                                          ? swatch
                                          : tokens.hairlineBorder,
                                      width: selected
                                          ? 2.0
                                          : tokens.hairlineWidth,
                                    ),
                                  ),
                                  padding: const EdgeInsets.all(4),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: swatch,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _accentLabel(accent),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: selected
                                        ? tokens.inkPrimary
                                        : tokens.inkMuted,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
              const SizedBox(height: 8),
              const HairlineDivider(),
              AppPressInkWell(
                onTap: () async {
                  final rgb = await showFloatingSheet<int>(
                    context: context,
                    title: '自定义强调色',
                    builder: (_) => CustomAccentPicker(
                      initialColor: settings.customAccentRgb == null
                          ? AppTokens.accentSwatchColor(
                              settings.accentPreset,
                              isDark: isDark,
                            )
                          : Color(0xff000000 | settings.customAccentRgb!),
                      paper: settings.themePreset,
                    ),
                  );
                  if (rgb != null && context.mounted) {
                    onUpdateSettings(
                      settings.copyWith(
                        customAccentRgb: rgb,
                        useCustomAccent: true,
                      ),
                    );
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      if (settings.customAccentRgb case final rgb?)
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Color(0xff000000 | rgb),
                            shape: BoxShape.circle,
                            border: Border.all(color: tokens.hairlineBorder),
                          ),
                        )
                      else
                        Icon(Icons.palette_outlined, color: tokens.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '自定义强调色',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      if (settings.activeAccentRgb != null)
                        Icon(Icons.check_rounded, color: tokens.accent),
                      Icon(Icons.chevron_right_rounded, color: tokens.inkMuted),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
