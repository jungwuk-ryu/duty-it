import 'package:flutter/foundation.dart';

/// How far a phone is from ringing by the roster.
enum WakeStanding {
  /// It never will: a tablet, or an iPhone before iOS 26. The times are good
  /// to know all the same.
  timesOnly,

  /// It could. Nobody has asked this one to.
  off,

  /// It was asked to, and may not, or not on the minute, or not show what it
  /// rings for.
  refused,
  on,
}

/// What the phone tells of whether an alarm can be heard.
@immutable
class WakePhoneState {
  const WakePhoneState({
    required this.canRing,
    this.isTablet = false,
    this.isAllowed,
    this.notifies = true,
    this.isOverLock = true,
    this.isLeftAlone = true,
    this.blocksAlarms = false,
    this.volume,
    this.maxVolume,
    this.battery,
    this.isCharging = false,
    this.senses = const {},
    this.asksForCamera = false,
    this.set = const [],
  });

  factory WakePhoneState.fromMap(Map<Object?, Object?> map) {
    bool isTrue(String name, {bool otherwise = true}) =>
        map[name] as bool? ?? otherwise;
    return WakePhoneState(
      canRing: isTrue('canRing'),
      isTablet: isTrue('isTablet', otherwise: false),
      isAllowed: map['isAllowed'] as bool?,
      notifies: isTrue('notifies'),
      isOverLock: isTrue('isOverLock'),
      isLeftAlone: isTrue('isLeftAlone'),
      blocksAlarms: isTrue('blocksAlarms', otherwise: false),
      volume: map['volume'] as int?,
      maxVolume: map['maxVolume'] as int?,
      battery: map['battery'] as int?,
      isCharging: isTrue('isCharging', otherwise: false),
      senses: {...?(map['senses'] as List?)?.cast<String>()},
      asksForCamera: isTrue('asksForCamera', otherwise: false),
      set: timesOf(map['set']),
    );
  }

  /// Instants, from the milliseconds a phone counts them in.
  static List<DateTime> timesOf(Object? times) => [
    for (final time in times as List? ?? const [])
      DateTime.fromMillisecondsSinceEpoch(time as int, isUtc: true),
  ];

  WakePhoneState withSet(List<DateTime> set) => WakePhoneState(
    canRing: canRing,
    isTablet: isTablet,
    isAllowed: isAllowed,
    notifies: notifies,
    isOverLock: isOverLock,
    isLeftAlone: isLeftAlone,
    blocksAlarms: blocksAlarms,
    volume: volume,
    maxVolume: maxVolume,
    battery: battery,
    isCharging: isCharging,
    senses: senses,
    asksForCamera: asksForCamera,
    set: set,
  );

  WakeStanding standing({required bool isOn}) {
    if (isTablet || !canRing) return WakeStanding.timesOnly;
    if (!isOn) return WakeStanding.off;
    return isAllowed == true && notifies
        ? WakeStanding.on
        : WakeStanding.refused;
  }

  /// An iPhone lets no app ring before iOS 26.
  final bool canRing;

  /// Nobody has one by the pillow.
  final bool isTablet;

  /// Whether it may ring on the minute. Null where nobody was asked yet.
  final bool? isAllowed;

  /// Android: whether it may show anything, also over the lock screen, and
  /// whether it leaves an app alone that nobody opens for some days.
  final bool notifies;
  final bool isOverLock;
  final bool isLeftAlone;

  /// Android: whether do-not-disturb keeps alarms quiet as well.
  final bool blocksAlarms;

  /// How loud alarms are, which an iPhone tells nobody.
  final int? volume;
  final int? maxVolume;

  /// In percent.
  final int? battery;
  final bool isCharging;

  /// `light`, `motion` and `code`, as far as the phone notices them.
  final Set<String> senses;

  /// iPhone: whether it would ask for leave before the camera is used, which
  /// is no question for the morning.
  final bool asksForCamera;

  /// When the phone is going to ring, as it says itself.
  final List<DateTime> set;

  List<Object?> get _all => [
    canRing,
    isTablet,
    isAllowed,
    notifies,
    isOverLock,
    isLeftAlone,
    blocksAlarms,
    volume,
    maxVolume,
    battery,
    isCharging,
    asksForCamera,
  ];

  @override
  bool operator ==(Object other) =>
      other is WakePhoneState &&
      listEquals(other._all, _all) &&
      setEquals(other.senses, senses) &&
      listEquals(other.set, set);

  @override
  int get hashCode => Object.hashAll([..._all, set.length]);
}
