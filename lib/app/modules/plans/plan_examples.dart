import 'package:duty_it/app/core/duty/duty_roster.dart';

/// Sentences to begin an appointment with, on days that are still to come. The
/// first is for a day off by [roster], which nurses have and others do not.
List<String> planExamples({
  required DateTime today,
  required DateTime opened,
  DutyRoster? roster,
}) {
  final from = opened.isBefore(today) ? today : opened;
  DateTime after(int days) => DutyRoster.dayAfter(from, days);
  // A day without its month is one of the month that is open.
  String named(DateTime day) =>
      day.year == opened.year && day.month == opened.month
      ? '${day.day}일'
      : '${day.month}월 ${day.day}일';

  final trip = after(9);
  return [
    if (roster == null)
      '${named(after(4))} 2시 병원 견학'
    else
      '${named(_dayOff(roster, after(2)) ?? after(4))} 저녁 7시 동기 모임',
    '내일 ${roster == null ? '저녁 7시' : '2시'} 영화',
    '${trip.month}월 ${trip.day}일 부산 1박 2일',
  ];
}

/// The next day off from [day] on, within two weeks.
DateTime? _dayOff(DutyRoster roster, DateTime day) {
  for (var i = 0; i < 14; i++) {
    final one = DutyRoster.dayAfter(day, i);
    if (roster.typeOn(one)?.isOff ?? false) return one;
  }
  return null;
}
