import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';

/// The roster as a table to keep or hand in, with a line for each day. No
/// name, no hospital and no amount of money is in it.
abstract final class DutyExport {
  /// Comma-separated lines from [from] to [to], both included. Days before the
  /// first duty and after the last are left out; a day without one between them
  /// stays in, empty. Null when the period has no duty at all.
  static String? table(
    DutyRoster roster, {
    required DateTime from,
    required DateTime to,
    bool withRecords = false,
  }) {
    final days = [
      for (var day = from; !day.isAfter(to); day = DutyRoster.dayAfter(day))
        day,
    ];
    final first = days.indexWhere((day) => roster.typeOn(day) != null);
    if (first < 0) return null;
    final last = days.lastIndexWhere((day) => roster.typeOn(day) != null);
    final hasStandby = days.any(
      (day) => roster.typeOn(day)?.kind == DutyKind.call,
    );

    final rows = [
      [
        '날짜',
        '요일',
        '공휴일',
        '근무',
        '시작',
        '끝',
        '근무 시간',
        if (withRecords) ...[
          '초과 근무(분)',
          '식사 못 함',
          if (hasStandby) '대기 중 불려 나간 시각',
        ],
      ],
      for (final day in days.getRange(first, last + 1))
        _row(roster, day, withRecords: withRecords, hasStandby: hasStandby),
    ];
    return rows.map((row) => row.map(_quoted).join(',')).join('\r\n');
  }

  static List<String> _row(
    DutyRoster roster,
    DateTime day, {
    required bool withRecords,
    required bool hasStandby,
  }) {
    final type = roster.typeOn(day);
    final record = roster.dayOf(day);
    final timed = type != null && type.kind.hasHours && type.hasTimes;
    final minutes = type == null
        ? 0
        : type.isShift
        ? type.length
        // The times called in belong to the records.
        : type.countsWholeStandby || withRecords
        ? roster
              .standbyWorkOn(day)
              .fold(0, (sum, worked) => sum + worked.minutes)
        : 0;
    return [
      AppUtils.formatIsoDate(day),
      AppUtils.weekDay2Text(day.weekday),
      KoreanHolidays.nameOf(day) ?? '',
      type?.name ?? '',
      timed ? DutyWords.clock(type.startMinute!) : '',
      timed ? DutyWords.clock(type.endMinute!) : '',
      minutes > 0 ? _hours(minutes) : '',
      if (withRecords) ...[
        // Nothing written down is not the same as leaving on time.
        record.overtimeMinutes?.toString() ?? '',
        record.mealSkipped ? 'O' : '',
        if (hasStandby)
          [
            for (final span in roster.callOutsOn(day))
              '${DutyWords.clockOf(span.start)}–${DutyWords.clockOf(span.end)}',
          ].join(' '),
      ],
    ];
  }

  /// `8`, `7.5`, `12.17`.
  static String _hours(int minutes) =>
      (minutes / 60).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  static String _quoted(String value) => value.contains(RegExp('[",\r\n]'))
      ? '"${value.replaceAll('"', '""')}"'
      : value;
}
