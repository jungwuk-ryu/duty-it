import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';

/// A line of a payslip that the roster can check.
enum PayslipItem {
  nights('나이트', '번'),
  nightHours('야간 시간', '시간'),
  holidayHours('휴일 근무', '시간'),
  overtimeHours('초과 근무', '시간'),
  leaveDays('연차', '일');

  const PayslipItem(this.label, this.unit);

  final String label;
  final String unit;
}

/// What the roster has for the period a payslip pays for, to hold the numbers
/// on the slip against.
class DutyPayslip {
  const DutyPayslip._({
    required this.from,
    required this.to,
    required this.knownDays,
    required this.values,
    required this.days,
  });

  /// The pay of [month], for the work from its [firstDay]: from the first of
  /// the month, or from that day of the month before.
  factory DutyPayslip.of(
    DutyRoster roster,
    DateTime month, {
    int firstDay = 1,
  }) {
    final from = firstDay == 1
        ? DateTime.utc(month.year, month.month)
        : DateTime.utc(month.year, month.month - 1, firstDay);
    final to = firstDay == 1
        ? DateTime.utc(month.year, month.month + 1, 0)
        : DateTime.utc(month.year, month.month, firstDay - 1);
    final days = {for (final item in PayslipItem.values) item: <DateTime>[]};
    var known = 0, night = 0, holiday = 0, overtime = 0, quarters = 0;
    for (var day = from; !day.isAfter(to); day = DutyRoster.dayAfter(day)) {
      final type = roster.typeOn(day);
      if (type == null) continue;
      known++;
      if (type.isShift) {
        night += type.nightMinutes;
        if (type.isNight) days[PayslipItem.nights]!.add(day);
        if (KoreanHolidays.isHoliday(day)) {
          holiday += type.length;
          days[PayslipItem.holidayHours]!.add(day);
        }
        final extra = roster.dayOf(day).overtimeMinutes ?? 0;
        if (extra > 0) {
          overtime += extra;
          days[PayslipItem.overtimeHours]!.add(day);
        }
      } else if (roster.standbyWorkOn(day) case final worked
          when worked.isNotEmpty) {
        // Paid as overtime, or as work on a holiday when it was one.
        final onHoliday = KoreanHolidays.isHoliday(day);
        for (final shift in worked) {
          night += shift.nightMinutes;
          if (onHoliday) {
            holiday += shift.minutes;
          } else {
            overtime += shift.minutes;
          }
        }
        days[onHoliday ? PayslipItem.holidayHours : PayslipItem.overtimeHours]!
            .add(day);
      } else if (type.kind == DutyKind.leave && type.leaveQuarters > 0) {
        quarters += type.leaveQuarters;
        days[PayslipItem.leaveDays]!.add(day);
      }
    }
    return DutyPayslip._(
      from: from,
      to: to,
      knownDays: known,
      values: {
        PayslipItem.nights: days[PayslipItem.nights]!.length.toDouble(),
        PayslipItem.nightHours: night / 60,
        PayslipItem.holidayHours: holiday / 60,
        PayslipItem.overtimeHours: overtime / 60,
        PayslipItem.leaveDays: quarters / 4,
      },
      days: days,
    );
  }

  final DateTime from;
  final DateTime to;
  final int knownDays;
  final Map<PayslipItem, double> values;

  /// The days behind a number, where naming them helps.
  final Map<PayslipItem, List<DateTime>> days;

  int get periodDays => to.difference(from).inDays + 1;
  bool get isComplete => knownDays == periodDays;

  /// How much more the slip has than the roster, less when negative. Payslips
  /// round to a tenth or a hundredth, so a smaller difference is none.
  double differenceFrom(PayslipItem item, double onSlip) {
    final difference = onSlip - values[item]!;
    return difference.abs() < 0.06 ? 0 : difference;
  }
}
