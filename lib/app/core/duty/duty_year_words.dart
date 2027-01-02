import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';

enum YearHighlight {
  rest('가장 길게 쉰 때'),
  work('가장 길게 이어서 일한 때'),
  nights('나이트가 가장 많던 달');

  const YearHighlight(this.label);

  final String label;
}

/// A year's numbers as someone would say them.
abstract final class DutyYearWords {
  /// `3월`, `3월과 7월`, `3월 등 4달`.
  static String months(List<DutyMonthSummary> months) => switch (months) {
    [] => '',
    [final only] => '${only.month.month}월',
    [final first, final second] =>
      '${first.month.month}월과 ${second.month.month}월',
    [final first, ...] => '${first.month.month}월 등 ${months.length}달',
  };

  static String stretch(DayStretch stretch) =>
      '${DutyWords.span(stretch.from, stretch.to, withMonth: true)}, '
      '${stretch.days}일';

  /// How many hours a week came to, counting only the days that are known.
  static String hoursPerWeek(DutyYearSummary year) =>
      DutyWords.average(year.workMinutes / 60 / (year.knownDays / 7));

  /// What was longest and most in the year.
  static List<(YearHighlight, String)> highlights(DutyYearSummary year) {
    final most = year.top(nights);
    final count = most.isEmpty ? 0 : nights(most.first);
    return [
      if (year.longestRest case final rest?)
        (YearHighlight.rest, stretch(rest)),
      if (year.longestWork case final work?)
        (YearHighlight.work, stretch(work)),
      if (count > 0) (YearHighlight.nights, '${months(most)}, $count번'),
    ];
  }

  /// The holidays of the year with the duty on each, to show when asking for
  /// days off. No name is in it but those of the holidays.
  static String holidaysAsText(DutyYearSummary year, DutyRoster roster) {
    final groups = year.holidayGroups(roster);
    final days = [for (final group in groups) ...group.days];
    final worked = days.where((day) => roster.typeOn(day)!.isShift).length;
    return [
      '${year.year}년 공휴일 ${days.length}일 중 $worked일 근무',
      for (final group in groups)
        '${group.name} ${[for (final day in group.days) '${DutyWords.shortDate(day)} ${roster.typeOn(day)!.name}'].join(', ')}',
    ].join('\n');
  }

  static int nights(DutyMonthSummary month) =>
      month.countOfKind(DutyKind.night);
}
