import 'package:core_domain/core_domain.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/gestures.dart' show EagerGestureRecognizer;
import 'package:material_ui/material_ui.dart';

class CustomAccentPicker extends StatefulWidget {
  const CustomAccentPicker({
    super.key,
    required this.initialColor,
    required this.paper,
  });
  final Color initialColor;
  final ThemePreset paper;

  @override
  State<CustomAccentPicker> createState() => _CustomAccentPickerState();
}

class _CustomAccentPickerState extends State<CustomAccentPicker> {
  late HSVColor color = HSVColor.fromColor(widget.initialColor);
  late final hex = TextEditingController(text: hexValue);
  bool valid = true;

  int get rgb => color.toColor().toARGB32() & 0xffffff;
  String get hexValue =>
      '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';

  @override
  void dispose() {
    hex.dispose();
    super.dispose();
  }

  void pick(HSVColor value) {
    setState(() {
      color = value;
      valid = true;
      hex.text = hexValue;
    });
  }

  void enterHex(String input) {
    final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(input.trim());
    setState(() {
      valid = match != null;
      if (match != null) {
        final value = int.parse(match.group(1)!, radix: 16);
        color = HSVColor.fromColor(Color(0xff000000 | value));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hue = color.withSaturation(1).withValue(1).toColor();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (_, bounds) {
            const height = 156.0;
            final width = bounds.maxWidth;
            void select(Offset p) => pick(
              color
                  .withSaturation((p.dx / width).clamp(0.0, 1.0))
                  .withValue((1 - p.dy / height).clamp(0.0, 1.0)),
            );
            // Keep vertical color drags inside the field while the sheet scrolls elsewhere.
            return RawGestureDetector(
              key: const ValueKey('accent-color-field'),
              gestures: {
                EagerGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      EagerGestureRecognizer
                    >(EagerGestureRecognizer.new, (_) {}),
              },
              child: Listener(
                onPointerDown: (d) => select(d.localPosition),
                onPointerMove: (d) => select(d.localPosition),
                child: SizedBox(
                  height: height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: LinearGradient(
                              colors: [Colors.white, hue],
                            ),
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              gradient: const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: width * color.saturation - 10,
                        top: height * (1 - color.value) - 10,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color.toColor(),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [
                              BoxShadow(color: Colors.black54, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: 12,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                gradient: LinearGradient(
                  colors: [
                    for (int i = 0; i <= 6; i++)
                      HSVColor.fromAHSV(1, i * 60.0, 1, 1).toColor(),
                  ],
                ),
              ),
            ),
            Semantics(
              label: '色相',
              child: Slider(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                value: color.hue,
                max: 360,
                activeColor: Colors.transparent,
                inactiveColor: Colors.transparent,
                thumbColor: Colors.white,
                onChanged: (v) => pick(color.withHue(v)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.toColor(),
                shape: BoxShape.circle,
                border: Border.all(color: context.tokens.hairlineBorder),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: hex,
                onChanged: enterHex,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'HEX 色值',
                  errorText: valid ? null : '请输入六位色值，如 #315F57',
                  errorMaxLines: 2,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final dark in [false, true])
              Expanded(
                child: Builder(
                  builder: (_) {
                    final paper = dark
                        ? ThemePreset.inkDark
                        : widget.paper == ThemePreset.warmPaper
                        ? ThemePreset.warmPaper
                        : ThemePreset.paperLight;
                    final preview = AppTheme.resolveTokens(
                      paper,
                      AccentPreset.slateTeal,
                      customAccentRgb: rgb,
                    );
                    return Container(
                      color: preview.canvasBg,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        dark ? '深色预览' : '浅色预览',
                        textAlign: TextAlign.center,
                        style: text.titleSmall?.copyWith(color: preview.accent),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text('对比度不足时会自动调整明暗，保留原始色值。', style: text.bodySmall),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: valid ? () => Navigator.of(context).pop(rgb) : null,
          child: const Text('应用颜色'),
        ),
      ],
    );
  }
}
