import 'package:design_system/src/components/floating_card.dart';
import 'package:design_system/src/theme/app_component_style.dart';
import 'package:design_system/src/tokens/app_tokens.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

/// A card-style input for short values and multiline text in floating sheets.
class FloatingInput extends StatelessWidget {
  const FloatingInput({
    super.key,
    this.controller,
    this.initialValue,
    this.label,
    this.hint,
    this.onChanged,
    this.readOnly = false,
    this.literal = false,
    this.minLines,
    this.maxLines = 1,
  }) : assert(controller == null || initialValue == null);

  final TextEditingController? controller;
  final String? initialValue;
  final String? label;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final bool readOnly;

  /// Avoids keyboard corrections to code, regular expressions and JSON.
  final bool literal;
  final int? minLines;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final multiline = maxLines > 1;
    final input = FloatingCard(
      elevated: false,
      role: AppSurfaceRole.input,
      padding: multiline
          ? const EdgeInsets.all(12)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 4),

      child: TextFormField(
        controller: controller,
        initialValue: initialValue,
        onChanged: onChanged,
        readOnly: readOnly,
        keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
        autocorrect: !literal,
        // On Android, Flutter maps enableSuggestions: false to
        // TYPE_TEXT_VARIATION_VISIBLE_PASSWORD, causing ColorOS/OEM IMEs to
        // pop up a secure/password keyboard instead of the default keyboard.
        enableSuggestions:
            defaultTargetPlatform == TargetPlatform.android ? true : !literal,
        smartDashesType: literal ? SmartDashesType.disabled : null,
        smartQuotesType: literal ? SmartQuotesType.disabled : null,
        minLines: minLines,
        maxLines: maxLines,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            color: tokens.inkMuted,
            fontSize: multiline ? 12 : 12.5,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          isDense: true,
        ),
        style: TextStyle(
          color: tokens.inkPrimary,
          fontSize: multiline ? 12.5 : 13,
        ),
      ),
    );
    if (label == null) return input;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            label!,
            style: TextStyle(color: tokens.inkMuted, fontSize: 12.5),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(label: label, child: input),
      ],
    );
  }
}
