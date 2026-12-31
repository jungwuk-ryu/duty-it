import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:flutter/services.dart';

/// The part of the phone that rings, whether the app runs or not.
class WakePhone {
  WakePhone({this._channel = const MethodChannel('com.dutyit.app/wake')});

  final MethodChannel _channel;

  /// Shows what the camera sees while it looks for a code.
  static const cameraView = 'com.dutyit.app/wake_camera';

  /// Something rings, or does not any more.
  VoidCallback? onChanged;

  /// They got up for what rings, or so the account says.
  VoidCallback? onAwake;

  /// The roster was changed on another device while the app is not to be seen.
  /// The phone keeps it from sleep until this is done.
  Future<void> Function()? onSync;

  /// While a mission is on: how bright it is in lux, how hard the phone is
  /// moved against what holds it to the ground, or whether a code is the one
  /// looked for.
  void Function(String kind, Object value)? onSense;

  /// Hears of all of these from now on. The app and the page over a locked
  /// phone each have a line of their own.
  void listen() => _channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'changed':
        onChanged?.call();
      case 'awake':
        onAwake?.call();
      case 'sync':
        await onSync?.call();
      case 'sense':
        if (call.arguments case {
          'kind': final String kind,
          'value': final Object value,
        }) {
          onSense?.call(kind, value);
        }
    }
  });

  /// iPhone: the app does from now on what it is told to. Until then the
  /// phone has that done without it.
  Future<void> ready() => _ask<void>('ready');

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
    return times == null ? null : WakePhoneState.timesOf(times);
  }

  /// Rings besides those of the roster.
  Future<void> add(WakeCall call) => _ask<void>('add', jsonEncode(call));

  /// iPhone: has [call] ring once more for who has not answered, because of
  /// [words]. An Android phone does so by itself.
  Future<void> again(WakeCall call, String words) =>
      _ask<void>('again', {'alarm': jsonEncode(call), 'words': words});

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
  /// more in a while. One tried out leaves no record unless it was heard, and
  /// nobody has to tell the account what it [isKnown] to it already.
  Future<void> off(
    String key, {
    WakeCall? question,
    bool isHeard = true,
    bool isKnown = false,
  }) => _ask<void>('off', {
    'key': key,
    if (question != null) 'question': jsonEncode(question),
    if (!isHeard) 'isHeard': false,
    if (isKnown) 'isKnown': true,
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
