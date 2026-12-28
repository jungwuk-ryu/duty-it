import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';

/// What a friend would be good for, on my own coming days: the place under my
/// roster is still empty.
class FirstFriend extends StatelessWidget {
  const FirstFriend({
    super.key,
    required this.together,
    required this.title,
    required this.note,
    required this.action,
    required this.onAction,
  });

  final Together together;
  final String title;
  final String note;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => DutyCard(
    title: title,
    note: note,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (together.knowsMine) ...[
          ExcludeSemantics(child: _Days(together)),
          const SizedBox(height: 16),
        ],
        AppNormalButton(text: action, width: double.infinity, onTap: onAction),
      ],
    ),
  );
}

class _Days extends StatelessWidget {
  const _Days(this.together);

  final Together together;

  @override
  Widget build(BuildContext context) {
    final days = together.days.take(7).toList();
    final nameWidth = DutyStrip.nameWidthOf(context);
    bool isOff(DateTime day) =>
        together.mine.freedomOn(day).time?.isWholeDay ?? false;
    return Column(
      children: [
        DutyStrip(
          days: days,
          nameWidth: nameWidth,
          cell: (day) => StripColumn(
            isMarked: isOff(day),
            isFirst: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: StripDate(day, today: together.today),
            ),
          ),
        ),
        DutyStrip(
          days: days,
          nameWidth: nameWidth,
          name: const StripName('나'),
          cell: (day) => StripColumn(
            isMarked: isOff(day),
            child: StripDuty(together.mine.typeOn(day)),
          ),
        ),
        DutyStrip(
          days: days,
          nameWidth: nameWidth,
          name: const StripName('친구'),
          cell: (day) => StripColumn(
            isMarked: isOff(day),
            isLast: true,
            child: Container(
              height: 28,
              margin: const EdgeInsets.fromLTRB(1.5, 2, 1.5, 6),
              child: CustomPaint(
                painter: DashedOutlinePainter(
                  color: DutyColors.of(context).outline,
                  radius: 9,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
