import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/wake/hard_morning.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter/foundation.dart';

/// What an alarm gets one up for.
enum WakeKind {
  /// To go to work.
  wake('WAKE'),

  /// From the nap before the first night.
  nap('NAP'),

  /// After the sleep that follows a night.
  afterNight('AFTER_NIGHT');

  const WakeKind(this.code);

  /// How the server writes it.
  final String code;

  static WakeKind? fromCode(Object? code) =>
      values.where((kind) => kind.code == code).firstOrNull;
}

/// One time to get up, with what it is for. All times are Korea's wall clock
/// kept in UTC fields, as those of the shift are.
@immutable
class WakeAlarm {
  const WakeAlarm({
    required this.shift,
    required this.kind,
    required this.ringsAt,
    required this.checksAt,
    this.leavesAt,
    this.hard,
    this.mission,
    this.backups = const [],
    this.isSkipped = false,
  });

  final DutyShift shift;
  final WakeKind kind;
  final DateTime ringsAt;

  /// When to look once more whether the phone is going to ring: before they go
  /// to sleep.
  final DateTime checksAt;

  /// When to leave for [shift], null while the way there is unknown.
  final DateTime? leavesAt;

  /// Why this one is easily slept through, null where it is not.
  final HardMorning? hard;

  /// What has to be done to turn it off, null where a tap does. Never
  /// [WakeMission.mix]: that has been drawn already.
  final WakeMission? mission;

  /// How many minutes later the phone rings again, should nobody turn it off.
  final List<int> backups;

  /// Turned off just this once.
  final bool isSkipped;

  /// The day the duty starts on, whenever the alarm rings.
  DateTime get day => shift.day;

  /// The same for one alarm wherever its time moves to.
  String get key => keyOf(day, kind);

  static String keyOf(DateTime day, WakeKind kind) =>
      '${AppUtils.formatIsoDate(day)}:${kind.code}';

  /// `데이 기상`.
  String get label => switch (kind) {
    WakeKind.wake => '${shift.type.name} 기상',
    WakeKind.nap => '낮잠 기상',
    WakeKind.afterNight => '나이트 뒤 기상',
  };

  @override
  bool operator ==(Object other) =>
      other is WakeAlarm &&
      other.key == key &&
      other.ringsAt == ringsAt &&
      other.checksAt == checksAt &&
      other.leavesAt == leavesAt &&
      other.shift.start == shift.start &&
      other.shift.end == shift.end &&
      other.shift.type == shift.type &&
      other.hard == hard &&
      other.mission == mission &&
      listEquals(other.backups, backups) &&
      other.isSkipped == isSkipped;

  @override
  int get hashCode => Object.hash(key, ringsAt, mission, isSkipped);
}

/// The alarms a roster comes to: by day back from the start of the duty, in
/// the evening at one and the same time, and around a night for the nap before
/// it and the sleep after it.
class WakePlan {
  WakePlan._(this.alarms);

  /// Those of the duties that start on [from] or later and before [to].
  ///
  /// [missions] are the ones this phone is able to give. One it is not, is
  /// passed over for the first of them.
  factory WakePlan.of(
    DutyRoster roster, {
    required DutyTiming timing,
    required WakeSettings settings,
    required DateTime from,
    required DateTime to,
    Map<DateTime, WakeDay> days = const {},
    List<WakeMission> missions = const [WakeMission.duty],
  }) {
    final alarms = <WakeAlarm>[];
    final shifts = roster.shifts;
    for (final (index, shift) in shifts.indexed) {
      if (shift.day.isBefore(from) || !shift.day.isBefore(to)) continue;
      if (!settings.ringsFor(shift.type.kind)) continue;
      final before = index == 0 ? null : shifts[index - 1];
      final next = shifts.elementAtOrNull(index + 1);
      final skips = days[shift.day] ?? WakeDay.none;
      final leave = timing.leaveFor(shift);
      void add(WakeKind kind, DateTime? at, {required bool isSkipped}) {
        if (at == null || _isAtWork(at, roster)) return;
        final hard = kind == WakeKind.wake
            ? HardMorning.of(shift, roster)
            : null;
        alarms.add(
          WakeAlarm(
            shift: shift,
            kind: kind,
            ringsAt: at,
            checksAt: switch (kind) {
              WakeKind.wake => _eveningBefore(at, before),
              WakeKind.nap => at.subtract(const Duration(hours: 2)),
              WakeKind.afterNight => shift.end,
            },
            leavesAt: leave,
            hard: hard,
            mission: kind == WakeKind.wake
                ? _missionFor(shift, hard, settings, missions, skips)
                : null,
            backups: settings.backups,
            isSkipped: isSkipped,
          ),
        );
      }

      switch (shift.type.kind) {
        case DutyKind.night:
          if (settings.ringsFromNap &&
              !roster.isNight(DutyRoster.dayAfter(shift.day, -1))) {
            add(
              WakeKind.nap,
              timing.napBefore(shift)?.to,
              isSkipped: skips.skipsNap,
            );
          }
          final sleep = timing.sleepAfter(shift, next: next);
          if (settings.ringsAfterNight &&
              sleep.from.isBefore(sleep.to) &&
              !_getsUpBy(sleep.to, shift, next, timing, settings)) {
            add(
              WakeKind.afterNight,
              sleep.to,
              isSkipped: skips.skipsAfterNight,
            );
          }
        case DutyKind.evening:
          add(
            WakeKind.wake,
            _eveningWake(shift, roster, timing, settings),
            isSkipped: skips.skipsWake,
          );
        case _:
          add(WakeKind.wake, timing.wakeFor(shift), isSkipped: skips.skipsWake);
      }
    }
    alarms.sort((a, b) => a.ringsAt.compareTo(b.ringsAt));
    return WakePlan._(alarms);
  }

  static final empty = WakePlan._(const []);

  /// In the order they ring, those turned off this once among them.
  final List<WakeAlarm> alarms;

  /// The next to ring after [now], or null.
  WakeAlarm? after(DateTime now) => alarms
      .where((alarm) => !alarm.isSkipped && alarm.ringsAt.isAfter(now))
      .firstOrNull;

  /// The next early duty after [now] to get up for: one of the hard mornings,
  /// or else any there is.
  WakeAlarm? nextMorning(DateTime now) {
    final ahead = alarms.where(
      (alarm) =>
          alarm.kind == WakeKind.wake &&
          !alarm.isSkipped &&
          alarm.ringsAt.isAfter(now) &&
          HardMorning.isEarly(alarm.shift),
    );
    return ahead
            .where((alarm) => alarm.mission != null || alarm.hard != null)
            .firstOrNull ??
        ahead.firstOrNull;
  }

  /// Those of the duty on [day].
  Iterable<WakeAlarm> on(DateTime day) =>
      alarms.where((alarm) => alarm.day == day);

  /// Nine in the evening, or sooner where the night is short. Who is at work
  /// then looks at the phone when the shift [before] is over.
  static DateTime _eveningBefore(DateTime ring, DutyShift? before) {
    final nine = AppUtils.calendarDay(ring).subtract(const Duration(hours: 3));
    final sooner = ring.subtract(const Duration(hours: 8));
    final evening = sooner.isBefore(nine) ? sooner : nine;
    final home = before?.end;
    return home != null && home.isAfter(evening) && home.isBefore(ring)
        ? home
        : evening;
  }

  /// Nobody sleeps through the middle of a shift.
  static bool _isAtWork(DateTime at, DutyRoster roster) => roster.work.any(
    (work) => work.start.isBefore(at) && at.isBefore(work.end),
  );

  /// The same time every evening shift, but never so late that there is no
  /// time to get ready. Who came home from a night this morning sleeps on:
  /// the alarm after the night gets them up.
  static DateTime? _eveningWake(
    DutyShift shift,
    DutyRoster roster,
    DutyTiming timing,
    WakeSettings settings,
  ) {
    if (settings.ringsAfterNight &&
        roster.isNight(DutyRoster.dayAfter(shift.day, -1))) {
      return null;
    }
    final usual = shift.day.add(Duration(minutes: settings.eveningWakeMinute));
    final latest = timing.wakeFor(shift) ?? shift.start;
    return latest.isBefore(usual) ? latest : usual;
  }

  /// Whether the alarm for what comes after [night], such as education that
  /// afternoon, has them up by [time] as it is.
  static bool _getsUpBy(
    DateTime time,
    DutyShift night,
    DutyShift? next,
    DutyTiming timing,
    WakeSettings settings,
  ) {
    if (next == null ||
        next.type.kind == DutyKind.evening ||
        !settings.ringsFor(next.type.kind)) {
      return false;
    }
    final up = timing.wakeFor(next);
    return up != null && up.isAfter(night.end) && !up.isAfter(time);
  }

  /// Whether getting up for [shift] takes a mission as long as nobody says
  /// otherwise for that very day.
  static bool takesMission(
    DutyShift shift,
    HardMorning? hard,
    MissionDays days,
  ) => switch (days) {
    MissionDays.hard => hard != null,
    MissionDays.early => HardMorning.isEarly(shift),
    MissionDays.never => false,
  };

  static WakeMission? _missionFor(
    DutyShift shift,
    HardMorning? hard,
    WakeSettings settings,
    List<WakeMission> missions,
    WakeDay day,
  ) {
    final isDue =
        day.usesMission ?? takesMission(shift, hard, settings.missionDays);
    if (!isDue || missions.isEmpty) return null;
    if (settings.mission == WakeMission.mix) {
      // Told by the date, so that it is the same one however often the alarms
      // are worked out.
      return missions[(shift.day.day * 3 + shift.day.month - 1) %
          missions.length];
    }
    return missions.contains(settings.mission)
        ? settings.mission
        : missions.first;
  }
}
