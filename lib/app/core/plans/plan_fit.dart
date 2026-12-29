import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:flutter/foundation.dart';

/// What a [PlanNote] is about.
enum PlanNoteKind {
  /// It leaves everything else alone.
  fits,

  /// A duty of the same day.
  duty,

  /// The sleep after a night.
  sleep,

  /// Getting up early the day after.
  early,

  /// Something else of one's own.
  other,

  /// Nothing is known of the day, or it is over.
  unsure,
}

/// A line on how an appointment goes with the rest of one's days.
@immutable
class PlanNote {
  const PlanNote(this.kind, this.text, {this.isCareful = false});

  final PlanNoteKind kind;
  final String text;

  /// Whether one should look at it again before putting it down.
  final bool isCareful;

  @override
  bool operator ==(Object other) =>
      other is PlanNote &&
      other.kind == kind &&
      other.text == text &&
      other.isCareful == isCareful;

  @override
  int get hashCode => Object.hash(kind, text, isCareful);

  @override
  String toString() => '${isCareful ? '! ' : ''}${kind.name}: $text';
}

/// Where the hours of an appointment lie among somebody's duties.
@immutable
sealed class PlanPlace {
  const PlanPlace();
}

/// They work then.
class AtWork extends PlanPlace {
  const AtWork(this.shift);

  final DutyShift shift;
}

/// They sleep then, after a night.
class Asleep extends PlanPlace {
  const Asleep(this.until);

  final DateTime until;
}

/// They may be called in then.
class OnStandby extends PlanPlace {
  const OnStandby(this.type);

  final DutyType type;
}

/// It begins before the [shift] of the same day.
class BeforeWork extends PlanPlace {
  const BeforeWork(this.shift);

  final DutyShift shift;
}

/// It begins once the [shift] of the same day is over.
class AfterWork extends PlanPlace {
  const AfterWork(this.shift);

  final DutyShift shift;
}

/// The days of an appointment by what is on: the ones with a duty that is in
/// its way, those that may turn out to have one, and those nothing is known of.
typedef PlanDays = ({
  List<DateTime> taken,
  List<DateTime> odd,
  List<DateTime> open,
});

/// Something of one's own that is in the calendar already, by Korea's wall
/// clock.
typedef OtherPlan = ({String title, DateTime from, DateTime to, bool isAllDay});

/// A time that suits a day, by what it is.
typedef PlanTime = ({String label, int minute});

/// Holds appointments against somebody's duties, their sleep and what else
/// they have, and finds the hours that go with those.
class PlanFit {
  const PlanFit({
    required this.now,
    this.roster,
    this.timing = const DutyTiming(),
    this.offToo = _nobody,
    this.others = _nothing,
  });

  /// By Korea's wall clock.
  final DateTime now;

  /// Null for somebody who has no duties.
  final DutyRoster? roster;
  final DutyTiming timing;

  /// The friends who have all of a day off as well, as they are named.
  final List<String> Function(DateTime day) offToo;

  /// What else is in the calendar on a day. Null where that is not known, so
  /// that nobody is told a day is free that is not.
  final List<OtherPlan>? Function(DateTime day) others;

  static List<String> _nobody(DateTime day) => const [];
  static List<OtherPlan>? _nothing(DateTime day) => null;

  DateTime get today => AppUtils.calendarDay(now);

  /// What there is to say of [plan], the most important first.
  List<PlanNote> notesOn(Plan plan) {
    if (_passed(plan) case final note?) return [note];
    final roster = this.roster;
    return (roster == null
            ? [?_amongOthers(plan)]
            : plan.nights > 0
            ? _ofDays(plan, roster)
            : [
                _ofDay(plan, roster),
                ?_atTheSameTime(plan),
                ?_beforeEarlyDuty(plan, roster),
              ])
        .take(2)
        .toList();
  }

  /// Where [plan] lies among the duties, the most pressing one first. Null where
  /// only its day can tell: without hours, or a shift near it.
  PlanPlace? placeOf(Plan plan) {
    final roster = this.roster;
    if (roster == null || plan.isAllDay) return null;
    if (_workDuring(plan, roster) case final shift?) return AtWork(shift);
    if (_sleepDuring(plan, roster) case final until?) return Asleep(until);
    if (_standbyDuring(plan, roster) case final type?) return OnStandby(type);
    if (_shiftAfter(plan, roster) case final shift?) return BeforeWork(shift);
    if (roster.shiftOn(plan.day) case final shift?) return AfterWork(shift);
    return null;
  }

  /// What the days of [plan] hold, null without duties.
  PlanDays? daysOf(Plan plan) => switch (roster) {
    final roster? => _daysOf(plan, roster),
    null => null,
  };

  /// Until when they sleep on [day] after a night, null where there was none.
  DateTime? asleepOn(DateTime day) {
    final roster = this.roster;
    final night = roster?.shiftOn(DutyRoster.dayAfter(day, -1));
    return night != null && night.isNight
        ? timing.sleepAfter(night, next: roster!.shiftAfter(night.start)).to
        : null;
  }

  /// `김가나님도 쉬어요`, null where nobody else has all of [day] off.
  String? offTooOn(DateTime day) => switch (offToo(day)) {
    [] => null,
    final friends => '${_friends(friends)}도 쉬어요',
  };

  /// What else of one's own there is on the days of [plan], what is on at the
  /// same time first. Null where there is nothing, or nobody knows.
  PlanNote? otherOn(Plan plan) =>
      _atTheSameTime(plan) ??
      switch (_amongOthers(plan)) {
        final note? when note.kind == PlanNoteKind.other => note,
        _ => null,
      };

  /// Whether [plan] is at a time one works, sleeps or is on the way to work.
  bool collides(Plan plan) {
    final roster = this.roster;
    if (roster == null || plan.isAllDay) return false;
    return _workDuring(plan, roster) != null ||
        _sleepDuring(plan, roster) != null ||
        switch (_shiftAfter(plan, roster)) {
          final shift? when timing.knowsCommute => !plan.from.isBefore(
            timing.leaveFor(shift)!,
          ),
          _ => false,
        };
  }

  // One day ------------------------------------------------------------------

  PlanNote? _passed(Plan plan) {
    if (plan.lastDay.isBefore(today)) {
      return const PlanNote(PlanNoteKind.unsure, '지난 날이에요');
    }
    if (plan.isAllDay ? plan.day.isBefore(today) : plan.from.isBefore(now)) {
      return PlanNote(
        PlanNoteKind.unsure,
        plan.nights > 0 ? '이미 시작한 일정이에요' : '이미 지난 시간이에요',
      );
    }
    return null;
  }

  /// The duties of the day before, the day itself and the day after.
  static Iterable<DutyShift> _around(Plan plan, DutyRoster roster) => [
    for (var i = -1; i <= 1; i++)
      ?roster.shiftOn(DutyRoster.dayAfter(plan.day, i)),
  ];

  /// The shift that is on while [plan] is.
  static DutyShift? _workDuring(Plan plan, DutyRoster roster) {
    final Plan(:from, :to) = plan;
    return _around(plan, roster)
        .where(
          (shift) =>
              shift.isOnAt(from) ||
              to != null &&
                  from.isBefore(shift.start) &&
                  to.isAfter(shift.start),
        )
        .firstOrNull;
  }

  /// Until when one sleeps where [plan] is in the hours after a night.
  DateTime? _sleepDuring(Plan plan, DutyRoster roster) {
    for (final night in _around(plan, roster)) {
      if (!night.isNight || plan.from.isBefore(night.end)) continue;
      final until = _asleepUntil(night, roster);
      if (plan.from.isBefore(until)) return until;
    }
    return null;
  }

  DateTime _asleepUntil(DutyShift night, DutyRoster roster) =>
      timing.sleepAfter(night, next: roster.shiftAfter(night.start)).to;

  /// The shift of the same day that is still to come when [plan] begins.
  static DutyShift? _shiftAfter(Plan plan, DutyRoster roster) =>
      switch (roster.shiftOn(plan.day)) {
        final shift? when shift.start.isAfter(plan.from) => shift,
        _ => null,
      };

  PlanNote _ofDay(Plan plan, DutyRoster roster) {
    if (plan.isAllDay) {
      final until = asleepOn(plan.day);
      final type = roster.typeOn(plan.day);
      return until != null && !(type?.isShift ?? false)
          ? _asleep(until, isCareful: false)
          : _ofType(plan.day, roster);
    }
    return switch (placeOf(plan)) {
      AtWork(:final shift) => _meets(plan, shift),
      Asleep(:final until) => _asleep(until),
      OnStandby(:final type) => PlanNote(
        PlanNoteKind.duty,
        '${standbyOf(type)} 시간이에요 · 불려 나갈 수 있어요',
        isCareful: true,
      ),
      BeforeWork(:final shift) => _beforeWork(plan, shift),
      AfterWork(:final shift) => _afterWork(plan, shift),
      null => _ofType(plan.day, roster, isTold: true),
    };
  }

  static PlanNote _meets(Plan plan, DutyShift shift) {
    final work = workOf(shift.type);
    final meets = '$work${KoreanParticle.and(work)} 겹쳐요';
    final start = DutyWords.clockOf(shift.start);
    final end = DutyWords.clockOf(shift.end);
    return PlanNote(
      PlanNoteKind.duty,
      shift.day.isBefore(plan.day)
          ? '전날 $meets · $end에 끝나요'
          : shift.day.isAfter(plan.day)
          ? '다음 날 $meets · $start에 시작해요'
          : '$meets · $start–$end',
      isCareful: true,
    );
  }

  static PlanNote _asleep(DateTime until, {bool isCareful = true}) => PlanNote(
    PlanNoteKind.sleep,
    '나이트 마치고 ${DutyWords.clockOf(until)}까지 자는 날이에요',
    isCareful: isCareful,
  );

  /// What one has to leave in time for.
  PlanNote _beforeWork(Plan plan, DutyShift shift) {
    final leave = timing.leaveFor(shift);
    final limit = leave ?? shift.start;
    final isTraining = shift.type.kind == DutyKind.education;
    final name = shift.type.name;
    final then = leave == null
        ? '${DutyWords.clockOf(shift.start)}에 시작해요'
        : '${DutyWords.clockOf(leave)}에 출발해요';
    final room = limit.difference(plan.from).inMinutes;
    if (room <= 0 || (plan.to?.isAfter(limit) ?? false)) {
      return PlanNote(
        PlanNoteKind.duty,
        '$name ${isTraining ? '가는' : '출근'} 시간과 겹쳐요 · $then',
        isCareful: true,
      );
    }
    final work = isTraining ? name : '$name 출근';
    return plan.to == null && room < _enough
        ? PlanNote(
            PlanNoteKind.duty,
            '$work까지 ${DutyWords.length(room)} 있어요 · $then',
            isCareful: true,
          )
        : PlanNote(PlanNoteKind.fits, '$work 전이에요 · $then');
  }

  PlanNote _afterWork(Plan plan, DutyShift shift) {
    final since = plan.from.difference(shift.end).inMinutes;
    final onTime = since >= (timing.commuteMinutes ?? _usualWay);
    return PlanNote(
      onTime ? PlanNoteKind.fits : PlanNoteKind.duty,
      since == 0
          ? '${shift.type.name} 끝나자마자예요'
          : '${shift.type.name} 끝나고 ${DutyWords.length(since)} 뒤예요',
      isCareful: !onTime,
    );
  }

  /// What the duty of [day] says of all of it. [isTold] of what has hours: the
  /// calendar looks at it again once there is a roster.
  PlanNote _ofType(DateTime day, DutyRoster roster, {bool isTold = false}) {
    final type = roster.typeOn(day);
    if (type == null) {
      return PlanNote(
        PlanNoteKind.unsure,
        roster.hasMonth(day)
            ? '아직 근무를 적지 않은 날이에요'
            : [
                '${day.month}월 근무표가 아직 없어요',
                if (isTold) '나오면 겹치는지 알려드려요',
              ].join(' · '),
      );
    }
    final name = type.name;
    switch (type.kind) {
      case DutyKind.unknown:
        return PlanNote(
          PlanNoteKind.unsure,
          '‘${type.letter}’ 근무가 있는 날이에요 · 무슨 근무인지 아직 몰라요',
        );
      case DutyKind.call:
        final standby = standbyOf(type);
        return PlanNote(
          PlanNoteKind.duty,
          [
            '$standby${KoreanParticle.subject(standby)} 있는 날이에요',
            ?DutyWords.hours(type),
          ].join(' · '),
        );
      case DutyKind.off || DutyKind.leave when isPart(type):
        return PlanNote(
          PlanNoteKind.duty,
          '$name${KoreanParticle.isA(name)} · 일하는 시간과 겹치는지 봐 주세요',
        );
      case DutyKind.off || DutyKind.leave:
        return PlanNote(
          PlanNoteKind.fits,
          ['$name${KoreanParticle.isA(name)}', ?offTooOn(day)].join(' · '),
        );
      case _:
        final work = workOf(type);
        return PlanNote(
          PlanNoteKind.duty,
          '$work${KoreanParticle.subject(work)} 있는 날이에요 · '
          '${DutyWords.hours(type) ?? '시간은 적혀 있지 않아요'}',
        );
    }
  }

  /// The standby [plan] falls into, that of the day before as well.
  static DutyType? _standbyDuring(Plan plan, DutyRoster roster) {
    for (var i = -1; i <= 0; i++) {
      final day = DutyRoster.dayAfter(plan.day, i);
      final type = roster.typeOn(day);
      if (type == null || type.kind != DutyKind.call || !type.hasTimes) {
        continue;
      }
      if (DutyShift.timed(day, type).isOnAt(plan.from)) return type;
    }
    return null;
  }

  /// It ends late, and one gets up early the day after.
  PlanNote? _beforeEarlyDuty(Plan plan, DutyRoster roster) {
    final late = plan.lastDay.add(const Duration(hours: 22));
    final isLate =
        plan.nights > 0 ||
        !plan.isAllDay &&
            (plan.start! >= 20 * 60 ||
                !(plan.to ?? plan.from.add(const Duration(hours: 2))).isBefore(
                  late,
                ));
    if (!isLate) return null;
    final next = roster.shiftOn(DutyRoster.dayAfter(plan.lastDay));
    if (next == null) return null;
    final wake = timing.wakeFor(next);
    final name = next.type.name;
    if (wake != null) {
      return wake.hour >= 8 || wake.day != next.day.day
          ? null
          : PlanNote(
              PlanNoteKind.early,
              '다음 날 $name${KoreanParticle.being(name)} '
              '${DutyWords.clockOf(wake)}에 일어나요',
            );
    }
    return next.start.hour >= 9
        ? null
        : PlanNote(
            PlanNoteKind.early,
            '다음 날 $name${KoreanParticle.subject(name)} '
            '${DutyWords.clockOf(next.start)}에 시작해요',
          );
  }

  // Several days -------------------------------------------------------------

  static PlanDays _daysOf(Plan plan, DutyRoster roster) {
    final taken = <DateTime>[];
    final odd = <DateTime>[];
    final open = <DateTime>[];
    for (var i = 0; i <= plan.nights; i++) {
      final day = DutyRoster.dayAfter(plan.day, i);
      final type = roster.typeOn(day);
      final shift = roster.shiftOn(day);
      if (type == null) {
        open.add(day);
      } else if (type.isShift) {
        // What is over before one leaves, or begins once one is back.
        final before =
            shift != null && !plan.isAllDay && !shift.end.isAfter(plan.from);
        final after = switch (plan.to) {
          final to? => shift != null && !shift.start.isBefore(to),
          null => false,
        };
        if (!before && !after) taken.add(day);
      } else if (!type.isOff || isPart(type)) {
        odd.add(day);
      }
    }
    return (taken: taken, odd: odd, open: open);
  }

  List<PlanNote> _ofDays(Plan plan, DutyRoster roster) {
    final (:taken, :odd, :open) = _daysOf(plan, roster);
    String named(DateTime day) => '${day.day}일 ${roster.typeOn(day)!.name}';
    if (taken.isNotEmpty) {
      final last = workOf(roster.typeOn(taken.last)!);
      return [
        PlanNote(
          PlanNoteKind.duty,
          taken.length > 2
              ? '${taken.take(2).map(named).join(', ')} 등 '
                    '근무가 ${taken.length}일 있어요'
              : '${[if (taken.length > 1) named(taken.first), '${taken.last.day}일 $last'].join(', ')}${KoreanParticle.subject(last)} 있어요',
          isCareful: true,
        ),
        if (open.isNotEmpty) _open(open, roster),
      ];
    }
    if (open.isNotEmpty) return [_open(open, roster)];
    if (odd.isNotEmpty) {
      final first = named(odd.first);
      return [
        PlanNote(
          PlanNoteKind.duty,
          odd.length > 1
              ? '$first 등 ${odd.length}일은 불려 가거나 일할 수 있어요'
              : '$first${KoreanParticle.isA(first)}',
        ),
      ];
    }
    return [
      PlanNote(
        PlanNoteKind.fits,
        '${plan.nights == 1 ? '이틀' : '${plan.nights + 1}일'} 모두 쉬는 날이에요',
      ),
      ?switch (asleepOn(plan.day)) {
        final until? => _asleepFirst(plan, until),
        null => null,
      },
      ?_beforeEarlyDuty(plan, roster),
    ];
  }

  static PlanNote? _asleepFirst(Plan plan, DateTime until) =>
      !plan.isAllDay && !plan.from.isBefore(until)
      ? null
      : PlanNote(
          PlanNoteKind.sleep,
          '첫날은 나이트 마치고 ${DutyWords.clockOf(until)}까지 자요',
          isCareful: !plan.isAllDay,
        );

  static PlanNote _open(List<DateTime> days, DutyRoster roster) => PlanNote(
    PlanNoteKind.unsure,
    days.length == 1 ? '${days.single.day}일은 근무표가 아직 없어요' : '근무표가 아직 없는 날이 있어요',
  );

  // What else there is -------------------------------------------------------

  /// Something of one's own that is on while [plan] is.
  PlanNote? _atTheSameTime(Plan plan) {
    if (plan.isAllDay) return null;
    final met = [
      for (final other in others(plan.day) ?? const <OtherPlan>[])
        if (!other.isAllDay &&
            other.from.isBefore(plan.until) &&
            (other.to.isAfter(plan.from) || other.from == plan.from))
          other,
    ];
    if (met.isEmpty) return null;
    return PlanNote(
      PlanNoteKind.other,
      '같은 시간에 ${_quoted(met.first.title)} 있어요',
      isCareful: true,
    );
  }

  /// For somebody without duties: what else the days hold.
  PlanNote? _amongOthers(Plan plan) {
    if (_atTheSameTime(plan) case final note? when plan.nights == 0) {
      return note;
    }
    final found = <OtherPlan>[];
    for (var i = 0; i <= plan.nights; i++) {
      final onDay = others(DutyRoster.dayAfter(plan.day, i));
      if (onDay == null) return null;
      found.addAll(onDay.where((other) => !found.contains(other)));
    }
    final holiday = plan.nights == 0 ? KoreanHolidays.nameOf(plan.day) : null;
    if (found.isEmpty) {
      return PlanNote(
        PlanNoteKind.fits,
        holiday != null
            ? '$holiday${KoreanParticle.isA(holiday)} · 다른 일정이 없어요'
            : plan.nights > 0
            ? '그동안 다른 일정이 없어요'
            : '이날은 다른 일정이 없어요',
      );
    }
    return PlanNote(
      PlanNoteKind.other,
      [
        '${plan.nights > 0 ? '그동안' : '이날'} ${_quoted(found.first.title)} 있어요',
        if (found.length > 1) '모두 ${found.length}개',
      ].join(' · '),
    );
  }

  // Times --------------------------------------------------------------------

  static const _usual = <PlanTime>[
    (label: '오전', minute: 10 * 60),
    (label: '점심', minute: 12 * 60),
    (label: '오후', minute: 15 * 60),
    (label: '저녁', minute: 19 * 60),
  ];

  /// The hours that go with [day], the earliest first: after work, after the
  /// sleep that follows a night, and the usual ones that leave two hours.
  List<PlanTime> timesOn(DateTime day) {
    final roster = this.roster;
    final found = <PlanTime>[];
    if (roster != null) {
      if (roster.shiftOn(day) case final shift?
          when !shift.end.isAfter(day.add(const Duration(hours: 20)))) {
        final home = shift.end.add(
          Duration(minutes: (timing.commuteMinutes ?? _usualWay) + 20),
        );
        found.add((label: '퇴근 뒤', minute: _halfHourOf(home, day)));
      }
      if (asleepOn(day)?.add(const Duration(hours: 1)) case final up?) {
        found.add((label: '일어난 뒤', minute: _halfHourOf(up, day)));
      }
    }
    for (final time in _usual) {
      if (!found.any((other) => (other.minute - time.minute).abs() < _enough)) {
        found.add(time);
      }
    }
    return [
      for (final time in found)
        if (_isFree(day, time.minute)) time,
    ]..sort((a, b) => a.minute.compareTo(b.minute));
  }

  static int _halfHourOf(DateTime time, DateTime day) =>
      (time.difference(day).inMinutes / 30).ceil() * 30;

  /// Whether two hours from [minute] on are before one has to leave, or after
  /// one is done.
  bool _isFree(DateTime day, int minute) {
    if (minute >= 24 * 60) return false;
    final plan = Plan(
      title: '',
      day: day,
      start: minute,
      end: minute + _enough,
    );
    if (plan.from.isBefore(now)) return false;
    final roster = this.roster;
    if (roster == null) return true;
    if (collides(plan)) return false;
    final next = _shiftAfter(plan, roster);
    return next == null ||
        !plan.to!.isAfter(timing.leaveFor(next) ?? next.start);
  }

  // Words --------------------------------------------------------------------

  /// What meeting somebody takes at the least, in minutes.
  static const _enough = 120;

  /// The way home where nobody said how long it is.
  static const _usualWay = 30;

  /// A leave that takes only part of the day.
  static bool isPart(DutyType type) =>
      type.leaveQuarters > 0 && type.leaveQuarters < 4;

  /// `데이 근무`, `교육`, `주간근무`.
  static String workOf(DutyType type) =>
      type.kind == DutyKind.education || type.name.endsWith('근무')
      ? type.name
      : '${type.name} 근무';

  /// `콜 대기`.
  static String standbyOf(DutyType type) =>
      type.name.contains('대기') ? type.name : '${type.name} 대기';

  /// `김가나님`, `김가나님과 이다라님`, `김가나님 외 2명`.
  static String _friends(List<String> names) => switch (names) {
    [final one] => '$one님',
    [final one, final two] => '$one님과 $two님',
    _ => '${names.first}님 외 ${names.length - 1}명',
  };

  static const _longestTitle = 14;

  /// `‘치과’가`: a [title] with the particle that makes it the subject.
  static String _quoted(String title) {
    final letters = title.trim().runes;
    final short = letters.length > _longestTitle
        ? '${String.fromCharCodes(letters.take(_longestTitle)).trimRight()}…'
        : title.trim();
    return short.isEmpty
        ? '다른 일정이'
        : '‘$short’${KoreanParticle.subject(short)}';
  }
}
