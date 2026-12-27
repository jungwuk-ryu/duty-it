import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A field with its name in small letters above it.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      // The field says it itself.
      ExcludeSemantics(
        child: Text(
          label,
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
        ),
      ),
      child,
    ],
  );
}

/// How a field of the duty space looks, with a rim while it is typed in.
InputDecoration dutyFieldDecoration(BuildContext context, {String? hint}) {
  final colors = context.colors;
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: colors.muted, fontWeight: FontWeight.w500),
    counterText: '',
    isDense: true,
    filled: true,
    fillColor: colors.mutedSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: border(Colors.transparent, 1),
    enabledBorder: border(Colors.transparent, 1),
    focusedBorder: border(colors.text, 1.5),
  );
}

/// A line of text to type.
class DutyTextField extends StatelessWidget {
  const DutyTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.focusNode,
    this.hint,
    this.maxLength,
    this.textAlign = TextAlign.start,
    this.keyboardType,
    this.inputFormatters,
  });

  /// What a screen reader calls it.
  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;
  final String? hint;
  final int? maxLength;
  final TextAlign textAlign;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      maxLength: maxLength,
      textAlign: textAlign,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.done,
      onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
      style: TextStyle(
        color: context.colors.text,
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
      decoration: dutyFieldDecoration(context, hint: hint),
    ),
  );
}
