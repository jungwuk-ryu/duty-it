import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter/foundation.dart';

/// On which mornings turning the alarm off takes a mission.
enum MissionDays {
  /// Those one easily sleeps through.
  hard('HARD', '위험한 날만'),

  /// Every early start.
  early('EARLY', '일찍 나갈 때'),

  /// Only those picked by hand.
  never('NEVER', '고른 날만');

  const MissionDays(this.code, this.label);

  /// How the account keeps it.
  final String code;
  final String label;

  static MissionDays fromCode(Object? code) =>
      values.where((days) => days.code == code).firstOrNull ?? hard;
}

/// What has to be done before the alarm is quiet.
enum WakeMission {
  /// Points the camera at something kept away from the bed.
  scan('SCAN'),

  /// Picks today's duty out of four.
  duty('DUTY'),
  light('LIGHT'),
  walk('WALK'),

  /// Works out the drops of a drip.
  drip('DRIP'),

  /// Another one each day.
  mix('MIX');

  const WakeMission(this.code);

  final String code;

  static WakeMission fromCode(Object? code) =>
      values.where((mission) => mission.code == code).firstOrNull ?? duty;

  /// Those there are to choose from for a phone of that kind. Whether it has
  /// all it takes, only that phone knows.
  static List<WakeMission> on({required bool isIPhone}) => [
    for (final mission in values)
      // Android has nothing by which to read a code.
      if (isIPhone || mission != scan) mission,
  ];
}

/// What the camera has to see for [WakeMission.scan].
enum WakeThing {
  badge('BADGE', '사원증'),
  bath('BATH', '욕실 물건'),
  door('DOOR', '현관 QR');

  const WakeThing(this.code, this.label);

  final String code;
  final String label;

  static WakeThing fromCode(Object? code) =>
      values.where((thing) => thing.code == code).firstOrNull ?? badge;
}

/// Which duties the alarm rings for, and how it gets one up. At what times is
/// up to `DutyTiming`, which is kept in the same record.
@immutable
class WakeSettings {
  const WakeSettings({
    this.dayOn = true,
    this.eveningOn = false,
    this.eveningWakeMinute = 600,
    this.nightOn = true,
    this.napOn = true,
    this.afterNightOn = true,
    this.educationOn = true,
    this.backupCount = 2,
    this.backupMinutes = 5,
    this.missionDays = MissionDays.hard,
    this.mission = WakeMission.duty,
    this.thing = WakeThing.badge,
    this.asksAgain = true,
    this.vibratesFirst = false,
    this.wakesTogether = true,
    this.checksEvening = true,
    this.ringsOnTablet = false,
  });

  factory WakeSettings.fromValue(Map<String, dynamic> value) {
    const usual = WakeSettings();
    bool isOn(String name, bool otherwise) =>
        value[name] is bool ? value[name] as bool : otherwise;
    int count(
      String name,
      int otherwise, {
      required int least,
      required int most,
    }) => value[name] is int
        ? (value[name] as int).clamp(least, most)
        : otherwise;
    return WakeSettings(
      dayOn: isOn('dayOn', usual.dayOn),
      eveningOn: isOn('eveningOn', usual.eveningOn),
      eveningWakeMinute: value['eveningWakeMinute'] is int
          ? value['eveningWakeMinute'] as int
          : usual.eveningWakeMinute,
      nightOn: isOn('nightOn', usual.nightOn),
      napOn: isOn('napOn', usual.napOn),
      afterNightOn: isOn('afterNightOn', usual.afterNightOn),
      educationOn: isOn('educationOn', usual.educationOn),
      backupCount: count(
        'backupCount',
        usual.backupCount,
        least: 0,
        most: mostBackups,
      ),
      backupMinutes: count(
        'backupMinutes',
        usual.backupMinutes,
        least: shortestBackup,
        most: longestBackup,
      ),
      missionDays: MissionDays.fromCode(value['missionDays']),
      mission: WakeMission.fromCode(value['mission']),
      thing: WakeThing.fromCode(value['missionItem']),
      asksAgain: isOn('asksAgain', usual.asksAgain),
      vibratesFirst: isOn('vibratesFirst', usual.vibratesFirst),
      wakesTogether: isOn('wakesTogether', usual.wakesTogether),
      checksEvening: isOn('checksEvening', usual.checksEvening),
      ringsOnTablet: isOn('ringsOnTablet', usual.ringsOnTablet),
    );
  }

  final bool dayOn;

  /// An evening starts late enough to get up without one, so this is for
  /// keeping the morning, always at [eveningWakeMinute].
  final bool eveningOn;
  final int eveningWakeMinute;

  /// Whether any of the two of a night is on, the one from the nap before the
  /// first and the one after the sleep that follows each.
  final bool nightOn;
  final bool napOn;
  final bool afterNightOn;
  final bool educationOn;

  /// How often it rings again while nobody turns it off, and after how many
  /// minutes each time.
  final int backupCount;
  final int backupMinutes;

  static const mostBackups = 5;
  static const shortestBackup = 3;
  static const longestBackup = 15;

  final MissionDays missionDays;
  final WakeMission mission;
  final WakeThing thing;

  /// Asks once more, five minutes after a mission.
  final bool asksAgain;

  /// Three minutes of buzzing before there is any sound.
  final bool vibratesFirst;

  /// People with the same duty that day see of each other whether they are up.
  final bool wakesTogether;

  /// Looks in the evening whether the phone is able to ring.
  final bool checksEvening;

  /// A tablet rings where the phone gets no answer.
  final bool ringsOnTablet;

  bool get ringsFromNap => nightOn && napOn;
  bool get ringsAfterNight => nightOn && afterNightOn;

  /// The same with one of the two alarms of a night turned on or off. The
  /// other stays as it was.
  WakeSettings ringingAtNight({bool? fromNap, bool? afterNight}) {
    final nap = fromNap ?? ringsFromNap;
    final after = afterNight ?? ringsAfterNight;
    return copyWith(nightOn: nap || after, napOn: nap, afterNightOn: after);
  }

  /// How many minutes after the first ring it rings again.
  List<int> get backups => [
    for (var i = 1; i <= backupCount; i++) i * backupMinutes,
  ];

  bool ringsFor(DutyKind kind) => switch (kind) {
    DutyKind.day => dayOn,
    DutyKind.evening => eveningOn,
    DutyKind.night => nightOn,
    DutyKind.education => educationOn,
    _ => false,
  };

  /// The same with [ringsFor] a kind of duty turned on or off.
  WakeSettings ringing(DutyKind kind, {required bool isOn}) => switch (kind) {
    DutyKind.day => copyWith(dayOn: isOn),
    DutyKind.evening => copyWith(eveningOn: isOn),
    DutyKind.night => copyWith(nightOn: isOn),
    DutyKind.education => copyWith(educationOn: isOn),
    _ => this,
  };

  WakeSettings copyWith({
    bool? dayOn,
    bool? eveningOn,
    int? eveningWakeMinute,
    bool? nightOn,
    bool? napOn,
    bool? afterNightOn,
    bool? educationOn,
    int? backupCount,
    int? backupMinutes,
    MissionDays? missionDays,
    WakeMission? mission,
    WakeThing? thing,
    bool? asksAgain,
    bool? vibratesFirst,
    bool? wakesTogether,
    bool? checksEvening,
    bool? ringsOnTablet,
  }) => WakeSettings(
    dayOn: dayOn ?? this.dayOn,
    eveningOn: eveningOn ?? this.eveningOn,
    eveningWakeMinute: eveningWakeMinute ?? this.eveningWakeMinute,
    nightOn: nightOn ?? this.nightOn,
    napOn: napOn ?? this.napOn,
    afterNightOn: afterNightOn ?? this.afterNightOn,
    educationOn: educationOn ?? this.educationOn,
    backupCount: backupCount ?? this.backupCount,
    backupMinutes: backupMinutes ?? this.backupMinutes,
    missionDays: missionDays ?? this.missionDays,
    mission: mission ?? this.mission,
    thing: thing ?? this.thing,
    asksAgain: asksAgain ?? this.asksAgain,
    vibratesFirst: vibratesFirst ?? this.vibratesFirst,
    wakesTogether: wakesTogether ?? this.wakesTogether,
    checksEvening: checksEvening ?? this.checksEvening,
    ringsOnTablet: ringsOnTablet ?? this.ringsOnTablet,
  );

  Map<String, dynamic> toValue() => {
    'dayOn': dayOn,
    'eveningOn': eveningOn,
    'eveningWakeMinute': eveningWakeMinute,
    'nightOn': nightOn,
    'napOn': napOn,
    'afterNightOn': afterNightOn,
    'educationOn': educationOn,
    'backupCount': backupCount,
    'backupMinutes': backupMinutes,
    'missionDays': missionDays.code,
    'mission': mission.code,
    'missionItem': thing.code,
    'asksAgain': asksAgain,
    'vibratesFirst': vibratesFirst,
    'wakesTogether': wakesTogether,
    'checksEvening': checksEvening,
    'ringsOnTablet': ringsOnTablet,
  };

  @override
  bool operator ==(Object other) =>
      other is WakeSettings && mapEquals(other.toValue(), toValue());

  @override
  int get hashCode => Object.hashAll(toValue().values);
}

/// What holds for the alarms of one duty just this once.
@immutable
class WakeDay {
  const WakeDay({
    this.skipsWake = false,
    this.skipsNap = false,
    this.skipsAfterNight = false,
    this.usesMission,
  });

  factory WakeDay.fromValue(Map<String, dynamic> value) => WakeDay(
    skipsWake: value['skipsWake'] == true,
    skipsNap: value['skipsNap'] == true,
    skipsAfterNight: value['skipsAfterNight'] == true,
    usesMission: switch (value['usesMission']) {
      final bool uses => uses,
      _ => null,
    },
  );

  static const none = WakeDay();

  final bool skipsWake;
  final bool skipsNap;
  final bool skipsAfterNight;

  /// Whether turning it off takes a mission, null for as [MissionDays] has it.
  final bool? usesMission;

  Map<String, dynamic> toValue() => {
    'skipsWake': skipsWake,
    'skipsNap': skipsNap,
    'skipsAfterNight': skipsAfterNight,
    'usesMission': usesMission,
  };

  @override
  bool operator ==(Object other) =>
      other is WakeDay &&
      other.skipsWake == skipsWake &&
      other.skipsNap == skipsNap &&
      other.skipsAfterNight == skipsAfterNight &&
      other.usesMission == usesMission;

  @override
  int get hashCode =>
      Object.hash(skipsWake, skipsNap, skipsAfterNight, usesMission);
}
