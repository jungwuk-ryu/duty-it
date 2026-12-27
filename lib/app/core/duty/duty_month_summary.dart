import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';

/// What one month of a roster adds up to. Nights count on the day they start,
/// and days nothing was entered for count toward nothing.
class DutyMonthSummary {
  DutyMonthSummary._({
    required this.month,
    required this.days,
    required this.knownDays,
    required this.workDays,
    required this.offDays,
    required this.leaveDays,
    required this.leaveQuarters,
    required this.recoveryDays,
    required this.longestNightRun,
    required this.workMinutes,
    required this.overtimeMinutes,
    required this.overtimeDays,
    required this.skippedMeals,
    required this.redDays,
    required this.knownRedDays,
    required this.workedRedDays,
    required this.holidays,
    required this.weekends,
    required this.freeWeekends,
    required this.restRuns,
    required this.singleRests,
    required this.offQuota,
    required this._byType,
    required this._byKind,
    required this._standbyMinutes,
    required this.restByWeekday,
    required this.knownByWeekday,
  });

  /// [monthlyOffDays] is how many days off the hospital gives each month; null
  /// for as many as there are Saturdays, Sundays and holidays.
  factory DutyMonthSummary.of(
    DutyRoster roster,
    DateTime month, {
    int? monthlyOffDays,
  }) {
    final byType = <String, int>{};
    final byKind = <DutyKind, int>{};
    final standbyMinutes = <String, int>{};
    final restByWeekday = List.filled(7, 0);
    final knownByWeekday = List.filled(7, 0);
    final holidays = <DateTime>[];
    final restRuns = <List<DateTime>>[];
    var known = 0, quarters = 0, recovery = 0, longestNights = 0;
    var workMinutes = 0, overtime = 0, overtimeDays = 0, meals = 0;
    var redDays = 0, knownRed = 0, workedRed = 0;
    var weekends = 0, freeWeekends = 0;

    for (final day in DutyRoster.daysOf(month)) {
      final entry = roster.dayOf(day);
      final type = roster.typeOn(day);
      final red = KoreanHolidays.isRedDay(day);
      if (red) redDays++;
      if (KoreanHolidays.isHoliday(day)) holidays.add(day);
      if (type == null) continue;

      known++;
      byType.update(type.id, (count) => count + 1, ifAbsent: () => 1);
      byKind.update(type.kind, (count) => count + 1, ifAbsent: () => 1);
      knownByWeekday[day.weekday % 7]++;
      if (red) knownRed++;
      if (type.isShift) {
        workMinutes += type.length;
        if (red) workedRed++;
        final extra = entry.overtimeMinutes ?? 0;
        overtime += extra;
        if (extra > 0) overtimeDays++;
        if (entry.mealSkipped) meals++;
      }
      for (final worked in roster.standbyWorkOn(day)) {
        workMinutes += worked.minutes;
        standbyMinutes.update(
          type.id,
          (minutes) => minutes + worked.minutes,
          ifAbsent: () => worked.minutes,
        );
      }
      if (type.isNight) {
        final run = roster.nightRun(day).length;
        if (run > longestNights) longestNights = run;
      }
      if (type.isOff) {
        restByWeekday[day.weekday % 7]++;
        if (type.kind == DutyKind.leave) quarters += type.leaveQuarters;
        if (roster.isRecovery(day)) recovery++;
        final last = restRuns.lastOrNull;
        if (last != null && last.last.day == day.day - 1) {
          last.add(day);
        } else {
          restRuns.add([day]);
        }
      }
      if (day.weekday == DateTime.saturday) {
        final sunday = roster.typeOn(DutyRoster.dayAfter(day));
        if (sunday != null) {
          weekends++;
          if (type.isOff && sunday.isOff) freeWeekends++;
        }
      }
    }

    // A single day off is one between two days of work; next to a day nothing
    // was entered for, nobody knows yet.
    final singleRests = restRuns.where((run) {
      if (run.length > 1) return false;
      final before = roster.typeOn(DutyRoster.dayAfter(run.single, -1));
      final after = roster.typeOn(DutyRoster.dayAfter(run.single));
      return before != null && after != null && !before.isOff && !after.isOff;
    }).length;

    return DutyMonthSummary._(
      month: DateTime.utc(month.year, month.month),
      days: DutyRoster.daysIn(month),
      knownDays: known,
      workDays: DutyKind.values
          .where((kind) => kind.isShift)
          .fold(0, (sum, kind) => sum + (byKind[kind] ?? 0)),
      offDays: byKind[DutyKind.off] ?? 0,
      leaveDays: byKind[DutyKind.leave] ?? 0,
      leaveQuarters: quarters,
      recoveryDays: recovery,
      longestNightRun: longestNights,
      workMinutes: workMinutes,
      overtimeMinutes: overtime,
      overtimeDays: overtimeDays,
      skippedMeals: meals,
      redDays: redDays,
      knownRedDays: knownRed,
      workedRedDays: workedRed,
      holidays: holidays,
      weekends: weekends,
      freeWeekends: freeWeekends,
      restRuns: restRuns,
      singleRests: singleRests,
      offQuota:
          monthlyOffDays ?? (KoreanHolidays.knows(month.year) ? redDays : null),
      byType: byType,
      byKind: byKind,
      standbyMinutes: standbyMinutes,
      restByWeekday: restByWeekday,
      knownByWeekday: knownByWeekday,
    );
  }

  /// The first of the month.
  final DateTime month;

  /// How many days the month has, and how many of them something is entered
  /// for.
  final int days;
  final int knownDays;

  /// Days with a shift, days off and days of leave.
  final int workDays;
  final int offDays;
  final int leaveDays;

  /// Yearly leave taken, in quarters of a day.
  final int leaveQuarters;

  /// Days off right after a night.
  final int recoveryDays;

  /// The most nights in a row that touch the month, those before and after it
  /// counted along.
  final int longestNightRun;

  /// Hours of the shifts and of what counts as work of standby, without
  /// overtime.
  final int workMinutes;
  final int overtimeMinutes;
  final int overtimeDays;
  final int skippedMeals;

  /// Saturdays, Sundays and holidays: all of them, those something is entered
  /// for, and those worked.
  final int redDays;
  final int knownRedDays;
  final int workedRedDays;
  final List<DateTime> holidays;

  /// Weekends starting in the month with both days entered, and those of them
  /// free on both.
  final int weekends;
  final int freeWeekends;

  /// Days of rest in the month that follow each other.
  final List<List<DateTime>> restRuns;

  /// Single days off between two days of work.
  final int singleRests;

  /// How many days off there should be. Null when the holidays of that year
  /// are not known, and so neither is their number.
  final int? offQuota;

  /// Days of rest, and days entered, by weekday from Sunday.
  final List<int> restByWeekday;
  final List<int> knownByWeekday;

  final Map<String, int> _byType;
  final Map<DutyKind, int> _byKind;
  final Map<String, int> _standbyMinutes;

  int countOf(DutyType type) => _byType[type.id] ?? 0;

  /// How much of [workMinutes] was worked from this kind of standby.
  int standbyMinutesOf(DutyType type) => _standbyMinutes[type.id] ?? 0;
  int countOfKind(DutyKind kind) => _byKind[kind] ?? 0;

  /// The types the month has, by their ids.
  Iterable<String> get typeIds => _byType.keys;

  /// Days off and days of leave.
  int get restDays => offDays + leaveDays;

  /// Days off received beyond what there should be, or short of it.
  int? get offBalance => offQuota == null ? null : offDays - offQuota!;

  /// The longest stretch of rest in the month, null without one.
  List<DateTime>? get longestRest => restRuns.fold<List<DateTime>?>(
    null,
    (longest, run) => run.length > (longest?.length ?? 0) ? run : longest,
  );

  bool get isEmpty => knownDays == 0;

  /// Whether there is enough of the month to say something about it.
  bool get isStarted => knownDays > 2;

  /// Whether all of it is entered, but for a day at most: a month to compare
  /// others with.
  bool get isComplete => knownDays >= days - 1;
}

/// How often the duties usually come up, to compare a month with.
class DutyMonthReference {
  const DutyMonthReference._({
    required this.months,
    required this.previousMonth,
    required this._shifts,
    required this.restDays,
  });

  /// The average of the full months among the twelve before [month]. Someone
  /// who has just started is compared with the other full months of the year.
  /// Null with fewer than two of them.
  static DutyMonthReference? average(DutyRoster roster, DateTime month) {
    List<DutyMonthSummary> full(Iterable<DateTime> months) => [
      for (final other in months)
        if (DutyMonthSummary.of(roster, other) case final summary
            when summary.isComplete)
          summary,
    ];

    var months = full([
      for (var i = 1; i <= 12; i++) DateTime.utc(month.year, month.month - i),
    ]);
    if (months.length < 2) {
      months = full([
        for (var m = 1; m <= 12; m++)
          if (m != month.month) DateTime.utc(month.year, m),
      ]);
    }
    if (months.length < 2) return null;
    double mean(int Function(DutyMonthSummary) value) =>
        months.fold(0, (sum, month) => sum + value(month)) / months.length;
    return DutyMonthReference._(
      months: months.length,
      previousMonth: null,
      shifts: {
        for (final kind in DutyKind.values)
          if (kind.isShift) kind: mean((month) => month.countOfKind(kind)),
      },
      restDays: mean((month) => month.restDays),
    );
  }

  /// The month before [month], null while it is mostly empty.
  static DutyMonthReference? previous(DutyRoster roster, DateTime month) {
    final before = DutyMonthSummary.of(
      roster,
      DateTime.utc(month.year, month.month - 1),
    );
    if (!before.isStarted) return null;
    return DutyMonthReference._(
      months: 1,
      previousMonth: before.month,
      shifts: {
        for (final kind in DutyKind.values)
          if (kind.isShift) kind: before.countOfKind(kind).toDouble(),
      },
      restDays: before.restDays.toDouble(),
    );
  }

  /// How many months it is made of.
  final int months;

  /// The one month it is, null for an average.
  final DateTime? previousMonth;
  final Map<DutyKind, double> _shifts;
  final double restDays;

  double shifts(DutyKind kind) => _shifts[kind] ?? 0;
}
