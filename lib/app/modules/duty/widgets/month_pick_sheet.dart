import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_brushes.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Picks one month, a year at a time. The one tapped is taken at once.
class MonthPickSheet extends StatefulWidget {
  const MonthPickSheet({
    super.key,
    required this.title,
    required this.first,
    required this.last,
    this.selected,
    this.shown,
    this.canPick,
  });

  /// Null where none was picked. Months are their first days.
  static Future<DateTime?> show(BuildContext context, MonthPickSheet sheet) =>
      ConditionSheet.show(context, (_) => sheet);

  final String title;

  /// The months there are to choose from.
  final DateTime first;
  final DateTime last;
  final DateTime? selected;

  /// The month whose year opens where none is [selected] yet.
  final DateTime? shown;

  /// Whether a month is still to be had. All of them are without it.
  final bool Function(DateTime month)? canPick;

  @override
  State<MonthPickSheet> createState() => _MonthPickSheetState();
}

class _MonthPickSheetState extends State<MonthPickSheet> {
  static const _columns = 3;

  late int _year = (widget.selected ?? widget.shown ?? widget.last).year.clamp(
    widget.first.year,
    widget.last.year,
  );

  void _step(int by) {
    final year = _year + by;
    if (year < widget.first.year || year > widget.last.year) return;
    setState(() => _year = year);
  }

  void _pick(DateTime month) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop(month);
  }

  bool _isInReach(DateTime month) =>
      !month.isBefore(widget.first) &&
      !month.isAfter(widget.last) &&
      (widget.canPick?.call(month) ?? true);

  Widget _cell(int month) {
    final date = DateTime.utc(_year, month);
    return DutyChoice(
      label: '$month월',
      isSelected: date == widget.selected,
      isCentered: true,
      onTap: _isInReach(date) ? () => _pick(date) : null,
    );
  }

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: widget.title,
    children: [
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                '$_year년',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
              ),
            ),
          ),
          StepButton(
            icon: Icons.chevron_left_rounded,
            label: '이전 해',
            onTap: _year > widget.first.year ? () => _step(-1) : null,
          ),
          StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 해',
            onTap: _year < widget.last.year ? () => _step(1) : null,
          ),
        ],
      ),
      const SizedBox(height: 6),
      GestureDetector(
        onHorizontalDragEnd: (details) {
          final speed = details.primaryVelocity ?? 0;
          if (speed.abs() > 200) _step(speed < 0 ? 1 : -1);
        },
        behavior: HitTestBehavior.opaque,
        child: Column(
          spacing: 8,
          children: [
            for (var month = 1; month <= 12; month += _columns)
              Row(
                spacing: 8,
                children: [
                  for (var column = 0; column < _columns; column++)
                    Expanded(child: _cell(month + column)),
                ],
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ],
  );
}
