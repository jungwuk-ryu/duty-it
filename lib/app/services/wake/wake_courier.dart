import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';

/// Goes between a phone that rang and the account while the app is closed:
/// they got up here, or they did so on another device.
class WakeCourier {
  const WakeCourier({
    required this._phone,
    required this._api,
    this._now = DateTime.now,
    this._rest = const Duration(seconds: 3),
  });

  final WakePhone _phone;
  final WakeApi _api;
  final DateTime Function() _now;

  /// A phone that has just woken up may need a moment for its line.
  final Duration _rest;
  static const _tries = 6;

  /// Tells whether there is nothing left to say.
  Future<bool> run() async {
    final isTold = await _tell();
    await _hear();
    return isTold;
  }

  Future<bool> _tell() async {
    final yesterday = _now().toUtc().subtract(const Duration(days: 1));
    for (final record in await _phone.records()) {
      final alarm = record.isSent ? null : AccountAlarm.answered(record);
      if (alarm == null || alarm.awakeAt!.isBefore(yesterday)) continue;
      if (!await _answer(alarm)) return false;
      await _phone.markSent(record);
    }
    return true;
  }

  Future<bool> _answer(AccountAlarm alarm) async {
    for (var i = 0; i < _tries; i++) {
      if (i > 0) await Future<void>.delayed(_rest);
      final result = await _api.answer(alarm);
      // What is turned down now always will be.
      if (result is! RequestFail || !WakeApi.mayWorkLater(result)) return true;
    }
    return false;
  }

  /// Has quiet what rings, if they are up as far as the account knows.
  Future<void> _hear() async {
    final call = (await _phone.ringing())?.call;
    final here = call == null
        ? null
        : AccountAlarm.of(call.key, call.rings.first);
    if (here == null) return;
    if (await _api.alarms() case RequestSuccess(:final data)
        when data.same(here)?.awakeAt != null) {
      await _phone.off(here.key, isKnown: true);
    }
  }
}
