import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/widgets.dart';

/// The weekday names over the month, with Sunday and Saturday in the colors
/// Korean calendars give them.
class CustomCalendarHeaderSection extends StatelessWidget {
  static const List<String> weekTexts = ['일', '월', '화', '수', '목', '금', '토'];

  static const _top = 4.0;
  static const _bottom = 6.0;

  const CustomCalendarHeaderSection({super.key});

  /// Its height, with the room around it.
  static double heightFor(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(11) * 1.4 + _top + _bottom;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: _top, bottom: _bottom),
      child: Row(
        children: [
          for (final (index, text) in weekTexts.indexed)
            Expanded(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: switch (index) {
                    0 => colors.accent,
                    6 => colors.link,
                    _ => colors.secondaryText,
                  },
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  height: 1.40,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
