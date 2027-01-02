import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';

/// What the next-duty widget says at one moment.
typedef WidgetDutyCard = ({
  String title,
  String detail,

  /// What [to] is counted down to.
  String? label,
  DateTime? to,

  /// Nothing for the day and nothing to come: a tap leads to putting it in.
  bool isEmpty,

  /// The same on a locked iPhone; null where there is nothing to add.
  WidgetDutyLock? lock,
});

/// What a locked iPhone says at one moment. Where it [counts], the time left
/// until the card's own `to` comes after [line] and after [text].
typedef WidgetDutyLock = ({
  /// Over the clock: `N 퇴근까지`, or `쉬는 날 · 내일 D 07:00`. There is room
  /// for some twenty letters beside the date.
  String line,
  String title,
  String text,

  /// `22:10 출발 · 23:00 시작`.
  String? note,
  bool counts,
});

/// What the next duty says in the notification shade of an Android phone. The
/// native side says the same.
typedef WidgetDutyNotice = ({
  String title,
  String text,

  /// What [to] is counted down to, or what it is time for.
  String label,
  DateTime? to,

  /// The duty it is about, null beside a sentence.
  DutyType? type,
});

/// What the roster widgets get from the app.
///
/// They have to stay right for as long as the roster reaches, whether or not
/// the app is opened again. So the app works out ahead what its own card will
/// say at every moment to come, and a widget only looks up the one it is.
abstract final class WidgetDuty {
  static const version = 1;

  /// How many months from this one on fit in the file.
  static const _monthsAhead = 6;

  /// The card is worked out for this many days at most.
  static const _daysAhead = 62;

  /// The last month's duties, this month's and those to come. It stays the
  /// same all through [today] unless the roster changes.
  static Map<String, Object?> of(
    DutyRoster roster, {
    required DateTime today,
    DutyTiming timing = const DutyTiming(),
  }) {
    final shown = forHomeScreen(roster);
    final day = AppUtils.calendarDay(today);
    return {
      'version': version,
      'days': _days(shown, timing, day),
      'moments': _moments(shown, timing, day),
      'months': _months(shown, day),
    };
  }

  /// Anyone may look at a home screen. A leave that says why someone is away,
  /// such as sick leave, is only a day away there.
  static DutyRoster forHomeScreen(DutyRoster roster) => DutyRoster(
    types: {
      for (final MapEntry(key: id, value: type) in roster.types.entries)
        id: _saysWhy(type)
            ? DutyType(id: id, letter: '휴', name: '휴가', kind: DutyKind.leave)
            : type,
    },
    days: roster.days,
  );

  /// Leave out of the yearly days, or earned by nights, says nothing.
  static bool _saysWhy(DutyType type) =>
      type.kind == DutyKind.leave &&
      type.leaveQuarters == 0 &&
      type.sleepLeaveNights == null &&
      type.id != 'sl';

  static DateTime _firstMonth(DateTime today) =>
      DateTime.utc(today.year, today.month - 1);

  /// The last day there is something to say about.
  static DateTime _lastDay(DutyRoster roster, DateTime today) {
    final last = roster.lastDay;
    if (last == null || last.isBefore(today)) return today;
    final limit = DateTime.utc(today.year, today.month + _monthsAhead, 0);
    return last.isAfter(limit) ? limit : last;
  }

  /// The days a widget can be turned to: from the week the first month starts
  /// in to the end of the month after the last duty, which shows as empty.
  static ({DateTime from, DateTime to}) reach(
    DutyRoster roster,
    DateTime today,
  ) {
    final month = _firstMonth(today);
    final last = _lastDay(roster, today);
    return (
      from: DutyRoster.dayAfter(month, -(month.weekday % 7)),
      to: DateTime.utc(last.year, last.month + 2, 6),
    );
  }

  /// Each of them with a duty or a holiday.
  static List<Map<String, Object?>> _days(
    DutyRoster roster,
    DutyTiming timing,
    DateTime today,
  ) {
    final (:from, :to) = reach(roster, today);
    final lastDuty = _lastDay(roster, today);
    final own = OwnColors.of(roster);
    final days = <Map<String, Object?>>[];
    for (var day = from; !day.isAfter(to); day = DutyRoster.dayAfter(day)) {
      final type = day.isAfter(lastDuty) ? null : roster.typeOn(day);
      final isHoliday = KoreanHolidays.isHoliday(day);
      if (type == null && !isHoliday) continue;
      final shift = roster.shiftOn(day);
      days.add({
        'day': AppUtils.formatIsoDate(day),
        if (type != null) ...{
          'letter': type.letter,
          'name': type.name,
          'kind': type.kind.name,
          'tone': ?_toneOf(type, own),
          if (shift != null) ...{
            'start': _time(shift.start),
            'end': _time(shift.end),
            if (timing.leaveFor(shift) case final leave?) 'leave': _time(leave),
          },
          // A day off to oneself: not one a night is slept away on.
          if (type.isOff && !roster.isRecovery(day)) 'isFree': true,
        },
        if (isHoliday) 'isHoliday': true,
      });
    }
    return days;
  }

  /// The fill from its top to its bottom and the letter on it, each for the
  /// day and for the night. Null for the colors a widget has itself.
  static List<int>? _toneOf(DutyType type, OwnColors own) {
    final light = DutyColors.light.wearing(own).toneFor(type);
    if (light == DutyColors.light.toneOf(type.kind)) return null;
    final dark = DutyColors.dark.wearing(own).toneFor(type);
    return [
      for (final color in [
        light.top,
        dark.top,
        light.bottom,
        dark.bottom,
        light.ink,
        dark.ink,
      ])
        color.toARGB32() & 0xFFFFFF,
    ];
  }

  /// What the card on top of the roster says from each moment on, the first
  /// of them last midnight.
  static List<Map<String, Object?>> _moments(
    DutyRoster roster,
    DutyTiming timing,
    DateTime today,
  ) {
    final limit = DutyRoster.dayAfter(today, _daysAhead);
    final runsOut = DutyRoster.dayAfter(_lastDay(roster, today), 2);
    final isCut = runsOut.isAfter(limit);
    final end = isCut ? limit : runsOut;
    final times =
        <DateTime>{
              for (
                var day = today;
                !day.isAfter(end);
                day = DutyRoster.dayAfter(day)
              )
                day,
              for (final (index, shift) in roster.shifts.indexed) ...[
                shift.start,
                shift.end,
                // Until when it is asked how the shift ended, the day's sleep
                // after a night, and when to leave for the next one.
                shift.end.add(DutyNow.justEnded),
                timing
                    .sleepAfter(
                      shift,
                      next: roster.shifts.elementAtOrNull(index + 1),
                    )
                    .to,
                ?timing.leaveFor(shift),
                shift.start.subtract(DutyNow.closeTo(shift)),
              ],
            }
            .where((time) => !time.isBefore(today) && !time.isAfter(end))
            .toList()
          ..sort();
    final moments = <Map<String, Object?>>[];
    WidgetDutyCard? last;
    for (final time in times) {
      final card = isCut && time == end
          ? _notice('듀잇을 한 번 열어 주세요', '앱을 열면 근무 표시')
          : cardAt(time, roster, timing: timing);
      if (card == last) continue;
      last = card;
      moments.add({
        'from': _time(time),
        'title': card.title,
        'detail': card.detail,
        if (card.to case final to?) ...{'label': card.label, 'to': _time(to)},
        if (card.isEmpty) 'isEmpty': true,
        if (card.lock case final lock?)
          'lock': {
            'line': lock.line,
            'title': lock.title,
            'text': lock.text,
            'note': ?lock.note,
            if (lock.counts) 'counts': true,
          },
      });
    }
    return moments;
  }

  static WidgetDutyCard _notice(
    String title,
    String detail, {
    bool isEmpty = false,
  }) => (
    title: title,
    detail: detail,
    label: null,
    to: null,
    isEmpty: isEmpty,
    lock: null,
  );

  /// What the app's own card says of [roster] at [now], in fewer words.
  static WidgetDutyCard cardAt(
    DateTime now,
    DutyRoster roster, {
    DutyTiming timing = const DutyTiming(),
  }) {
    final state = DutyNow.at(now, roster, timing: timing);
    if (state.countdownTo == null && state.type == null) {
      return roster.firstDay == null
          ? _notice('근무표를 넣어 주세요', '다음 근무', isEmpty: true)
          : _notice('다음 근무표 대기 중', '나왔으면 눌러서 넣기', isEmpty: true);
    }
    return (
      title: state.title,
      detail: state.shortDetail,
      label: state.countdownLabel,
      to: state.countdownTo,
      isEmpty: false,
      lock: _lockOf(state, now, roster, timing),
    );
  }

  /// While a shift is near, a locked phone counts down to it. At other times
  /// it says when the next one is: one plans by the day then, not the hour.
  static WidgetDutyLock _lockOf(
    DutyNow state,
    DateTime now,
    DutyRoster roster,
    DutyTiming timing,
  ) {
    final today = AppUtils.calendarDay(now);
    final isOwn =
        state.moment == DutyMoment.free &&
        state.type?.kind == DutyKind.off &&
        !roster.isRecovery(today);
    final title = isOwn ? '오늘은 쉬는 날' : state.title;
    final label = state.countdownLabel;
    final next = state.next;
    if (state.moment == DutyMoment.working) {
      return (
        line: '${state.type!.letter} $label',
        title: title,
        text: label!,
        note: null,
        counts: true,
      );
    }
    if (next == null) {
      return (
        line: title,
        title: title,
        text: state.shortDetail,
        note: null,
        counts: false,
      );
    }
    final starts = DutyWords.clockOf(next.start);
    if (state.moment == DutyMoment.beforeShift) {
      final leave = timing.leaveFor(next);
      return (
        line: '${next.type.letter} $label',
        title: title,
        text: label!,
        note: [
          if (leave != null && leave.isAfter(now))
            '${DutyWords.clockOf(leave)} 출발',
          '$starts 시작',
        ].join(' · '),
        counts: true,
      );
    }
    final days = AppUtils.calendarDay(next.start).difference(today).inDays;
    final day = switch (days) {
      < 2 => DutyWords.near(next.start, now),
      < 7 => '${AppUtils.weekDay2Text(next.start.weekday)}요일',
      _ => DutyWords.date(next.start),
    };
    return (
      line: [
        if (isOwn) '쉬는 날 ·',
        day,
        next.type.letter,
        // A week off and more leaves no room for it, nor a need.
        if (days < 7) starts,
      ].join(' '),
      title: title,
      text: '다음은 $day ${next.type.name}',
      note: '$starts 시작',
      counts: false,
    );
  }

  /// So long before the end a countdown gives way to a word.
  static const _soon = Duration(minutes: 10);

  /// It names the day, not "today": a phone that saves its battery may show it
  /// for longer than it was meant for.
  static WidgetDutyNotice noticeAt(
    DateTime now,
    DutyRoster roster, {
    DutyTiming timing = const DutyTiming(),
  }) {
    final card = cardAt(now, roster, timing: timing);
    final shift = roster.shifts
        .where((shift) => shift.end.isAfter(now))
        .firstOrNull;
    if (shift == null) {
      return (
        title: card.isEmpty ? card.title : '다음 근무 미정',
        text: card.isEmpty ? card.detail : '근무표가 나왔으면 눌러서 넣기',
        label: '',
        to: null,
        type: null,
      );
    }
    final isOn = !shift.start.isAfter(now);
    // The way there comes first, once the card counts down to it.
    final leaving = switch (card.to) {
      final to? when to.isAfter(now) && to.isBefore(shift.start) => to,
      _ => null,
    };
    final (to, label, soon) = switch (leaving) {
      _ when isOn => (shift.end, '퇴근까지', '퇴근'),
      final leaving? => (leaving, '출발까지', '출발'),
      null => (shift.start, '시작까지', '시작'),
    };
    final left = to.difference(now);
    final isFar = !isOn && left > const Duration(days: 1);
    final name = shift.type.name;
    final hours = DutyWords.hours(shift.type)!;
    final leave = timing.leaveFor(shift);
    return (
      title: isOn ? '$name 근무 중' : '$name $hours',
      text: isOn
          ? hours
          : [
              '${shift.start.month}.${shift.start.day} '
                  '${AppUtils.weekDay2Text(shift.start.weekday)}',
              if (leave != null && leave.isAfter(now))
                '${DutyWords.clockOf(leave)} 출발',
            ].join(' · '),
      label: isFar
          ? ''
          : left <= _soon
          ? '곧 $soon'
          : label,
      to: isFar || left <= _soon ? null : to,
      type: shift.type,
    );
  }

  static List<Map<String, Object?>> _months(DutyRoster roster, DateTime today) {
    final last = _lastDay(roster, today);
    return [
      for (
        var month = _firstMonth(today);
        !month.isAfter(last);
        month = DateTime.utc(month.year, month.month + 1)
      )
        if (noteOn(month, roster) case final note?)
          {
            'month': AppUtils.formatIsoDate(month).substring(0, 7),
            'note': note,
          },
    ];
  }

  /// What [month] adds up to, as the records say it, once all of it is in.
  static String? noteOn(DateTime month, DutyRoster roster) {
    final summary = DutyMonthSummary.of(roster, month);
    if (summary.knownDays < summary.days) return null;
    final nights = summary.countOfKind(DutyKind.night);
    return [
      if (nights > 0) '나이트 $nights',
      '쉬는 날 ${summary.restDays}',
    ].join(' · ');
  }

  /// `2026-12-28T23:00`: without an offset, a time is Korea's.
  static String _time(DateTime time) => time.toIso8601String().substring(0, 16);
}
