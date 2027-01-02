import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// An amount of money, grouped in thousands as it is typed.
class WonField extends StatefulWidget {
  const WonField({
    super.key,
    required this.label,
    required this.won,
    required this.onChanged,
    this.hint,
    this.digits = 8,
  });

  /// What a screen reader calls it.
  final String label;
  final int? won;

  /// Hears null while there is nothing in it.
  final ValueChanged<int?> onChanged;
  final String? hint;

  /// How many digits it takes at most.
  final int digits;

  @override
  State<WonField> createState() => _WonFieldState();
}

class _WonFieldState extends State<WonField> {
  late final _text = TextEditingController(
    text: widget.won == null ? '' : DutyWords.grouped(widget.won!),
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: TextField(
      cursorOpacityAnimates: false,
      controller: _text,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      textAlign: TextAlign.end,
      inputFormatters: [_GroupingFormatter(widget.digits)],
      onChanged: (text) =>
          widget.onChanged(int.tryParse(text.replaceAll(',', ''))),
      onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
      style: TextStyle(
        color: context.colors.text,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      decoration: dutyFieldDecoration(context, hint: widget.hint).copyWith(
        suffixText: ' 원',
        suffixStyle: TextStyle(
          color: context.colors.secondaryText,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _GroupingFormatter extends TextInputFormatter {
  const _GroupingFormatter(this.digits);

  final int digits;

  static final _notDigit = RegExp(r'\D');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final typed = newValue.text.replaceAll(_notDigit, '');
    if (typed.length > digits) return oldValue;
    if (typed.isEmpty) return TextEditingValue.empty;
    final text = DutyWords.grouped(int.parse(typed));
    // The cursor stays behind the digit it was behind.
    final before = newValue.text
        .substring(0, newValue.selection.end.clamp(0, newValue.text.length))
        .replaceAll(_notDigit, '')
        .length;
    var offset = 0;
    for (var seen = 0; seen < before && offset < text.length; offset++) {
      if (text[offset] != ',') seen++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}
