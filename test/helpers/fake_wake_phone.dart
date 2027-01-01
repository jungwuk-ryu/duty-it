import 'dart:convert';

import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The part of a phone that rings, answering over the channel as both phones
/// do. Nothing rings by itself: a test says when.
class FakeWakePhone {
  FakeWakePhone({
    this.canRing = true,
    this.isAllowed = true,
    this.willAllow = true,
    this.senses = const {'motion', 'light'},
  }) {
    TestWidgetsFlutterBinding.ensureInitialized();
    _messenger.setMockMethodCallHandler(_channel, _answer);
    addTearDown(() => _messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel('com.dutyit.app/wake');
  static final _messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  bool canRing;
  bool isTablet = false;
  bool? isAllowed;

  /// What somebody answers who is asked for leave.
  bool willAllow;
  Set<String> senses;

  /// Whether what it has for a mission works right now.
  bool canSense = true;

  /// What it does before it says what rings, or how it is doing.
  Future<void>? isBusy;

  /// Whatever else it tells of its state.
  Map<String, Object?> told = {};

  /// Every call it got, with its arguments.
  final calls = <(String, Object?)>[];

  /// What it was given last, by the key of each alarm.
  Map<String, Map<String, dynamic>> alarms = {};
  Map<String, Map<String, dynamic>> extras = {};
  bool reports = false;

  Map<String, Object?>? _ringing;
  List<Map<String, Object?>> records = [];

  late final watch = WakeWatch(WakePhone());

  List<String> get names => [for (final (name, _) in calls) name];

  Future<Object?> _answer(MethodCall call) async {
    calls.add((call.method, call.arguments));
    final arguments = call.arguments;
    switch (call.method) {
      case 'state':
        await isBusy;
        return {
          'canRing': canRing,
          'isTablet': isTablet,
          'isAllowed': isAllowed,
          'senses': [...senses],
          'set': _set,
          ...told,
        };
      case 'ask':
        return isAllowed ??= willAllow;
      case 'set':
        final given = (arguments as Map).cast<String, Object?>();
        alarms = {
          for (final alarm in jsonDecode(given['alarms']! as String) as List)
            (alarm as Map)['key'] as String: alarm.cast<String, dynamic>(),
        };
        reports = given['reports']! as bool;
        return _set;
      case 'add':
        final extra = jsonDecode(arguments as String) as Map<String, dynamic>;
        extras[extra['key'] as String] = extra;
      case 'again':
        final given = (arguments as Map).cast<String, Object?>();
        final call = WakeCall.fromJson(
          jsonDecode(given['alarm']! as String) as Map<String, dynamic>,
        )!;
        _ringing = {
          'alarm': {
            ...jsonDecode(given['alarm']! as String) as Map<String, dynamic>,
            'text': given['words'],
          },
          'index': call.rings.length - 1,
          'phase': WakePhase.hushed.code,
        };
        await _changed();
      case 'ringing':
        final ringing = _ringing == null ? null : jsonEncode(_ringing);
        await isBusy;
        return ringing;
      case 'records':
        return jsonEncode(records);
      case 'hush':
        _ringing?['phase'] = 'HUSHED';
        await _changed();
      case 'snooze':
        _ringing?['phase'] = 'SNOOZED';
        await _changed();
      case 'off':
        final given = (arguments as Map).cast<String, Object?>();
        if (given['question'] case final String question) {
          final extra = jsonDecode(question) as Map<String, dynamic>;
          extras[extra['key'] as String] = extra;
        }
        _record(
          given['key']! as String,
          isHeard: given['isHeard'] != false,
          isKnown: given['isKnown'] == true,
        );
        _ringing = null;
        await _changed();
      case 'sent':
        final given = (arguments as Map).cast<String, Object?>();
        for (final record in records) {
          if (record['key'] == given['key'] && record['at'] == given['at']) {
            record['isSent'] = true;
          }
        }
      case 'sense':
        return canSense;
      case 'settings' || 'clock':
        return true;
    }
    return null;
  }

  /// What it keeps of an alarm that was turned off.
  void _record(String key, {required bool isHeard, required bool isKnown}) {
    final alarm = _ringing?['alarm'] as Map<String, dynamic>?;
    if (alarm?['key'] != key) return;
    final rings = (alarm!['rings'] as List).cast<int>();
    final last = rings[_ringing!['index']! as int];
    records = [
      for (final record in records)
        if (record['key'] != key) record,
      if (isHeard)
        {
          'key': key,
          'title': alarm['title'],
          'at': rings.first,
          'rangAt': rings.first,
          'offAt': last + 60000,
          'isSent': isKnown,
        },
    ];
  }

  List<int> get _set => isAllowed ?? false
      ? ([
          for (final alarm in alarms.values)
            ...(alarm['rings'] as List).cast<int>(),
        ]..sort())
      : const [];

  Future<void> _tell(String method, [Object? arguments]) =>
      _messenger.handlePlatformMessage(
        _channel.name,
        _channel.codec.encodeMethodCall(MethodCall(method, arguments)),
        (_) {},
      );

  Future<void> _changed() => _tell('changed');

  /// Has [call] ring, for the [index]th time.
  Future<void> ring(
    WakeCall call, {
    int index = 0,
    WakePhase phase = WakePhase.sounding,
  }) {
    _ringing = {
      'alarm': jsonDecode(jsonEncode(call)),
      'index': index,
      'phase': phase.code,
    };
    return _changed();
  }

  /// It rings no more, without anything having been done in the app. Not every
  /// phone [tells].
  Future<void> end({bool tells = true}) async {
    _ringing = null;
    if (tells) await _changed();
  }

  Future<void> sense(String kind, Object value) =>
      _tell('sense', {'kind': kind, 'value': value});

  /// A push says that the roster was changed on another device. The phone goes
  /// back to sleep when this is done.
  Future<void> sync() => _tell('sync');

  /// `12/28 05:20 +5 +12`, by Korea's clock, for each alarm it was given.
  List<String> get times => [
    for (final alarm in alarms.values)
      _timesOf((alarm['rings'] as List).cast<int>()),
  ];

  static String _timesOf(List<int> rings) {
    final first = DateTime.fromMillisecondsSinceEpoch(
      rings.first,
      isUtc: true,
    ).add(const Duration(hours: 9));
    String two(int value) => '$value'.padLeft(2, '0');
    return [
      '${first.month}/${first.day} ${two(first.hour)}:${two(first.minute)}',
      for (final ring in rings.skip(1)) '+${(ring - rings.first) ~/ 60000}',
    ].join(' ');
  }
}
