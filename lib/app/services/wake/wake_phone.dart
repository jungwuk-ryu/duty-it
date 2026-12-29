import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
      set: WakePhone._times(map['set']),
    );
  }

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
    set: set,
  );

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

  /// When the phone is going to ring, as it says itself.
  final List<DateTime> set;
}

/// The part of the phone that rings, whether the app runs or not.
class WakePhone {
  WakePhone({this._channel = const MethodChannel('com.dutyit.app/wake')});

  final MethodChannel _channel;

  /// Something rings, or does not any more.
  VoidCallback? onChanged;

  /// While a mission is on: how bright it is in lux, how hard the phone is
  /// moved against what holds it to the ground, or whether a code is the one
  /// looked for.
  void Function(String kind, Object value)? onSense;

  /// Hears of the two above from now on. The app and the page over a locked
  /// phone each have a line of their own.
  void listen() => _channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'changed':
        onChanged?.call();
      case 'sense':
        if (call.arguments case {
          'kind': final String kind,
          'value': final Object value,
        }) {
          onSense?.call(kind, value);
        }
    }
  });

  /// Null on a phone that has no alarms of ours.
  Future<T?> _ask<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      return null;
    }
  }

  static List<DateTime> _times(Object? times) => [
    for (final time in times as List? ?? const [])
      DateTime.fromMillisecondsSinceEpoch(time as int, isUtc: true),
  ];

  Future<WakePhoneState?> state() async {
    final map = await _ask<Map<Object?, Object?>>('state');
    return map == null ? null : WakePhoneState.fromMap(map);
  }

  /// iPhone: asks for leave to ring. The system does so only once.
  Future<bool> ask() async => await _ask<bool>('ask') ?? false;

  /// Takes the place of all it was given before. Tells when it is really
  /// going to ring, null where it did not work.
  Future<List<DateTime>?> set(
    List<WakeCall> calls, {
    required bool reports,
  }) async {
    final times = await _ask<List<Object?>>('set', {
      'alarms': jsonEncode(calls),
      'reports': reports,
    });
    return times == null ? null : _times(times);
  }

  /// Rings besides those of the roster.
  Future<void> add(WakeCall call) => _ask<void>('add', jsonEncode(call));

  Future<WakeRinging?> ringing() async {
    final text = await _ask<String>('ringing');
    if (text == null) return null;
    final json = jsonDecode(text) as Map<String, dynamic>;
    final call = WakeCall.fromJson(json['alarm'] as Map<String, dynamic>);
    final index = json['index'] as int;
    if (call == null || index >= call.rings.length) return null;
    return WakeRinging(
      call: call,
      index: index,
      phase: WakePhase.values.firstWhere(
        (phase) => phase.code == json['phase'],
        orElse: () => WakePhase.sounding,
      ),
    );
  }

  /// Hardly to be heard from now on, for whoever does what turns it off.
  Future<void> hush() => _ask<void>('hush');

  /// Quiet until it rings again.
  Future<void> snooze() => _ask<void>('snooze');

  /// They are up: nothing of this alarm rings any more. [question] asks once
  /// more in a while.
  Future<void> off(String key, {WakeCall? question}) => _ask<void>('off', {
    'key': key,
    if (question != null) 'question': jsonEncode(question),
  });

  Future<List<WakeRecord>> records() async {
    final text = await _ask<String>('records');
    if (text == null) return const [];
    return [
      for (final json in jsonDecode(text) as List)
        ?WakeRecord.fromJson(json as Map<String, dynamic>),
    ];
  }

  /// The account knows of it.
  Future<void> markSent(WakeRecord record) => _ask<void>('sent', {
    'key': record.key,
    'at': record.at.millisecondsSinceEpoch,
  });

  /// Has [onSense] told of one [kind], or of none for null. [known] is the
  /// code to look for. False where the phone cannot, or may not.
  Future<bool> sense(String? kind, {String? known}) async =>
      await _ask<bool>('sense', {'kind': ?kind, 'known': ?known}) ?? false;

  /// The page of the phone's settings for [name]: `exact`, `notices`,
  /// `overLock`, `battery`, `quiet` or `volume`. An iPhone has one for all.
  Future<bool> openSettings(String name) async =>
      await _ask<bool>('settings', name) ?? false;

  /// Android: one more in the phone's own clock, at [minute] past midnight.
  Future<bool> setClock(int minute, String label) async =>
      await _ask<bool>('clock', {'minute': minute, 'label': label}) ?? false;

  /// Android, from the page over the lock screen: opens the app behind it,
  /// and closes the page.
  Future<void> openApp([String? link]) => _ask<void>('open', link);
  Future<void> close() => _ask<void>('done');

  /// Android, from the page over the lock screen: gives it what only the rest
  /// of the app needs, such as the account.
  Future<void> loadPlugins() => _ask<void>('plugins');
}
