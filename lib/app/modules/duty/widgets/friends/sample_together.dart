import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/sample_mark.dart';
import 'package:flutter/material.dart';

/// What friends see of each other: a week of two, and the day both have off.
///
/// It is nobody's week, and the same for everybody. A link opens without a
/// login and may be passed on, so it never shows whose duties it leads to.
class SampleTogether extends StatelessWidget {
  const SampleTogether({super.key});

  static const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];
  static const _people = [
    ('나', ['O', 'D', 'D', 'E', 'E', 'O', 'O']),
    ('친구', ['N', 'N', 'O', 'O', 'D', 'O', 'D']),
  ];

  /// Both slept the night before.
  static const _shared = 5;

  // Only the place in the line counts: a sample has no dates.
  static final _days = [
    for (var i = 0; i < _weekdays.length; i++) DateTime.utc(2000, 1, 3 + i),
  ];

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final colors = context.colors;
    final nameWidth = DutyStrip.nameWidthOf(context);
    Widget strip({
      Widget? name,
      bool isFirst = false,
      bool isLast = false,
      required Widget Function(int index) cell,
    }) => DutyStrip(
      days: _days,
      nameWidth: nameWidth,
      name: name,
      cell: (day) {
        final index = day.weekday - DateTime.monday;
        return StripColumn(
          isMarked: index == _shared,
          isFirst: isFirst,
          isLast: isLast,
          child: cell(index),
        );
      },
    );
    return Semantics(
      container: true,
      label: '예시, 나와 친구의 한 주를 나란히 놓으면 같이 쉬는 토요일이 보여요',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    '같이 쉬는 날',
                    style: TextStyle(
                      color: duty.ok,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const SampleMark(),
              ],
            ),
            const SizedBox(height: 8),
            strip(
              isFirst: true,
              cell: (index) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  _weekdays[index],
                  textAlign: TextAlign.center,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.3),
                  style: TextStyle(
                    color: index == _shared ? duty.ok : colors.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            for (final (row, (name, ids)) in _people.indexed)
              strip(
                name: StripName(name, isStrong: row == 0),
                isLast: row == _people.length - 1,
                cell: (index) =>
                    StripDuty(DutyType.builtInById[ids[index]], height: 32),
              ),
          ],
        ),
      ),
    );
  }
}
