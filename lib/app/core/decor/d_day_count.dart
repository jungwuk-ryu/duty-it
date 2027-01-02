import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/foundation.dart';

/// What one of the days until then holds.
enum DDayStepKind {
  /// A shift that is over already, today's.
  worked,
  work,
  standby,
  off,

  /// Nothing is in the roster for it yet.
  unknown,

  /// Something to send in by the end of it.
  deadline,
  nothing,
}

typedef DDayStep = ({DDayStepKind kind, DutyKind? duty});

/// How far it is to a day: less in days than in how often one goes to work
/// until then.
@immutable
class DDayCount {
  const DDayCount._({
    required this.date,
    required this.steps,
    required this.hasRoster,
    required this.deadlines,
  });

  /// Counts the shifts until [dDay] that are not over by [now].
  factory DDayCount.onRoster(
    DDay dDay, {
    required DateTime now,
    required DutyRoster roster,
  }) => DDayCount._(
    date: dDay.date,
    hasRoster: true,
    deadlines: 0,
    steps: [
      for (final day in _daysUntil(dDay.date, now))
        switch (roster.typeOn(day)) {
          null || DutyType(kind: DutyKind.unknown) => (
            kind: DDayStepKind.unknown,
            duty: null,
          ),
          final type when type.isShift => (
            kind: roster.shiftOn(day)?.end.isAfter(now) ?? true
                ? DDayStepKind.work
                : DDayStepKind.worked,
            duty: type.kind,
          ),
          DutyType(kind: DutyKind.call) => (
            kind: DDayStepKind.standby,
            duty: DutyKind.call,
          ),
          final type => (kind: DDayStepKind.off, duty: type.kind),
        },
    ],
  );

  /// Counts the days, and what is to be sent in before then. Not on the way to
  /// a day far off: nobody knows yet what there will be.
  factory DDayCount.onPlans(
    DDay dDay, {
    required DateTime now,
    required int Function(DateTime day) deadlinesOn,
  }) {
    final days = _daysUntil(dDay.date, now);
    final counts = [
      for (final day in days) days.length > mostSteps ? 0 : deadlinesOn(day),
    ];
    return DDayCount._(
      date: dDay.date,
      hasRoster: false,
      deadlines: counts.fold(0, (sum, count) => sum + count),
      steps: [
        for (final count in counts)
          (
            kind: count > 0 ? DDayStepKind.deadline : DDayStepKind.nothing,
            duty: null,
          ),
      ],
    );
  }

  /// From today on, without the day itself.
  static Iterable<DateTime> _daysUntil(DateTime date, DateTime now) {
    final today = AppUtils.calendarDay(now);
    final days = date.difference(today).inDays;
    return Iterable.generate(
      days < 0 ? 0 : days,
      (index) => DutyRoster.dayAfter(today, index),
    );
  }

  final DateTime date;

  /// One for each day until then, from today on.
  final List<DDayStep> steps;
  final bool hasRoster;
  final int deadlines;

  int get days => steps.length;

  int _count(DDayStepKind kind) =>
      steps.where((step) => step.kind == kind).length;

  /// So many are told apart at a glance.
  static const mostSteps = 35;

  bool get showsSteps => steps.isNotEmpty && days <= mostSteps;

  /// Said after its name: '까지 근무 7번'. Empty on the day itself.
  String get headline {
    if (days == 0) return '';
    if (!hasRoster || _count(DDayStepKind.unknown) > 0) return '까지 $days일';
    final work = _count(DDayStepKind.work);
    if (work > 0) return '까지 근무 $work번';
    final standby = _count(DDayStepKind.standby);
    return standby > 0 ? '까지 대기 $standby번' : '까지 계속 쉬어요';
  }

  /// What there is to do until then, by itself: '근무 7번'. Empty while nobody
  /// knows, and on the day itself.
  String get duties {
    if (days == 0 || !hasRoster) return '';
    final work = _count(DDayStepKind.work);
    if (_count(DDayStepKind.unknown) > 0) {
      return work > 0 ? '정해진 근무 $work번' : '';
    }
    if (work > 0) return '근무 $work번';
    final standby = _count(DDayStepKind.standby);
    return standby > 0 ? '대기 $standby번' : '남은 근무 없음';
  }

  /// What else there is to know, beside it.
  String get note {
    if (days == 0) return '오늘이에요';
    final work = _count(DDayStepKind.work);
    if (!hasRoster) {
      return deadlines > 0
          ? '그 전에 마감 $deadlines개'
          : '${date.month}월 ${date.day}일';
    }
    if (_count(DDayStepKind.unknown) > 0) {
      return work > 0 ? '정해진 근무 $work번' : '근무표를 넣으면 근무도 계산';
    }
    final standby = _count(DDayStepKind.standby);
    return [
      days == 1 ? '내일' : '$days일 뒤',
      if (work > 0 && standby > 0) '대기 $standby번',
    ].join(' · ');
  }

  /// Without its name: '근무 7번 · 10일 뒤'.
  String get summary =>
      days == 0 ? note : '${headline.replaceFirst('까지 ', '')} · $note';
}
