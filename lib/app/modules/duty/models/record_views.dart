import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';

/// The four numbers of a month everyone asks about first.
enum DutyCount {
  day(DutyKind.day, 'D', '데이'),
  evening(DutyKind.evening, 'E', '이브닝'),
  night(DutyKind.night, 'N', '나이트'),
  rest(DutyKind.off, 'O', '쉬는 날');

  const DutyCount(this.kind, this.typeId, this.label);

  /// The kind whose color it wears.
  final DutyKind kind;

  /// The duty everyone knows it by.
  final String typeId;
  final String label;

  String get unit => this == rest ? '일' : '번';

  /// Leave counts as rest, on top of the days off.
  bool holds(DutyType type) => this == rest ? type.isOff : type.kind == kind;

  int of(DutyMonthSummary month) =>
      this == rest ? month.restDays : month.countOfKind(kind);

  double usually(DutyMonthReference reference) =>
      this == rest ? reference.restDays : reference.shifts(kind);

  List<DateTime> daysIn(DutyRoster roster, DateTime month) => [
    for (final day in DutyRoster.daysOf(month))
      if (roster.typeOn(day) case final type? when holds(type)) day,
  ];
}

/// What stands out on the map of a year.
enum YearFocus {
  everything('전체'),
  nights('나이트'),
  rest('쉬는 날'),
  redDays('주말·공휴일'),
  overtime('초과');

  const YearFocus(this.label);

  final String label;
}
