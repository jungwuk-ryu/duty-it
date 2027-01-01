import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/month_days.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Something that falls on a day already: a dot under it, and what a screen
/// reader says.
typedef DayMark = ({Color color, String label});

/// Another way out of a [DayPickSheet] than a day of its months.
typedef DayPickChoice = ({IconData icon, String label, VoidCallback onTap});

/// Picks one day, a month at a time. The day tapped is taken at once.
class DayPickSheet extends StatefulWidget {
  const DayPickSheet({
    super.key,
    required this.title,
    required this.today,
    required this.first,
    required this.last,
    required this.onPick,
    this.note,
    this.selected,
    this.shown,
    this.marks = const {},
    this.marksNote,
    this.choices = const [],
    this.color,
  }) : assert(marksNote != null || marks.length == 0);

  static Future<void> show(BuildContext context, DayPickSheet sheet) =>
      ConditionSheet.show(context, (_) => sheet);

  final String title;
  final String? note;
  final DateTime today;

  /// The days there are to choose from.
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime> onPick;
  final DateTime? selected;

  /// The day whose month opens where none is [selected] yet.
  final DateTime? shown;

  /// What falls on days already.
  final Map<DateTime, DayMark> marks;

  /// What the dots of [marks] stand for.
  final String? marksNote;
  final List<DayPickChoice> choices;

  /// Of the chosen day, which is in the app's color without it.
  final Color? color;

  @override
  State<DayPickSheet> createState() => _DayPickSheetState();
}

class _DayPickSheetState extends State<DayPickSheet> {
  /// Six weeks, so that the arrows stay where they are from month to month.
  static const _daysHeight = 6 * 48.0;

  late DateTime _month = () {
    final day = widget.selected ?? widget.shown ?? widget.today;
    final inReach = day.isBefore(widget.first)
        ? widget.first
        : day.isAfter(widget.last)
        ? widget.last
        : day;
    return DateTime.utc(inReach.year, inReach.month);
  }();

  DateTime _at(int step) => DateTime.utc(_month.year, _month.month + step);

  bool _canStep(int step) =>
      step < 0 ? _month.isAfter(widget.first) : !_at(step).isAfter(widget.last);

  void _step(int step) {
    if (!_canStep(step)) return;
    setState(() => _month = _at(step));
  }

  void _pick(DateTime day) {
    HapticFeedback.selectionClick();
    Navigator.of(context).pop();
    widget.onPick(day);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = widget.color;
    final marks = {
      for (final MapEntry(:key, :value) in widget.marks.entries)
        if (key.year == _month.year && key.month == _month.month) key: value,
    };
    return ConditionSheet(
      title: widget.title,
      note: widget.note,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  _month.year == widget.today.year
                      ? '${_month.month}월'
                      : '${_month.year}년 ${_month.month}월',
                  style: TextStyle(
                    color: colors.text,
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
              label: '이전 달',
              onTap: _canStep(-1) ? () => _step(-1) : null,
            ),
            StepButton(
              icon: Icons.chevron_right_rounded,
              label: '다음 달',
              onTap: _canStep(1) ? () => _step(1) : null,
            ),
          ],
        ),
        GestureDetector(
          onHorizontalDragEnd: (details) {
            final speed = details.primaryVelocity ?? 0;
            if (speed.abs() > 200) _step(speed < 0 ? 1 : -1);
          },
          behavior: HitTestBehavior.opaque,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _daysHeight + 22),
            child: MonthDays(
              month: _month,
              dayBuilder: (day) {
                final isChosen = day == widget.selected;
                return MonthDay(
                  day: day,
                  isChosen: isChosen,
                  isToday: day == widget.today,
                  fill: color,
                  rim: color,
                  ink: color == null ? null : AppColors.white,
                  note: marks[day]?.label,
                  mark: switch (marks[day]) {
                    final mark? => Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: SizedBox.square(
                        dimension: 6,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: isChosen && color != null
                                ? AppColors.white
                                : mark.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    null => null,
                  },
                  onTap: day.isBefore(widget.first) || day.isAfter(widget.last)
                      ? null
                      : () => _pick(day),
                );
              },
            ),
          ),
        ),
        if (marks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              AppUtils.keepWords(widget.marksNote!),
              semanticsLabel: widget.marksNote,
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.45),
            ),
          ),
        if (widget.choices.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (:icon, :label, :onTap) in widget.choices)
                  DutyCardButton(
                    icon: icon,
                    label: label,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(context).pop();
                      onTap();
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}
