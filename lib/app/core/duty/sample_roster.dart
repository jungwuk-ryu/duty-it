import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';

/// A roster that is nobody's, to show what one is good for. It is never kept.
abstract final class SampleRoster {
  /// Four weeks that leave enough time to recover, also from the last of them
  /// to the first. They begin with a day off and a duty the next morning.
  static const _weeks =
      'O D D E E O N '
      'N N O O D D E '
      'E O D D O E E '
      'N N O O D E O';
  static final _ids = _weeks.split(' ');

  /// The month of [today] with the ones around it. Whatever the hour, the next
  /// duty is tomorrow's.
  static DutyRoster around(DateTime today) {
    final first = DateTime.utc(today.year, today.month - 1);
    final end = DateTime.utc(today.year, today.month + 2);
    return DutyRoster(
      days: {
        for (var day = first; day.isBefore(end); day = DutyRoster.dayAfter(day))
          day: DutyDay(
            typeId: _ids[day.difference(today).inDays % _ids.length],
          ),
      },
    );
  }

  /// [roster] with [month] filled up to its day [filled], and the rest whole.
  static DutyRoster upTo(DutyRoster roster, DateTime month, int filled) =>
      DutyRoster(
        days: {
          for (final MapEntry(key: day, :value) in roster.days.entries)
            if (day.year != month.year ||
                day.month != month.month ||
                day.day <= filled)
              day: value,
        },
      );
}
