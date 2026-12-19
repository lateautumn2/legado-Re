import 'package:core_domain/core_domain.dart';
import 'package:design_system/src/theme/app_motion.dart';
import 'package:design_system/src/theme/app_theme.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:material_ui/material_ui.dart';

class PaperThemeSwatch extends StatelessWidget {
  const PaperThemeSwatch({
    super.key,
    required this.preset,
    required this.accentPreset,
    this.customAccentRgb,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final ThemePreset preset;
  final AccentPreset accentPreset;
  final int? customAccentRgb;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeTokens = context.tokens;
    final previewLight = AppTheme.resolveTokens(
      preset == ThemePreset.system ? ThemePreset.paperLight : preset,
      accentPreset,
      customAccentRgb: customAccentRgb,
      platformBrightness: Brightness.light,
    );
    final previewDark = preset == ThemePreset.system
        ? AppTheme.resolveTokens(
            ThemePreset.inkDark,
            accentPreset,
            customAccentRgb: customAccentRgb,
          )
        : previewLight;

    return AppPressInkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected ? activeTokens.accentSoft : activeTokens.cardSurfaceSubtle,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? activeTokens.accent : activeTokens.hairlineBorder,
            width: selected ? 1.2 : activeTokens.hairlineWidth,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 46,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Stack(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Container(color: previewLight.canvasBg),
                        ),
                        Expanded(
                          child: Container(color: previewDark.canvasBg),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: previewLight.cardSurface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: previewLight.hairlineBorder,
                            width: 0.75,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Container(
                              width: 24,
                              height: 2,
                              color: previewLight.accent,
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: double.infinity,
                              height: 1.6,
                              color: previewLight.inkSecondary
                                  .withValues(alpha: 0.45),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              width: 34,
                              height: 1.6,
                              color:
                                  previewLight.inkMuted.withValues(alpha: 0.4),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 7),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (selected) ...<Widget>[
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: activeTokens.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? activeTokens.accent
                          : activeTokens.inkSecondary,
                      fontSize: 11.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
