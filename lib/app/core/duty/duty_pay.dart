import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:flutter/foundation.dart';

/// What the person said they are paid by. It stays on the phone.
@immutable
class DutyWage {
  const DutyWage({
    this.monthlyWon,
    this.hourlyWon,
    this.nightAllowanceWon = 0,
    this.standbyAllowanceWon = const {},
  });

  factory DutyWage.fromValue(Map<String, dynamic> value) {
    int? won(String name) => value[name] is int ? value[name] as int : null;
    return DutyWage(
      monthlyWon: won('monthlyWon'),
      hourlyWon: won('hourlyWon'),
      nightAllowanceWon: won('nightAllowanceWon') ?? 0,
      standbyAllowanceWon: {
        if (value['standbyAllowanceWon'] case final Map saved)
          for (final MapEntry(:key, :value) in saved.entries)
            if (key is String && value is int) key: value,
      },
    );
  }

  /// The ordinary wage of a month, or of an hour as the payslip has it.
  final int? monthlyWon;
  final int? hourlyWon;

  /// What the hospital pays for each night on top, and for a day on standby by
  /// the duty's id.
  final int nightAllowanceWon;
  final Map<String, int> standbyAllowanceWon;

  /// The hours a month's ordinary wage is divided by at forty hours a week,
  /// the paid weekly holiday counted along.
  static const monthlyHours = 209;

  /// The ordinary hourly wage, null until either is filled in.
  int? get perHour =>
      hourlyWon ??
      (monthlyWon == null ? null : (monthlyWon! / monthlyHours).round());

  Map<String, dynamic> toValue() => {
    'monthlyWon': monthlyWon,
    'hourlyWon': hourlyWon,
    'nightAllowanceWon': nightAllowanceWon,
    'standbyAllowanceWon': standbyAllowanceWon,
  };

  @override
  bool operator ==(Object other) =>
      other is DutyWage &&
      other.monthlyWon == monthlyWon &&
      other.hourlyWon == hourlyWon &&
      other.nightAllowanceWon == nightAllowanceWon &&
      mapEquals(other.standbyAllowanceWon, standbyAllowanceWon);

  @override
  int get hashCode => Object.hash(monthlyWon, hourlyWon, nightAllowanceWon);
}

/// The hours of a month that are paid extra, and what they come to.
class DutyExtraPay {
  const DutyExtraPay._({
    required this.nightMinutes,
    required this.holidayMinutes,
    required this.holidayMinutesPastEight,
    required this.nights,
    required this.standbyDays,
    required this.standbyWon,
    required this.calledOutMinutes,
    required this.wholeStandbyMinutes,
    required this.standbyNightMinutes,
    required this.overtimeMinutes,
  });

  /// Everything in the month of [month]. A shift counts on the day it starts,
  /// a night into a holiday as the day before it.
  factory DutyExtraPay.of(
    DutyRoster roster,
    DateTime month, {
    DutyWage wage = const DutyWage(),
  }) {
    var night = 0, holiday = 0, pastEight = 0, nights = 0, overtime = 0;
    var standbyDays = 0, standbyWon = 0;
    var calledOut = 0, whole = 0, standbyNight = 0;
    for (final day in DutyRoster.daysOf(month)) {
      final type = roster.typeOn(day);
      if (type == null) continue;
      if (type.kind == DutyKind.call) {
        standbyDays++;
        standbyWon += wage.standbyAllowanceWon[type.id] ?? 0;
        if (type.countsWholeStandby) {
          whole += type.length;
          standbyNight += type.nightMinutes;
        } else {
          for (final span in roster.dayOf(day).callOuts) {
            calledOut += span.end - span.start;
            standbyNight += DutyType.nightOverlap(span.start, span.end);
          }
        }
        continue;
      }
      if (!type.isShift) continue;
      night += type.nightMinutes;
      overtime += roster.dayOf(day).overtimeMinutes ?? 0;
      if (type.isNight) nights++;
      if (KoreanHolidays.isHoliday(day)) {
        const eightHours = 8 * 60;
        holiday += type.length;
        if (type.length > eightHours) pastEight += type.length - eightHours;
      }
    }
    return DutyExtraPay._(
      nightMinutes: night,
      holidayMinutes: holiday,
      holidayMinutesPastEight: pastEight,
      nights: nights,
      standbyDays: standbyDays,
      standbyWon: standbyWon,
      calledOutMinutes: calledOut,
      wholeStandbyMinutes: whole,
      standbyNightMinutes: standbyNight,
      overtimeMinutes: overtime,
    );
  }

  /// Between ten at night and six in the morning.
  final int nightMinutes;

  /// Worked on public holidays, and how much of it was past eight hours a day.
  final int holidayMinutes;
  final int holidayMinutesPastEight;
  final int nights;

  final int standbyDays;

  /// The flat sums for being on standby.
  final int standbyWon;

  /// Standby that counts as work: the time called in, or all of it.
  final int calledOutMinutes;
  final int wholeStandbyMinutes;
  final int standbyNightMinutes;

  /// Overtime written down. Whether it is paid is up to the hospital.
  final int overtimeMinutes;

  /// What the month pays on top of the ordinary wage, before overtime. Null
  /// until the hourly wage is known.
  ///
  /// By law night hours and the first eight of a holiday add half the hourly
  /// wage, the hours of a holiday past eight all of it. Time worked from
  /// standby is overtime: the wage and half of it.
  int? extraWon(DutyWage wage) {
    final perHour = wage.perHour;
    if (perHour == null) return null;
    double pay(int minutes, double rate) => minutes / 60 * perHour * rate;
    return (pay(nightMinutes, 0.5) +
            pay(holidayMinutes - holidayMinutesPastEight, 0.5) +
            pay(holidayMinutesPastEight, 1) +
            pay(calledOutMinutes + wholeStandbyMinutes, 1.5) +
            pay(standbyNightMinutes, 0.5) +
            nights * wage.nightAllowanceWon +
            standbyWon)
        .round();
  }

  /// What the written-down overtime would add if the hospital accepts it.
  int? overtimeWon(DutyWage wage) => wage.perHour == null
      ? null
      : (overtimeMinutes / 60 * wage.perHour! * 1.5).round();
}
