import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';

/// A stretch of days that follow each other.
typedef DayStretch = ({DateTime from, DateTime to, int days});

/// Holidays that belong together: a holiday, the days around it and the day
/// off in its place.
typedef HolidayGroup = ({String name, List<DateTime> days});

/// What a year of a roster adds up to. Months that are mostly empty are left
/// out, so that they do not pull the numbers down.
class DutyYearSummary {
  DutyYearSummary._({
    required this.year,
    required this.months,
    required this.longestRest,
    required this.longestWork,
    required this.longestOvertime,
  });

  factory DutyYearSummary.of(
    DutyRoster roster,
    int year, {
    int? monthlyOffDays,
  }) {
    DayStretch? longestRest;
    DayStretch? longestWork;
    ({DateTime day, int minutes})? longestOvertime;
    DayStretch? rest;
    DayStretch? work;
    DayStretch grown(DayStretch? run, DateTime day) => run == null
        ? (from: day, to: day, days: 1)
        : (from: run.from, to: day, days: run.days + 1);

    for (
      var day = DateTime.utc(year);
      day.year == year;
      day = DutyRoster.dayAfter(day)
    ) {
      final type = roster.typeOn(day);
      rest = type != null && type.isOff ? grown(rest, day) : null;
      work = type != null && type.isShift ? grown(work, day) : null;
      if (rest != null && rest.days > (longestRest?.days ?? 0)) {
        longestRest = rest;
      }
      if (work != null && work.days > (longestWork?.days ?? 0)) {
        longestWork = work;
      }
      final overtime = type != null && type.isShift
          ? roster.dayOf(day).overtimeMinutes ?? 0
          : 0;
      if (overtime > (longestOvertime?.minutes ?? 0)) {
        longestOvertime = (day: day, minutes: overtime);
      }
    }
    return DutyYearSummary._(
      year: year,
      months: [
        for (var month = 1; month <= 12; month++)
          DutyMonthSummary.of(
            roster,
            DateTime.utc(year, month),
            monthlyOffDays: monthlyOffDays,
          ),
      ],
      longestRest: longestRest,
      longestWork: longestWork,
      longestOvertime: longestOvertime,
    );
  }

  final int year;

  /// All twelve, the empty ones too.
  final List<DutyMonthSummary> months;
  final DayStretch? longestRest;
  final DayStretch? longestWork;
  final ({DateTime day, int minutes})? longestOvertime;

  /// The months with enough in them to count.
  late final List<DutyMonthSummary> filled = [
    for (final month in months)
      if (month.isStarted) month,
  ];

  /// The months with all their days, to hold against what there should be.
  late final List<DutyMonthSummary> complete = [
    for (final month in months)
      if (month.isComplete && month.offQuota != null) month,
  ];

  bool get isEmpty => filled.isEmpty;

  int sum(int Function(DutyMonthSummary month) value) =>
      filled.fold(0, (total, month) => total + value(month));

  int get knownDays => sum((month) => month.knownDays);
  int get workMinutes => sum((month) => month.workMinutes);

  /// Days off received beyond what there should have been, or short of it,
  /// over the [complete] months: half of one is always short.
  int get offBalance =>
      complete.fold(0, (total, month) => total + month.offBalance!);
  int get offQuota =>
      complete.fold(0, (total, month) => total + month.offQuota!);

  /// The month [value] is highest in, all of them when several share it.
  List<DutyMonthSummary> top(int Function(DutyMonthSummary month) value) {
    if (filled.isEmpty) return const [];
    final highest = filled.map(value).reduce((a, b) => a > b ? a : b);
    return [
      for (final month in filled)
        if (value(month) == highest) month,
    ];
  }

  /// The holidays something is entered for, together where they belong
  /// together.
  List<HolidayGroup> holidayGroups(DutyRoster roster) {
    final groups = <HolidayGroup>[];
    for (final month in months) {
      for (final day in month.holidays) {
        if (roster.typeOn(day) == null) continue;
        final name = KoreanHolidays.nameOf(day)!;
        final last = groups.lastOrNull;
        final gap = last == null ? 99 : day.difference(last.days.last).inDays;
        if (last != null && (gap == 1 || gap < 4 && name == '대체공휴일')) {
          groups.last = (
            // 설날 연휴 and 설날 go by the holiday itself.
            name: last.name.endsWith('연휴') && !name.endsWith('연휴')
                ? name
                : last.name,
            days: [...last.days, day],
          );
        } else {
          groups.add((name: name, days: [day]));
        }
      }
    }
    return groups;
  }
}
