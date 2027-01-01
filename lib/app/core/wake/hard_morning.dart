import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:flutter/foundation.dart';

/// Why a morning is one of those that are easily slept through.
enum HardMorningReason {
  /// Back at work within eleven hours.
  shortRest,

  /// The first early start after a night.
  afterNights,

  /// The first early start after two days off or more.
  afterDaysOff,
}

@immutable
class HardMorning {
  const HardMorning(this.reason, this.amount, this.duty);

  final HardMorningReason reason;

  /// The hours of rest, or the days off.
  final int amount;

  /// What the duty is called.
  final String duty;

  /// Early is to be at work before ten, by day.
  static bool isEarly(DutyShift shift) =>
      (shift.type.kind == DutyKind.day ||
          shift.type.kind == DutyKind.education) &&
      shift.start.hour < 10;

  /// Null for a morning like any other, and for the first duty of the roster:
  /// nobody knows what was before it.
  static HardMorning? of(DutyShift shift, DutyRoster roster) {
    if (!isEarly(shift)) return null;
    final before = roster.work
        .where((work) => !work.end.isAfter(shift.start))
        .lastOrNull;
    if (before == null) return null;
    final name = shift.type.name;
    final rest = shift.start.difference(before.end);
    if (rest < DutyRoster.minimumRest) {
      return HardMorning(
        HardMorningReason.shortRest,
        (rest.inMinutes / 60).round(),
        name,
      );
    }
    final off = roster.offRun(DutyRoster.dayAfter(shift.day, -1)).index;
    if (off == 0) return null;
    // After five days the nights are slept off, and it is the days off that
    // count.
    if (before.isNight && off < 5) {
      return HardMorning(HardMorningReason.afterNights, off, name);
    }
    if (off < 2) return null;
    return HardMorning(HardMorningReason.afterDaysOff, off, name);
  }

  /// `나이트 뒤 첫 데이`.
  String get words => switch (reason) {
    HardMorningReason.shortRest => '앞 근무가 끝나고 $amount시간 뒤 출근',
    HardMorningReason.afterNights => '나이트 뒤 첫 $duty',
    HardMorningReason.afterDaysOff => '$amount일 쉬고 첫 $duty',
  };

  /// What the ringing phone says about it.
  String get sentence {
    final first = '$duty${KoreanParticle.being(duty)} 단단히 깨워요';
    return switch (reason) {
      HardMorningReason.shortRest => '퇴근하고 $amount시간 만의 출근이라 단단히 깨워요',
      HardMorningReason.afterNights => '나이트 뒤 첫 $first',
      HardMorningReason.afterDaysOff => '$amount일 쉬고 첫 $first',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is HardMorning &&
      other.reason == reason &&
      other.amount == amount &&
      other.duty == duty;

  @override
  int get hashCode => Object.hash(reason, amount, duty);
}
