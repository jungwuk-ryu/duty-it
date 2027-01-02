import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/roster_table.dart';
import 'package:flutter/material.dart';

/// A month of the ward, as it is in the roster and in the calendars of those
/// who came in.
class WardMonthTable extends StatelessWidget {
  const WardMonthTable({
    super.key,
    required this.month,
    required this.people,
    required this.me,
    required this.today,
    required this.onPerson,
  });

  /// Its first day.
  final DateTime month;
  final List<WardPerson> people;

  /// My number as a member.
  final int me;
  final DateTime today;

  /// Somebody who came in was tapped, and is not me.
  final ValueChanged<WardPerson> onPerson;

  /// So many days before today still show: where somebody comes from tells
  /// how their day will be.
  static const _before = 1;

  VoidCallback? _tapOn(WardPerson person) =>
      !person.hasJoined || person.memberId == me
      ? null
      : () => onPerson(person);

  @override
  Widget build(BuildContext context) {
    final isThisMonth = DateUtils.isSameMonth(month, today);
    return RosterTable(
      key: ValueKey(month),
      month: month,
      rows: people.length,
      today: today,
      firstDay: isThisMonth ? math.max(1, today.day - _before) : 1,
      name: (row) => _name(people[row], isThisMonth ? today : month),
      cell: (row, day, size) => StripDuty.cell(
        people[row].roster.typeOn(day),
        size,
        isElsewhere: people[row].elsewhere.contains(day),
      ),
      onCell: (row, _) => _tapOn(people[row])?.call(),
    );
  }

  /// With what they do on [day], as nobody listens to a whole month of them.
  Widget _name(WardPerson person, DateTime day) {
    final isMe = person.memberId == me;
    final name = isMe ? '나' : person.name;
    final onTap = _tapOn(person);
    return RosterName(
      name,
      isStrong: isMe,
      label: [
        name,
        if (!person.hasJoined) '아직 안 들어옴',
        '${DutyWords.date(day)} ${person.roster.typeOn(day)?.name ?? '모름'}',
        if (person.elsewhere.contains(day)) '다른 병동',
      ].join(', '),
      hint: onTap == null ? null : '한 달 근무 보기',
      onTap: onTap,
    );
  }
}
