import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/time_field.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';

/// The hours of an appointment, typed as numbers.
class PlanTimeSheet extends StatefulWidget {
  const PlanTimeSheet({super.key, required this.plan, required this.onPick});

  static Future<void> show(BuildContext context, PlanTimeSheet sheet) =>
      ConditionSheet.show<void>(context, (_) => sheet);

  final Plan plan;

  /// Hears minutes as [Plan] has them, and null for an end nobody gave.
  final void Function(int start, int? end) onPick;

  @override
  State<PlanTimeSheet> createState() => _PlanTimeSheetState();
}

class _PlanTimeSheetState extends State<PlanTimeSheet> {
  static const _day = 24 * 60;

  late int? _start = widget.plan.start;
  late int? _typedEnd = switch (widget.plan.end) {
    final end? => end % _day,
    null => null,
  };

  bool get _isOneDay => widget.plan.nights == 0;

  /// The end after the midnight the last day begins with. One before the
  /// beginning is that of the night.
  int? get _end => switch ((_start, _typedEnd)) {
    (_, null) || (null, _) => null,
    (final start?, final end?) when _isOneDay && end == start => null,
    (final start?, final end?) when _isOneDay && end < start => end + _day,
    (_, final end) => end,
  };

  void _apply() {
    final start = _start;
    if (start == null) return;
    Navigator.of(context).pop();
    widget.onPick(start, _end);
  }

  @override
  Widget build(BuildContext context) {
    final end = _end;
    return ConditionSheet(
      title: '몇 시예요?',
      note: '끝나는 시각은 비워 둬도 돼요',
      applyLabel: '이 시각으로',
      canApply: _start != null,
      onApply: _apply,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: LabeledField(
                label: '시작',
                child: TimeField(
                  label: '시작 시각',
                  minute: _start,
                  hint: '19:00',
                  autofocus: true,
                  onChanged: (minute) => setState(() => _start = minute),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 13),
              child: ExcludeSemantics(
                child: Text(
                  '–',
                  style: TextStyle(color: context.colors.muted, fontSize: 17),
                ),
              ),
            ),
            Expanded(
              child: LabeledField(
                label: _isOneDay ? '끝' : '마지막 날 끝',
                child: TimeField(
                  label: _isOneDay ? '끝나는 시각' : '마지막 날 끝나는 시각',
                  minute: _typedEnd,
                  hint: '21:00',
                  onChanged: (minute) => setState(() => _typedEnd = minute),
                ),
              ),
            ),
          ],
        ),
        if (_isOneDay && end != null && end >= _day)
          RecordNote('다음 날 ${DutyWords.clock(end)}에 끝나요'),
        const SizedBox(height: 4),
      ],
    );
  }
}
