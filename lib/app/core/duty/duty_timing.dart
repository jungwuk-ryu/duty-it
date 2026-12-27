import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:flutter/foundation.dart';

/// The time a person needs around a shift, in minutes.
@immutable
class DutyTiming {
  const DutyTiming({
    this.commuteMinutes,
    this.prepareMinutes = 60,
    this.earlyMinutes = 0,
    this.afterNightMinutes = 420,
  });

  factory DutyTiming.fromValue(Map<String, dynamic> value) {
    int? minutes(String name) => value[name] is int ? value[name] as int : null;
    return DutyTiming(
      commuteMinutes: minutes('commuteMinutes'),
      prepareMinutes: minutes('prepareMinutes') ?? 60,
      earlyMinutes: minutes('earlyMinutes') ?? 0,
      afterNightMinutes: minutes('afterNightMinutes') ?? 420,
    );
  }

  /// From home to the hospital. Null until the person says how long it takes:
  /// a guess would give them a wrong time to leave.
  final int? commuteMinutes;

  /// Washing, eating and getting out of the house.
  final int prepareMinutes;

  /// How long before the shift they want to be there.
  final int earlyMinutes;

  /// How long after a night ends the day's sleep does.
  final int afterNightMinutes;

  bool get knowsCommute => commuteMinutes != null;

  /// When to leave home for [shift], null while the way there is unknown.
  DateTime? leaveFor(DutyShift shift) => commuteMinutes == null
      ? null
      : shift.start.subtract(Duration(minutes: commuteMinutes! + earlyMinutes));

  /// When to get up for [shift], from the time to leave.
  DateTime? wakeFor(DutyShift shift) =>
      leaveFor(shift)?.subtract(Duration(minutes: prepareMinutes));

  /// The sleep after a night: from an hour after it ends.
  ({DateTime from, DateTime to}) sleepAfter(DutyShift night) => (
    from: night.end.add(const Duration(minutes: 60)),
    to: night.end.add(Duration(minutes: afterNightMinutes)),
  );

  /// A nap of an hour and a half before the first night, up well before it is
  /// time to get ready.
  ({DateTime from, DateTime to})? napBefore(DutyShift night) {
    final wake = wakeFor(night)?.subtract(const Duration(minutes: 110));
    if (wake == null) return null;
    return (from: wake.subtract(const Duration(minutes: 90)), to: wake);
  }

  @override
  bool operator ==(Object other) =>
      other is DutyTiming &&
      other.commuteMinutes == commuteMinutes &&
      other.prepareMinutes == prepareMinutes &&
      other.earlyMinutes == earlyMinutes &&
      other.afterNightMinutes == afterNightMinutes;

  @override
  int get hashCode => Object.hash(
    commuteMinutes,
    prepareMinutes,
    earlyMinutes,
    afterNightMinutes,
  );
}
