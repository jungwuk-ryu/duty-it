import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';

/// Where someone is between their shifts.
enum DutyMoment {
  /// In the middle of a shift.
  working,

  /// Home from a night, up to when the day's sleep ends.
  sleeping,

  /// With the next shift close enough to get ready for.
  beforeShift,

  /// With time of their own.
  free,
}

/// A thing to know or do right now, shown beside the countdown.
enum DutyHint {
  drowsyHours,
  caffeine,
  handover,
  leaveTime,
  wakeTime,
  nap,
  bedtime,
  setCommute,
  holidayPay,

  /// Asks when the shift that just ended really ended.
  logLeaving,

  /// Asks whether there was time to eat.
  logMeal,

  /// Offers a page of the diary for the duty that is over.
  diary,

  /// An alarm of this phone that is going to ring, or one turned off.
  alarm,
  alarmOff,

  /// Offers an alarm for a time to get up.
  setAlarm,

  /// None rings, and none is needed.
  noAlarm,

  /// The phone does not ring the way it was asked to.
  alarmTrouble,
}

/// How this phone stands with the alarms of the roster. [isSettled] once
/// somebody has seen to them or waved them away.
typedef DutyAlarms = ({
  WakePlan plan,
  WakeStanding standing,
  WakeTrouble? trouble,
  bool isSettled,
});

/// A line on the card: what it is about and what it says. [done] is said of
/// something already written down or past.
typedef DutyHintLine = ({DutyHint hint, String text, bool done});

/// What the card on top of the roster says at one moment.
class DutyNow {
  const DutyNow._({
    required this.moment,
    required this.type,
    required this.eyebrow,
    required this.title,
    required this.detail,
    required this.shortDetail,
    required this.countdownLabel,
    required this.countdownTo,
    required this.current,
    required this.previous,
    required this.next,
    required this.gap,
    required this.hints,
    required this.endedJustNow,
    required this.hasAlarms,
    required this.alarm,
    required this.trouble,
  });

  /// With [wroteOn], which tells whether there is a page for the duty of a day,
  /// the card asks for one. With [alarms] it tells of those beside the times to
  /// get up.
  factory DutyNow.at(
    DateTime now,
    DutyRoster roster, {
    DutyTiming timing = const DutyTiming(),
    bool Function(DateTime day)? wroteOn,
    DutyAlarms? alarms,
  }) => _DutyNowReader(now, roster, timing, wroteOn, alarms).read();

  final DutyMoment moment;

  /// The duty the card is about: the one going on or ahead, or today's day
  /// off. Null when nothing is entered for today.
  final DutyType? type;

  /// A few words above the title: how far into a run of nights, or the date.
  final String eyebrow;
  final String title;

  /// The hours, or what comes next. [shortDetail] is for the folded card.
  final String detail;
  final String shortDetail;

  /// What the countdown runs to, null while no shift is ahead.
  final String? countdownLabel;
  final DateTime? countdownTo;

  final DutyShift? current;
  final DutyShift? previous;
  final DutyShift? next;

  /// Too little rest before the shift ahead.
  final RestGap? gap;
  final List<DutyHintLine> hints;

  /// The shift that ended in the last two hours, whose leaving time and meal
  /// can be written down in one tap.
  final DutyShift? endedJustNow;

  /// Whether there is more to a time to get up than to know it.
  final bool hasAlarms;

  /// The key of the one a hint tells of, also while there is none yet.
  final String? alarm;

  /// What keeps the phone from ringing as it should, while there is something
  /// to ring for.
  final WakeTrouble? trouble;

  bool get hasShiftAhead => countdownTo != null;

  /// How long the countdown still runs at [now], in whole minutes: a minute
  /// that has begun still counts.
  int? minutesLeft(DateTime now) {
    final to = countdownTo;
    if (to == null) return null;
    final seconds = to.difference(now).inSeconds;
    return seconds <= 0 ? 0 : (seconds + 59) ~/ 60;
  }

  /// For this long after a shift, how it ended is still to be written down.
  static const justEnded = Duration(hours: 2);

  /// How long before it starts [shift] is the next thing on one's mind: half a
  /// day for a morning, longer for a later start.
  static Duration closeTo(DutyShift shift) => switch (shift.type.kind) {
    DutyKind.day || DutyKind.education => const Duration(hours: 11),
    _ => const Duration(hours: 16),
  };

  /// The last coffee of a night: it keeps one up for some six hours, and the
  /// sleep after a night starts an hour after it ends.
  static DateTime lastCoffeeFor(DutyShift night) =>
      night.end.subtract(const Duration(hours: 5));

  /// `데이 근무`, but `중간 근무` for a duty already called one.
  static String workName(DutyType type) =>
      type.name.endsWith('근무') ? type.name : '${type.name} 근무';
}

class _DutyNowReader {
  _DutyNowReader(this.now, this.roster, this.timing, this.wroteOn, this.alarms);

  final DateTime now;
  final DutyRoster roster;
  final DutyTiming timing;
  final bool Function(DateTime day)? wroteOn;
  final DutyAlarms? alarms;

  /// What [DutyNow.alarm] is going to be.
  String? alarm;

  /// Whoever counts on an alarm has to know first of all.
  late final WakeTrouble? trouble = alarms?.plan.after(now) == null
      ? null
      : alarms!.trouble;

  late final DateTime today = AppUtils.calendarDay(now);
  late final DutyShift? current = roster.shiftAt(now);
  late final DutyShift? previous = roster.shiftBefore(now);
  late final DutyShift? next = roster.shiftAfter(now);

  /// The shift that ended within two hours, while nothing is written down of
  /// when it really did.
  late final DutyShift? endedJustNow = switch (previous) {
    final shift?
        when current == null && now.difference(shift.end) < DutyNow.justEnded =>
      shift,
    _ => null,
  };

  DutyNow read() {
    if (current case final shift?) return _working(shift);
    if (previous case final shift?
        when shift.isNight &&
            now.isBefore(timing.sleepAfter(shift, next: next).to) &&
            !_startsBeforeWaking(shift)) {
      return _sleeping(shift);
    }
    if (next case final shift? when _isClose(shift)) return _before(shift);
    return _free();
  }

  /// A shift that begins before the sleep after a night would end leaves no
  /// such sleep.
  bool _startsBeforeWaking(DutyShift night) =>
      next != null && next!.start.isBefore(timing.sleepAfter(night).to);

  bool _isClose(DutyShift shift) =>
      shift.day == today ||
      shift.start.difference(now) <= DutyNow.closeTo(shift);

  /// `나이트 3연속 중 1일차`, or the date with the holiday it is.
  String _place(DutyShift shift) {
    final run = roster.nightRun(shift.day);
    if (run.length > 1) return '나이트 ${run.length}연속 중 ${run.index}일차';
    return _date(shift.day);
  }

  String _date(DateTime day) =>
      [DutyWords.dateWithWeekday(day), ?KoreanHolidays.nameOf(day)].join(' · ');

  static String _hours(DutyShift shift) =>
      '${DutyWords.clockOf(shift.start)} – ${DutyWords.clockOf(shift.end)}';

  static String _hour(DateTime time) => time.minute == 0
      ? '${time.hour.toString().padLeft(2, '0')}시'
      : DutyWords.clockOf(time);

  /// `내일 데이 07:00`.
  String? get _nextWords => next == null
      ? null
      : '${DutyWords.near(next!.start, now)} ${next!.type.name} '
            '${DutyWords.clockOf(next!.start)}';

  DutyNow _card({
    required DutyMoment moment,
    required DutyType? type,
    required String eyebrow,
    required String title,
    required String detail,
    String? shortDetail,
    String? countdownLabel,
    DateTime? countdownTo,
    RestGap? gap,
    List<DutyHintLine> hints = const [],
  }) => DutyNow._(
    moment: moment,
    type: type,
    eyebrow: eyebrow,
    title: title,
    detail: detail,
    shortDetail: shortDetail ?? detail,
    countdownLabel: countdownLabel,
    countdownTo: countdownTo,
    current: current,
    previous: previous,
    next: next,
    gap: gap,
    hints: [
      if (trouble case final trouble?)
        (hint: DutyHint.alarmTrouble, text: trouble.brief, done: false),
      ...hints,
    ],
    endedJustNow: endedJustNow,
    hasAlarms: alarms != null,
    alarm: alarm,
    trouble: trouble,
  );

  // ---------- Alarms ----------

  WakeAlarm? _alarmOf(DutyShift shift, WakeKind kind) => alarms?.plan.alarms
      .where((alarm) => alarm.day == shift.day && alarm.kind == kind)
      .firstOrNull;

  /// The time to get up by [words], and whether an alarm sees to it. [plain] is
  /// all there is to say where this phone does not ring.
  DutyHintLine _gettingUp(
    DutyShift shift,
    WakeKind kind, {
    required String words,
    required DutyHintLine plain,
    required String Function(WakeAlarm alarm) ringing,
  }) {
    if (alarms == null) return plain;
    alarm = WakeAlarm.keyOf(shift.day, kind);
    final planned = _alarmOf(shift, kind);
    return switch (alarms!.standing) {
      WakeStanding.on when planned != null && !planned.isSkipped => (
        hint: DutyHint.alarm,
        text: ringing(planned),
        done: false,
      ),
      WakeStanding.on => (
        hint: DutyHint.alarmOff,
        text: '$words · 알람 꺼짐',
        done: false,
      ),
      WakeStanding.off when !alarms!.isSettled => (
        hint: DutyHint.setAlarm,
        text: '$words · 알람 맞추기',
        done: false,
      ),
      _ => plain,
    };
  }

  DutyNow _working(DutyShift shift) {
    final holiday = KoreanHolidays.isHoliday(shift.day);
    return _card(
      moment: DutyMoment.working,
      type: shift.type,
      eyebrow: _place(shift),
      title: '${DutyNow.workName(shift.type)} 중',
      detail: _hours(shift),
      countdownLabel: '퇴근까지',
      countdownTo: shift.end,
      hints: [
        ..._nightHints(shift),
        if (holiday) (hint: DutyHint.holidayPay, text: '휴일 근무', done: false),
        (
          hint: DutyHint.handover,
          text: '${DutyWords.clockOf(shift.end)} 인계',
          done: false,
        ),
        _meal(shift),
      ],
    );
  }

  /// Between two and six in the morning everyone is at their sleepiest.
  List<DutyHintLine> _nightHints(DutyShift shift) {
    if (!shift.isNight) return const [];
    final two = DutyRoster.dayAfter(shift.day).add(const Duration(hours: 2));
    final six = DutyRoster.dayAfter(shift.day).add(const Duration(hours: 6));
    final lastCoffee = DutyNow.lastCoffeeFor(shift);
    final passed = !now.isBefore(lastCoffee);
    return [
      if (shift.start.isBefore(two) &&
          !shift.end.isBefore(six) &&
          now.isBefore(six))
        (
          hint: DutyHint.drowsyHours,
          text: now.isBefore(two) ? '02–06시 졸음 고비' : '지금이 졸음 고비예요 · 06시까지',
          done: false,
        ),
      if (lastCoffee.isAfter(shift.start))
        (
          hint: DutyHint.caffeine,
          text: passed ? '카페인 마감 지났어요' : '카페인은 ${_hour(lastCoffee)}까지',
          done: passed,
        ),
    ];
  }

  DutyHintLine _meal(DutyShift shift) {
    final skipped = roster.dayOf(shift.day).mealSkipped;
    return (
      hint: DutyHint.logMeal,
      text: skipped ? '식사 못 함 기록됨' : '식사 못 했어요',
      done: skipped,
    );
  }

  /// Asks when the shift really ended, or says what was written down.
  List<DutyHintLine> _leavingHints() {
    final shift = endedJustNow;
    if (shift == null) return const [];
    final written = roster.dayOf(shift.day).overtimeMinutes;
    final late = now.difference(shift.end).inMinutes;
    return [
      (
        hint: DutyHint.logLeaving,
        text: switch (written) {
          null when late < 5 => '정시 퇴근 기록',
          null =>
            '퇴근 ${DutyWords.clockOf(now)} · 초과 ${DutyWords.length(late)} 기록',
          0 => '정시 퇴근 기록됨',
          final minutes => '초과 ${DutyWords.length(minutes)} 기록됨',
        },
        done: written != null,
      ),
      _meal(shift),
    ];
  }

  /// Offers to write about the duty that just ended, or about today's for as
  /// long as nothing is written.
  List<DutyHintLine> _diaryHint() {
    final wroteOn = this.wroteOn;
    final shift = endedJustNow ?? (current == null ? previous : null);
    if (wroteOn == null || shift == null) return const [];
    final isWritten = wroteOn(shift.day);
    if (endedJustNow == null && (isWritten || shift.day != today)) {
      return const [];
    }
    return [
      (
        hint: DutyHint.diary,
        text: isWritten ? '일지 이어 쓰기' : '일지 한 줄',
        done: isWritten,
      ),
    ];
  }

  DutyNow _sleeping(DutyShift night) {
    final sleep = timing.sleepAfter(night, next: next);
    final justEnded = endedJustNow != null;
    return _card(
      moment: DutyMoment.sleeping,
      type: night.type,
      eyebrow: justEnded
          ? '퇴근 체크 · ${night.type.name} ${_hours(night)}'
          : '나이트 뒤 ${DutyWords.clockOf(sleep.from)}–'
                '${DutyWords.clockOf(sleep.to)}',
      title: justEnded ? '수고했어요' : '지금은 자는 시간',
      detail: _nextWords == null ? '다음 근무 미정' : '다음은 $_nextWords',
      shortDetail: _nextWords ?? '다음 근무 미정',
      countdownLabel: next == null ? null : '다음 근무까지',
      countdownTo: next?.start,
      hints: [
        if (!justEnded) ?_afterNight(night),
        ..._leavingHints(),
        ..._diaryHint(),
        if (justEnded) ?_afterNight(night),
      ],
    );
  }

  /// What gets them up from the sleep after [night]. That may be the alarm for
  /// what is on later that day.
  DutyHintLine? _afterNight(DutyShift night) {
    if (alarms == null || alarms!.standing == WakeStanding.timesOnly) {
      return null;
    }
    final to = timing.sleepAfter(night, next: next).to;
    final other = _alarmOf(night, WakeKind.afterNight) != null
        ? null
        : alarms!.plan.after(now);
    final (shift, kind, at) = other != null && !other.ringsAt.isAfter(to)
        ? (other.shift, other.kind, other.ringsAt)
        : (night, WakeKind.afterNight, to);
    final line = _wakeLine(shift, kind, at);
    // A time alone is on the card as it is.
    return line.hint == DutyHint.wakeTime ? null : line;
  }

  DutyHintLine _wakeLine(DutyShift shift, WakeKind kind, DateTime at) {
    final words = '${DutyWords.clockOf(at)} 기상';
    return _gettingUp(
      shift,
      kind,
      words: words,
      plain: (hint: DutyHint.wakeTime, text: words, done: false),
      ringing: (alarm) => '${DutyWords.clockOf(alarm.ringsAt)} 기상 알람',
    );
  }

  DutyNow _before(DutyShift shift) {
    final gap = roster.shortRests[shift.day];
    final leave = timing.leaveFor(shift);
    final toLeave = leave != null && now.isBefore(leave);
    return _card(
      moment: DutyMoment.beforeShift,
      type: shift.type,
      eyebrow: gap == null
          ? _place(shift)
          : '휴식 ${DutyWords.length(gap.rest.inMinutes)} · 권장 '
                '${gap.reason == ShortRest.afterNights ? 48 : 11}시간보다 짧아요',
      title: '${DutyWords.near(shift.start, now)} ${shift.type.name}',
      detail: _hours(shift),
      countdownLabel: toLeave ? '출발까지' : '시작까지',
      countdownTo: toLeave ? leave : shift.start,
      gap: gap,
      hints: [
        if (endedJustNow case final ended?
            when roster.dayOf(ended.day).overtimeMinutes == null)
          ..._leavingHints(),
        if (endedJustNow != null) ..._diaryHint(),
        ..._readyHints(shift),
      ],
    );
  }

  List<DutyHintLine> _readyHints(DutyShift shift) {
    final leave = timing.leaveFor(shift);
    if (leave == null) {
      // Without the way to work there is no time to ring at either.
      final offers = alarms?.standing == WakeStanding.off && !alarms!.isSettled;
      return [
        (
          hint: offers ? DutyHint.setAlarm : DutyHint.setCommute,
          text: offers ? '출근 알람 맞추기' : '출발 시각 맞추기',
          done: false,
        ),
      ];
    }
    final leaving = (
      hint: DutyHint.leaveTime,
      text: '${DutyWords.clockOf(leave)} 출발',
      done: false,
    );
    final wake = timing.wakeFor(shift)!;
    if (shift.isNight) {
      final first = !roster.isNight(DutyRoster.dayAfter(shift.day, -1));
      final nap = timing.napBefore(shift)!;
      final lastCoffee = DutyNow.lastCoffeeFor(shift);
      return [
        if (first) ?_nap(shift, from: nap.from, to: nap.to),
        leaving,
        (
          hint: DutyHint.caffeine,
          text: '카페인은 ${_hour(lastCoffee)}까지',
          done: false,
        ),
      ];
    }
    if (shift.type.kind == DutyKind.day ||
        shift.type.kind == DutyKind.education) {
      if (!now.isBefore(wake)) return [leaving];
      const fullSleep = Duration(hours: 7, minutes: 30);
      final bed = wake.subtract(fullSleep);
      final left = wake.difference(now);
      return [
        _wakeLine(shift, WakeKind.wake, wake),
        if (now.isBefore(bed) && _isAtHomeBy(bed))
          (
            hint: DutyHint.bedtime,
            text: '${DutyWords.clockOf(bed)}에 누우면 7시간 30분',
            done: false,
          )
        else if (left >= const Duration(minutes: 90) && _isAtHomeBy(now))
          (
            hint: DutyHint.bedtime,
            text: '지금 자면 ${DutyWords.length(left.inMinutes)}',
            done: false,
          ),
        leaving,
      ];
    }
    return [?_evening(shift, ready: wake), leaving];
  }

  DutyHintLine? _nap(
    DutyShift shift, {
    required DateTime from,
    required DateTime to,
  }) {
    if (now.isBefore(from)) {
      final words = '${DutyWords.clockOf(from)} 낮잠';
      return _gettingUp(
        shift,
        WakeKind.nap,
        words: words,
        plain: (hint: DutyHint.nap, text: '$words 90분', done: false),
        ringing: (alarm) => '$words · ${DutyWords.clockOf(alarm.ringsAt)} 알람',
      );
    }
    final alarm = _alarmOf(shift, WakeKind.nap);
    if (alarm == null || alarm.isSkipped || !now.isBefore(alarm.ringsAt)) {
      return null;
    }
    final words = '${DutyWords.clockOf(to)} 낮잠 기상';
    final line = _gettingUp(
      shift,
      WakeKind.nap,
      words: words,
      plain: (hint: DutyHint.nap, text: words, done: false),
      ringing: (_) => '$words 알람',
    );
    return line.hint == DutyHint.alarm ? line : null;
  }

  /// An evening duty leaves the morning to sleep in, unless somebody wants an
  /// alarm all the same.
  DutyHintLine? _evening(DutyShift shift, {required DateTime ready}) {
    if (alarms?.standing != WakeStanding.on) return null;
    final alarm = _alarmOf(shift, WakeKind.wake);
    if (alarm != null) {
      return now.isBefore(alarm.ringsAt)
          ? _wakeLine(shift, WakeKind.wake, alarm.ringsAt)
          : null;
    }
    // Only for the night before, and not for a duty that starts at noon.
    if (!now.isBefore(shift.day.add(const Duration(hours: 5))) ||
        ready.isBefore(shift.day.add(const Duration(hours: 12)))) {
      return null;
    }
    this.alarm = WakeAlarm.keyOf(shift.day, WakeKind.wake);
    return (hint: DutyHint.noAlarm, text: '알람 없이 푹 자도 돼요', done: false);
  }

  /// Whether the way home from the last shift is behind them by [time].
  bool _isAtHomeBy(DateTime time) =>
      previous == null ||
      !previous!.end
          .add(Duration(minutes: (timing.commuteMinutes ?? 0) + 20))
          .isAfter(time);

  DutyNow _free() {
    final type = roster.typeOn(today);
    final ended = previous != null && previous!.day == today;
    final run = roster.offRun(today);
    final off = type != null && type.isOff;
    return _card(
      moment: DutyMoment.free,
      type: type,
      eyebrow: switch (type) {
        _ when off && roster.isRecovery(today) => '나이트 회복일 · 오후부터 내 시간',
        // 쓰옾 is what nurses call three days off in a row.
        _ when off && run.length >= 3 =>
          '${run.length == 3 ? '쓰옾' : '이어서 쉬는'} ${run.length}일 중 '
              '${run.index}일차',
        DutyType(kind: DutyKind.unknown) => '아직 모르는 글자예요',
        DutyType(kind: DutyKind.call, hasTimes: true) =>
          '${DutyWords.dateWithWeekday(today)} · 대기 ${DutyWords.hours(type)}',
        _ => _date(today),
      },
      title: switch (type) {
        null => '오늘은 비어 있어요',
        DutyType(kind: DutyKind.unknown) => '오늘은 ‘${type.letter}’',
        _ when ended && !off => '오늘 근무 끝',
        _ => '오늘은 ${type.name}',
      },
      detail: _nextWords == null ? '다음 근무 미정' : '다음 근무 $_nextWords',
      shortDetail: _nextWords ?? '다음 근무 미정',
      countdownLabel: next == null ? null : '다음 근무까지',
      countdownTo: next?.start,
      hints: [..._leavingHints(), ..._diaryHint()],
    );
  }
}
