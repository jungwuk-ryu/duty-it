import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A time of day typed as numbers alone: 645 and 0645 are both 06:45.
class TimeField extends StatefulWidget {
  const TimeField({
    super.key,
    required this.label,
    required this.minute,
    required this.onChanged,
    this.hint = '07:00',
    this.autofocus = false,
  });

  final String label;

  /// Minutes after midnight.
  final int? minute;

  /// Hears null while what is typed is not a time.
  final ValueChanged<int?> onChanged;

  /// An example of what to type.
  final String hint;
  final bool autofocus;

  /// The minutes after midnight [text] says, or null if it says none.
  static int? parse(String text) {
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty || digits.length > 4) return null;
    // One or two digits name an hour.
    final (hour, minute) = digits.length <= 2
        ? (int.parse(digits), 0)
        : (
            int.parse(digits.substring(0, digits.length - 2)),
            int.parse(digits.substring(digits.length - 2)),
          );
    return hour > 23 || minute > 59 ? null : hour * 60 + minute;
  }

  @override
  State<TimeField> createState() => _TimeFieldState();
}

class _TimeFieldState extends State<TimeField> {
  late final _text = TextEditingController(text: _written(widget.minute));
  final _focus = FocusNode();

  static String _written(int? minute) =>
      minute == null ? '' : DutyWords.clock(minute);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        _text.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _text.text.length,
        );
      } else if (TimeField.parse(_text.text) case final minute?) {
        _text.text = _written(minute);
      }
    });
  }

  @override
  void didUpdateWidget(TimeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Changed from outside, not by the typing itself.
    if (!_focus.hasFocus && widget.minute != TimeField.parse(_text.text)) {
      _text.text = _written(widget.minute);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.label}, 24시간제',
      child: TextField(
        cursorOpacityAnimates: false,
        controller: _text,
        focusNode: _focus,
        autofocus: widget.autofocus,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        textAlign: TextAlign.center,
        inputFormatters: const [_ClockFormatter()],
        onChanged: (text) => widget.onChanged(TimeField.parse(text)),
        onTapUpOutside: (_) => _focus.unfocus(),
        style: TextStyle(
          color: context.colors.text,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: dutyFieldDecoration(context, hint: widget.hint),
      ),
    );
  }
}

/// Puts the colon in as the third number is typed.
class _ClockFormatter extends TextInputFormatter {
  const _ClockFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 4) return oldValue;
    final text = digits.length < 3
        ? digits
        : '${digits.substring(0, digits.length - 2)}:'
              '${digits.substring(digits.length - 2)}';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
