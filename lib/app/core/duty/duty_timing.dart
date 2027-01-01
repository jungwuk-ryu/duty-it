import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter/foundation.dart';

/// The time a person needs around a shift, in minutes.
@immutable
class DutyTiming {
  const DutyTiming({
    this.commuteMinutes,
    this.prepareMinutes = 60,
    this.earlyMinutes = 0,
    this.afterNightMinutes = 420,
    this.dayAdjustMinutes = 0,
    this.nightAdjustMinutes = 0,
    this.educationAdjustMinutes = 0,
  });

  factory DutyTiming.fromValue(Map<String, dynamic> value) {
    int? minutes(String name) => value[name] is int ? value[name] as int : null;
    return DutyTiming(
      commuteMinutes: minutes('commuteMinutes'),
      prepareMinutes: minutes('prepareMinutes') ?? 60,
      earlyMinutes: minutes('earlyMinutes') ?? 0,
      afterNightMinutes: minutes('afterNightMinutes') ?? 420,
      dayAdjustMinutes: minutes('dayAdjustMinutes') ?? 0,
      nightAdjustMinutes: minutes('nightAdjustMinutes') ?? 0,
      educationAdjustMinutes: minutes('educationAdjustMinutes') ?? 0,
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

  /// How much later than worked out they want to get up for a day shift or for
  /// education, and from the nap before a night. Below 0 is earlier.
  final int dayAdjustMinutes;
  final int nightAdjustMinutes;
  final int educationAdjustMinutes;

  /// Without the way to work while nobody has said how long it is.
  Map<String, dynamic> toValue() => {
    'commuteMinutes': ?commuteMinutes,
    'prepareMinutes': prepareMinutes,
    'earlyMinutes': earlyMinutes,
    'afterNightMinutes': afterNightMinutes,
    'dayAdjustMinutes': dayAdjustMinutes,
    'nightAdjustMinutes': nightAdjustMinutes,
    'educationAdjustMinutes': educationAdjustMinutes,
  };

  DutyTiming copyWith({
    int? commuteMinutes,
    int? prepareMinutes,
    int? earlyMinutes,
    int? afterNightMinutes,
    int? dayAdjustMinutes,
    int? nightAdjustMinutes,
    int? educationAdjustMinutes,
  }) => DutyTiming(
    commuteMinutes: commuteMinutes ?? this.commuteMinutes,
    prepareMinutes: prepareMinutes ?? this.prepareMinutes,
    earlyMinutes: earlyMinutes ?? this.earlyMinutes,
    afterNightMinutes: afterNightMinutes ?? this.afterNightMinutes,
    dayAdjustMinutes: dayAdjustMinutes ?? this.dayAdjustMinutes,
    nightAdjustMinutes: nightAdjustMinutes ?? this.nightAdjustMinutes,
    educationAdjustMinutes:
        educationAdjustMinutes ?? this.educationAdjustMinutes,
  );

  bool get knowsCommute => commuteMinutes != null;

  /// When to leave home for [shift], null while the way there is unknown.
  DateTime? leaveFor(DutyShift shift) => commuteMinutes == null
      ? null
      : shift.start.subtract(Duration(minutes: commuteMinutes! + earlyMinutes));

  /// When to start getting ready for [shift], from the time to leave.
  DateTime? _readyFor(DutyShift shift) =>
      leaveFor(shift)?.subtract(Duration(minutes: prepareMinutes));

  /// When to get up for [shift], at the latest when it is time to leave.
  DateTime? wakeFor(DutyShift shift) {
    final adjust = switch (shift.type.kind) {
      DutyKind.day => dayAdjustMinutes,
      DutyKind.education => educationAdjustMinutes,
      _ => 0,
    };
    return _readyFor(shift)?.add(
      Duration(minutes: adjust < prepareMinutes ? adjust : prepareMinutes),
    );
  }

  /// The sleep after a night: from an hour after it ends, and no longer than
  /// until it is time to get ready for the [next] shift.
  ({DateTime from, DateTime to}) sleepAfter(
    DutyShift night, {
    DutyShift? next,
  }) {
    final to = night.end.add(Duration(minutes: afterNightMinutes));
    final ready = next == null || next.start.isBefore(night.end)
        ? null
        : _readyFor(next);
    return (
      from: night.end.add(const Duration(minutes: 60)),
      to: ready != null && ready.isBefore(to) ? ready : to,
    );
  }

  /// A nap of an hour and a half before the first night, up well before it is
  /// time to get ready.
  ({DateTime from, DateTime to})? napBefore(DutyShift night) {
    final wake = _readyFor(night)
        ?.add(Duration(minutes: nightAdjustMinutes - 110));
    if (wake == null) return null;
    return (from: wake.subtract(const Duration(minutes: 90)), to: wake);
  }

  @override
  bool operator ==(Object other) =>
      other is DutyTiming &&
      other.commuteMinutes == commuteMinutes &&
      other.prepareMinutes == prepareMinutes &&
      other.earlyMinutes == earlyMinutes &&
      other.afterNightMinutes == afterNightMinutes &&
      other.dayAdjustMinutes == dayAdjustMinutes &&
      other.nightAdjustMinutes == nightAdjustMinutes &&
      other.educationAdjustMinutes == educationAdjustMinutes;

  @override
  int get hashCode => Object.hash(
    commuteMinutes,
    prepareMinutes,
    earlyMinutes,
    afterNightMinutes,
    dayAdjustMinutes,
    nightAdjustMinutes,
    educationAdjustMinutes,
  );
}
