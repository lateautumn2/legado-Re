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
      case ThemePreset.mistBlue:
        return '雾蓝';
      case ThemePreset.softPink:
        return '浅粉';
      case ThemePreset.softOrange:
        return '橘黄';
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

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
              Text('主题色', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                '应用风格与阅读页共用所选主题色',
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
                        Expanded(
                          child: PaperThemeSwatch(
                            preset: ThemePreset.values[i],
                            accentPreset: settings.accentPreset,
                            label: _themeLabel(ThemePreset.values[i]),
                            selected:
                                settings.activeAccentRgb == null &&
                                settings.themePreset == ThemePreset.values[i],
                            onTap: () => onUpdateSettings(
                              settings.copyWith(
                                themePreset: ThemePreset.values[i],
                                useCustomAccent: false,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: i + 1 < ThemePreset.values.length
                              ? PaperThemeSwatch(
                                  preset: ThemePreset.values[i + 1],
                                  accentPreset: settings.accentPreset,
                                  label: _themeLabel(ThemePreset.values[i + 1]),
                                  selected:
                                      settings.activeAccentRgb == null &&
                                      settings.themePreset ==
                                          ThemePreset.values[i + 1],
                                  onTap: () => onUpdateSettings(
                                    settings.copyWith(
                                      themePreset: ThemePreset.values[i + 1],
                                      useCustomAccent: false,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              const HairlineDivider(),
              AppPressInkWell(
                onTap: () async {
                  final rgb = await showFloatingSheet<int>(
                    context: context,
                    title: '自定义主题色',
                    builder: (_) => CustomAccentPicker(
                      initialColor: settings.customAccentRgb == null
                          ? tokens.accent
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
                          '自定义主题色',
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
