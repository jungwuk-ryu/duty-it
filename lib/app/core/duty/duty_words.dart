import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';

/// How times, days and lengths of a roster read in Korean.
abstract final class DutyWords {
  static String _two(int value) => value.toString().padLeft(2, '0');

  /// `07:00`, from minutes after midnight. Those of the next day wrap around.
  static String clock(int minute) {
    final inDay = minute % (24 * 60);
    return '${_two(inDay ~/ 60)}:${_two(inDay % 60)}';
  }

  static String clockOf(DateTime time) =>
      '${_two(time.hour)}:${_two(time.minute)}';

  /// `07:00–15:00`, or null for a duty without set times.
  static String? hours(DutyType type) => type.hasTimes
      ? '${clock(type.startMinute!)}–${clock(type.endMinute!)}'
      : null;

  /// `23–07`, or `06:30–15:00` where it is not on the hour.
  static String? shortHours(DutyType type) {
    if (!type.hasTimes) return null;
    final (start, end) = (type.startMinute!, type.endMinute!);
    if (start % 60 != 0 || end % 60 != 0) return hours(type);
    return '${_two(start ~/ 60 % 24)}–${_two(end ~/ 60 % 24)}';
  }

  /// What a duty comes to in a line: its hours, or what a day off costs.
  static String about(DutyType type) => switch (type.kind) {
    DutyKind.unknown => '무슨 근무인지 아직 몰라요',
    DutyKind.call when type.hasTimes => '${hours(type)} 대기',
    _ when type.hasTimes => '${hours(type)} · ${length(type.length)}',
    DutyKind.leave when type.leaveQuarters > 0 =>
      '연차 ${quarters(type.leaveQuarters)} 사용',
    DutyKind.leave when type.sleepLeaveNights != null =>
      '한 달 나이트 ${type.sleepLeaveNights}개를 넘으면 1일',
    DutyKind.leave => '연차에서 안 빠져요',
    DutyKind.off when type.emergencyOff => '당일에 쉬라고 한 날',
    final kind => kind.label,
  };

  /// `6시간 40분`, `50분`, `0분`.
  static String length(int minutes) {
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (hours == 0) return '$rest분';
    return rest == 0 ? '$hours시간' : '$hours시간 $rest분';
  }

  /// The numbers of a countdown with their units, for setting the numbers
  /// larger: 6시간 40분, and from two days on 3일 4시간. Nothing is said of a
  /// second unit that is 0.
  static List<(int, String)> countdown(int minutes) {
    final (long, short, first, second) = minutes >= 48 * 60
        ? (minutes ~/ (24 * 60), minutes % (24 * 60) ~/ 60, '일', '시간')
        : (minutes ~/ 60, minutes % 60, '시간', '분');
    return [
      if (long > 0) (long, first),
      if (short > 0 || long == 0) (short, second),
    ];
  }

  /// `쓰옾 3일 중 2일차`, where a day off is one of three or more in a row.
  static String? restRun(DutyRun run) => run.length < 3
      ? null
      // 쓰옾 is what nurses call three days off in a row.
      : '${run.length == 3 ? '쓰옾' : '이어서 쉬는'} ${run.length}일 중 '
            '${run.index}일차';

  /// `12월 8일`.
  static String date(DateTime day) => '${day.month}월 ${day.day}일';

  /// `(화)`.
  static String weekday(DateTime day) =>
      '(${AppUtils.weekDay2Text(day.weekday)})';

  /// `12월 8일 (화)`.
  static String dateWithWeekday(DateTime day) => '${date(day)} ${weekday(day)}';

  /// `12/8`.
  static String shortDate(DateTime day) => '${day.month}/${day.day}';

  /// `22–24일`, `30일–1월 2일` from the first and last day of a stretch, with
  /// the month in front when [withMonth].
  static String span(DateTime from, DateTime to, {bool withMonth = false}) {
    final start = withMonth ? date(from) : '${from.day}일';
    if (AppUtils.isSameDay(from, to)) return start;
    if (from.year == to.year && from.month == to.month) {
      return '${withMonth ? '${from.month}월 ' : ''}${from.day}–${to.day}일';
    }
    return '${date(from)}–${date(to)}';
  }

  /// `1–3, 7일` for days of one month, in order.
  static String dayList(Iterable<DateTime> days) {
    final parts = <String>[];
    int? first;
    int? last;
    void close() {
      if (first == null) return;
      parts.add(first == last ? '$first' : '$first–$last');
    }

    for (final day in days) {
      if (last != null && day.day == last + 1) {
        last = day.day;
        continue;
      }
      close();
      first = last = day.day;
    }
    close();
    return parts.isEmpty ? '' : '${parts.join(', ')}일';
  }

  /// `12월 22–24일, 1월 3일` for days of any months, in order.
  static String datesList(Iterable<DateTime> days) {
    final months = <(int, int), List<DateTime>>{};
    for (final day in days) {
      (months[(day.year, day.month)] ??= []).add(day);
    }
    return [
      for (final MapEntry(key: (_, month), value: days) in months.entries)
        '$month월 ${dayList(days)}',
    ].join(', ');
  }

  /// `3일`, `0.5일`, from quarters of a day.
  static String quarters(int quarters) {
    if (quarters % 4 == 0) return '${quarters ~/ 4}일';
    final text = (quarters / 4).toStringAsFixed(2);
    return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}일';
  }

  /// `6.8`, `7`: one place after the point, none for a whole number.
  static String average(double value) {
    final text = value.toStringAsFixed(1);
    return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  }

  /// `23만 원`, `8,400원`: an estimate, to the nearest ten thousand won.
  static String aboutWon(int won) => won.abs() < 10000
      ? '${grouped(won)}원'
      : '${grouped((won / 10000).round())}만 원';

  /// `1,234,000`.
  static String grouped(int value) {
    final digits = value.abs().toString();
    final parts = <String>[
      for (var end = digits.length; end > 0; end -= 3)
        digits.substring(end > 3 ? end - 3 : 0, end),
    ];
    return '${value < 0 ? '-' : ''}${parts.reversed.join(',')}';
  }

  /// `12월 27일 23:00 이브닝 퇴근 → 다음 날 07:00 출근.`
  static String handover(DutyShift before, DutyShift after) {
    final days = AppUtils.calendarDay(after.start)
        .difference(AppUtils.calendarDay(before.end))
        .inDays;
    final when = switch (days) {
      0 => '',
      1 => '다음 날 ',
      _ => '${date(after.start)} ',
    };
    return '${date(before.end)} ${clockOf(before.end)} '
        '${before.calledOut ? '돌아와서' : '${before.type.name} 퇴근'} → '
        '$when${clockOf(after.start)} 출근.';
  }

  /// What a rest that is too short falls short of.
  static String shortfall(RestGap gap) => switch (gap.reason) {
    ShortRest.afterNights => '나이트 ${gap.nights}번 뒤에는 48시간 넘게 쉬는 걸 권해요.',
    ShortRest.underElevenHours =>
      '권장 11시간보다 '
          '${length((DutyRoster.minimumRest - gap.rest).inMinutes)} 짧아요.',
  };

  /// The day a moment falls on as one says it at [now]: 오늘, 오늘 밤, 내일,
  /// 내일 밤, 모레, or its date.
  static String near(DateTime time, DateTime now) {
    final days = AppUtils.calendarDay(time)
        .difference(AppUtils.calendarDay(now))
        .inDays;
    return switch (days) {
      0 => time.hour >= 18 ? '오늘 밤' : '오늘',
      1 => time.hour >= 20 ? '내일 밤' : '내일',
      2 => '모레',
      _ => date(time),
    };
  }
}
