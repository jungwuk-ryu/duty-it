import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_fit.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:flutter/foundation.dart';

/// What somebody's duties leave of an event.
enum EventFitKind {
  /// None of them is in its way.
  free,

  /// One of them is close to it, or nobody knows at what time it is.
  near,

  /// They work, sleep or are on the way to work then.
  clash,

  /// They want the day off, and do not know yet whether they get it.
  wished,

  /// Nothing is known of the day.
  open,
}

/// How an event goes with somebody's duties, for a list to tell in a line and
/// for its page to tell in full.
@immutable
class EventFit {
  const EventFit(
    this.kind,
    this.title, {
    required this.plan,
    this.brief,
    this.notes = const [],
  });

  final EventFitKind kind;

  /// `오프라 갈 수 있어요`, `데이 근무와 겹쳐요`.
  final String title;

  /// The same where there is less room, if there is a shorter way to say it.
  final String? brief;

  /// What else to know, the most important first.
  final List<String> notes;

  /// When it is, as far as it says so.
  final Plan plan;

  /// Longer than a week, it is something one goes to now and then: no duty is
  /// in the way of all of it.
  static const mostNights = 6;

  /// Hardly anything of a day takes longer, where nobody said how long it is.
  static const _longest = Duration(hours: 8);

  /// The days and hours of [event], null for one that has none, or runs on for
  /// longer than a week.
  static Plan? planOf(Event event) {
    final start = event.startAt?.seoulWallTime;
    if (start == null) return null;
    final end = switch (event.endAt?.seoulWallTime) {
      final end? when end.isAfter(start) => end,
      _ => null,
    };
    final day = AppUtils.calendarDay(start);
    // Midnight stands for no time at all, unless the other end shows it is one.
    final hasHours =
        !isDateOnly(start) ||
        end != null && !isDateOnly(end) && AppUtils.isSameDay(start, end);
    final isOneNight =
        hasHours && end != null && end.difference(start) <= Plan.oneNight;
    final last = end == null || isOneNight ? day : AppUtils.calendarDay(end);
    final nights = last.difference(day).inDays;
    if (nights > mostNights) return null;
    final saysEnd =
        hasHours &&
        end != null &&
        (!isDateOnly(end) || isOneNight && end.hour == 0);
    return Plan(
      title: event.title,
      day: day,
      nights: nights,
      start: hasHours ? start.difference(day).inMinutes : null,
      end: saysEnd ? end.difference(last).inMinutes : null,
    );
  }

  /// What [fit] knows of the days of [event]: the duties and, where there are
  /// none, one's own appointments. Null where there is nothing to say, as for
  /// an event without a date or one that has begun.
  static EventFit? of(Event event, PlanFit fit) => switch (planOf(event)) {
    final plan? => ofPlan(plan, fit, isOnline: isOnline(event)),
    null => null,
  };

  /// The same for anything else one goes to.
  static EventFit? ofPlan(Plan plan, PlanFit fit, {bool isOnline = false}) {
    final hasBegun = plan.isAllDay
        ? plan.day.isBefore(fit.today)
        : plan.from.isBefore(fit.now);
    if (hasBegun) return null;
    return switch (fit.roster) {
      final roster? => _Reader(fit, roster, plan, isOnline: isOnline).read(),
      null => _amongOthers(plan, fit),
    };
  }

  /// Whether nobody has to go anywhere for [event].
  static bool isOnline(Event event) =>
      event.eventTypeCode == EventType.WEBINAR.name;

  static EventFit? _amongOthers(Plan plan, PlanFit fit) =>
      switch (fit.notesOn(plan)) {
        [final note, ...] => EventFit(
          note.isCareful
              ? EventFitKind.clash
              : note.kind == PlanNoteKind.fits
              ? EventFitKind.free
              : EventFitKind.near,
          note.text,
          plan: plan,
        ),
        _ => null,
      };

  @override
  String toString() =>
      '${kind.name}: ${[title, ...notes].join(' / ')}'
      '${brief == null ? '' : ' ($brief)'}';
}

class _Reader {
  const _Reader(this.fit, this.roster, this.plan, {required this.isOnline});

  final PlanFit fit;
  final DutyRoster roster;
  final Plan plan;
  final bool isOnline;

  /// As much as it takes to get from work to somewhere else, or the other way
  /// round, without a rush. Online there is only the way home.
  Duration get _room => Duration(hours: isOnline ? 1 : 2);

  String get _canGo => isOnline ? '들을 수 있어요' : '갈 수 있어요';

  String? get _mindTheWay => isOnline ? null : '가는 시간을 봐 주세요';

  EventFit _say(
    EventFitKind kind,
    String title, {
    String? brief,
    List<String?> notes = const [],
  }) => EventFit(
    kind,
    title,
    brief: brief,
    notes: [...notes.nonNulls],
    plan: plan,
  );

  EventFit read() {
    final verdict = plan.nights > 0 ? _onDays() : _onOneDay();
    final other = fit.otherOn(plan);
    if (other == null) return verdict;
    return verdict.kind == EventFitKind.free && other.isCareful
        ? _say(EventFitKind.clash, other.text, notes: ['근무와는 겹치지 않아요'])
        : _say(
            verdict.kind,
            verdict.title,
            brief: verdict.brief,
            notes: [...verdict.notes, other.text],
          );
  }

  EventFit _onOneDay() => switch (fit.placeOf(plan)) {
    AtWork(:final shift) => _atWork(shift),
    Asleep(:final until) => _say(
      EventFitKind.clash,
      '나이트 마치고 자는 시간이에요',
      brief: '나이트 뒤 자는 시간이에요',
      notes: ['${DutyWords.clockOf(until)}까지 자는 날이에요'],
    ),
    OnStandby(:final type) => _say(
      EventFitKind.clash,
      '${PlanFit.standbyOf(type)} 시간이에요',
      notes: ['불려 나갈 수 있어요'],
    ),
    BeforeWork(:final shift) => _beforeWork(shift),
    AfterWork(:final shift) => _throughTheNight() ?? _afterWork(shift),
    null => _throughTheNight() ?? _onDay(),
  };

  // Beside a shift -----------------------------------------------------------

  static String _noun(DutyShift shift) =>
      shift.type.kind == DutyKind.education ? '교육' : '근무';

  static String _startsAt(DutyShift shift) {
    final noun = _noun(shift);
    return '$noun${KoreanParticle.topic(noun)} '
        '${DutyWords.clockOf(shift.start)}부터예요';
  }

  static String _endsAt(DutyShift shift) {
    final noun = _noun(shift);
    return '$noun${KoreanParticle.subject(noun)} '
        '${DutyWords.clockOf(shift.end)}에 끝나요';
  }

  EventFit _atWork(DutyShift shift) {
    final work = PlanFit.workOf(shift.type);
    final (day, hours) = shift.day.isBefore(plan.day)
        ? ('전날 ', _endsAt(shift))
        : shift.day.isAfter(plan.day)
        ? ('다음 날 ', _startsAt(shift))
        : (
            '',
            '${_noun(shift)} ${DutyWords.clockOf(shift.start)}'
                '–${DutyWords.clockOf(shift.end)}',
          );
    return _say(
      EventFitKind.clash,
      '$day$work${KoreanParticle.and(work)} 겹쳐요',
      notes: [hours],
    );
  }

  EventFit _beforeWork(DutyShift shift) {
    final name = shift.type.name;
    final end = plan.to;
    final leave = isOnline ? null : fit.timing.leaveFor(shift);
    if (leave != null &&
        (!leave.isAfter(plan.from) || (end?.isAfter(leave) ?? false))) {
      final isTraining = shift.type.kind == DutyKind.education;
      return _say(
        EventFitKind.clash,
        '$name ${isTraining ? '가는' : '출근'} 시간과 겹쳐요',
        notes: ['${DutyWords.clockOf(leave)}에 출발해요'],
      );
    }
    if (end == null) {
      return shift.start.difference(plan.from) < EventFit._longest
          ? _say(
              EventFitKind.near,
              '$name 전에 시작해요',
              notes: [_startsAt(shift), '언제 끝나는지는 적혀 있지 않아요'],
            )
          : _roomBefore(shift);
    }
    final gap = shift.start.difference(end);
    return gap < _room
        ? _endsBefore(shift, gap, notes: [_startsAt(shift), _mindTheWay])
        : _roomBefore(shift);
  }

  EventFit _roomBefore(DutyShift shift) => _say(
    EventFitKind.free,
    '${shift.type.name} 전에 $_canGo',
    notes: [_startsAt(shift)],
  );

  EventFit _endsBefore(
    DutyShift shift,
    Duration gap, {
    required List<String?> notes,
  }) {
    final name = shift.day == plan.day
        ? shift.type.name
        : '다음 날 ${shift.type.name}';
    return _say(
      EventFitKind.near,
      gap == Duration.zero
          ? '끝나자마자 $name${KoreanParticle.isA(name)}'
          : '$name ${DutyWords.length(gap.inMinutes)} 전에 끝나요',
      notes: notes,
    );
  }

  /// Where it goes on past midnight and leaves no night's sleep before the
  /// shift of the day after.
  EventFit? _throughTheNight() {
    final end = plan.to;
    final tomorrow = DutyRoster.dayAfter(plan.day);
    if (end == null || !end.isAfter(tomorrow)) return null;
    final next = roster.shiftOn(tomorrow);
    if (next == null) return null;
    final gap = next.start.difference(end);
    return gap < EventFit._longest
        ? _endsBefore(next, gap, notes: [_startsAt(next)])
        : null;
  }

  EventFit _afterWork(DutyShift shift) {
    final name = shift.type.name;
    final gap = plan.from.difference(shift.end);
    return gap >= _room
        ? _say(
            EventFitKind.free,
            '$name 끝나고 $_canGo',
            notes: [_endsAt(shift), ..._besides],
          )
        : _say(
            EventFitKind.near,
            gap == Duration.zero
                ? '$name 끝나자마자예요'
                : '$name 끝나고 ${DutyWords.length(gap.inMinutes)} 뒤예요',
            notes: [_endsAt(shift), _mindTheWay],
          );
  }

  // The day itself -----------------------------------------------------------

  /// The sleep the first day may begin with, and an early start the day after.
  Iterable<String> get _besides => fit
      .notesOn(plan)
      .skip(1)
      .where((note) => note.kind != PlanNoteKind.other)
      .map((note) => note.text);

  EventFit _onDay() {
    final day = plan.day;
    final type = roster.typeOn(day);
    if (type == null) return _open([day]);
    final name = type.name;
    final hours = DutyWords.hours(type);
    final isUnclear = plan.isAllDay ? '행사 시간은 적혀 있지 않아요' : null;
    switch (type.kind) {
      case DutyKind.unknown:
        return _say(
          EventFitKind.near,
          '‘${type.letter}’ 근무가 있는 날이에요',
          brief: '‘${type.letter}’ 근무 날이에요',
          notes: ['무슨 근무인지 아직 몰라요'],
        );
      case DutyKind.call:
        final standby = PlanFit.standbyOf(type);
        return _say(
          EventFitKind.near,
          '$standby${KoreanParticle.subject(standby)} 있는 날이에요',
          brief: '$standby 날이에요',
          notes: [hours, isUnclear],
        );
      case DutyKind.off || DutyKind.leave when PlanFit.isPart(type):
        return _say(
          EventFitKind.near,
          '$name${KoreanParticle.object(name)} 쓰는 날이에요',
          brief: '$name 쓰는 날이에요',
          notes: ['일하는 시간과 겹치는지 봐 주세요'],
        );
      case DutyKind.off || DutyKind.leave:
        final asleep = switch (fit.asleepOn(day)) {
          final until? => '${DutyWords.clockOf(until)}까지 자는 날이에요',
          null => null,
        };
        return asleep != null && plan.isAllDay
            ? _say(
                EventFitKind.near,
                '나이트 마치고 쉬는 날이에요',
                notes: [asleep, isUnclear],
              )
            : _say(
                EventFitKind.free,
                '$name${KoreanParticle.being(name)} $_canGo',
                brief: '$name · $_canGo',
                notes: [
                  fit.offTooOn(day),
                  ..._besides,
                  if (asleep != null) '나이트 마치고 $asleep',
                ],
              );
      case _:
        final work = PlanFit.workOf(type);
        return _say(
          EventFitKind.near,
          '$work${KoreanParticle.subject(work)} 있는 날이에요',
          brief: '$work 날이에요',
          notes: [hours, isUnclear],
        );
    }
  }

  /// Nobody knows yet what they do on [days].
  EventFit _open(List<DateTime> days) {
    if (days.every(roster.wishes.contains)) {
      return _say(
        EventFitKind.wished,
        days.length > 1
            ? '${_all(days.length)} 모두 희망 오프로 표시했어요'
            : '희망 오프로 표시한 날이에요',
        brief: '희망 오프 표시한 날',
        notes: ['오프가 되면 $_canGo'],
      );
    }
    return _say(
      EventFitKind.open,
      days.every(roster.hasMonth)
          ? '아직 근무를 적지 않은 날이에요'
          : '${days.last.month}월 근무표가 아직 없어요',
    );
  }

  // Several days -------------------------------------------------------------

  static String _all(int days) => days == 2 ? '이틀' : '$days일';

  static String _some(int days) => days == 1 ? '하루' : '$days일';

  EventFit _onDays() {
    final (:taken, :odd, :open) = fit.daysOf(plan)!;
    final count = plan.nights + 1;
    final all = _all(count);
    String named(DateTime day) => '${day.day}일 ${roster.typeOn(day)!.name}';
    final unknown = _some(open.length);
    final stillOpen = '$unknown${KoreanParticle.topic(unknown)} 근무표가 아직 없어요';
    if (taken.isNotEmpty) {
      final some = _some(taken.length);
      return _say(
        EventFitKind.clash,
        taken.length == count
            ? '$all 모두 근무예요'
            : '$all 중 $some${KoreanParticle.subject(some)} 근무예요',
        notes: [
          if (taken.length < count) taken.map(named).join(', '),
          if (open.isNotEmpty) stillOpen,
        ],
      );
    }
    if (open.length == count) {
      return _open([
        for (var i = 0; i < count; i++) DutyRoster.dayAfter(plan.day, i),
      ]);
    }
    if (open.isNotEmpty) {
      return _say(
        EventFitKind.near,
        '$all 중 $stillOpen',
        brief: '$all 중 $unknown${KoreanParticle.topic(unknown)} 몰라요',
        notes: [if (odd.isEmpty) '나머지는 쉬는 날이에요'],
      );
    }
    if (odd.isNotEmpty) {
      final names = odd.map(named).take(2).join(', ');
      return _say(
        EventFitKind.near,
        '$names${odd.length > 2 ? ' 등이' : KoreanParticle.subject(names)} '
        '있어요',
        notes: ['불려 가거나 일할 수 있어요'],
      );
    }
    final until = fit.asleepOn(plan.day);
    return _say(
      // The first of the days may begin with the sleep after a night.
      until != null && plan.from.isBefore(until)
          ? EventFitKind.near
          : EventFitKind.free,
      '$all 모두 쉬는 날이에요',
      notes: [..._besides],
    );
  }
}
