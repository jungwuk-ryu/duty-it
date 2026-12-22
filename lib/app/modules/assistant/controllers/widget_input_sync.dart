import 'dart:async';

import 'package:duty_it/app/api_client.dart';

/// Saves what the user puts in the widgets of answers, quietly: a moment
/// after they stop, one request at a time for each widget, and again a
/// little later while the connection is down. Nothing is said when it
/// fails: the widget keeps what the user put in.
class WidgetInputSync {
  WidgetInputSync({
    required this.save,
    required this.onSaved,
    this.delay = const Duration(milliseconds: 700),
    this.retryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(minutes: 1),
    ],
  });

  /// Keeps [inputs] for the widget, giving the revision kept.
  final Future<RequestResult<int>> Function(
    int turnId,
    String widgetId,
    Map<String, Object?> inputs,
  )
  save;

  /// The server kept what was put in the widget, at [revision].
  final void Function(int turnId, String widgetId, int revision) onSaved;

  /// How long after the last change the widget is saved.
  final Duration delay;
  final List<Duration> retryDelays;

  final _slots = <(int, String), _Slot>{};
  bool _closed = false;

  /// What the user put in the widget here is still to be saved: what comes
  /// from elsewhere meanwhile is older than it.
  bool pending(int turnId, String widgetId) =>
      _slots.containsKey((turnId, widgetId));

  /// The user changed the widget to [inputs].
  void edited(int turnId, String widgetId, Map<String, Object?> inputs) {
    if (_closed) return;
    final key = (turnId, widgetId);
    final slot = _slots.putIfAbsent(key, _Slot.new)
      ..inputs = inputs
      ..attempt = 0;
    slot.timer?.cancel();
    // While one is on its way, the next goes once it is back.
    slot.timer = slot.sending ? null : Timer(delay, () => _send(key));
  }

  /// Sends what waits now, as when the app goes to the background.
  void flush() {
    for (final MapEntry(:key, value: slot) in _slots.entries.toList()) {
      if (slot.sending || slot.inputs == null) continue;
      slot.timer?.cancel();
      unawaited(_send(key));
    }
  }

  void close() {
    _closed = true;
    for (final slot in _slots.values) {
      slot.timer?.cancel();
    }
    _slots.clear();
  }

  Future<void> _send((int, String) key) async {
    final slot = _slots[key];
    if (_closed || slot == null || slot.sending) return;
    final inputs = slot.inputs;
    if (inputs == null) {
      _slots.remove(key);
      return;
    }
    slot
      ..inputs = null
      ..timer = null
      ..sending = true;
    RequestResult<int> result;
    try {
      result = await save(key.$1, key.$2, inputs);
    } catch (_) {
      result = RequestFail(null);
    }
    slot.sending = false;
    if (_closed || !identical(_slots[key], slot)) return;
    switch (result) {
      case RequestSuccess(:final data):
        slot.attempt = 0;
        onSaved(key.$1, key.$2, data);
      case RequestFail(:final response):
        if (_retryable(response?.statusCode) &&
            slot.attempt < retryDelays.length) {
          // What the user put in since is newer, and goes instead.
          slot.inputs ??= inputs;
          slot.timer = Timer(retryDelays[slot.attempt++], () => _send(key));
          return;
        }
      // Turned down, or the connection stayed down: given up on, so that
      // what comes from elsewhere shows again.
    }
    if (slot.inputs != null) {
      slot.timer = Timer(delay, () => _send(key));
    } else {
      _slots.remove(key);
    }
  }

  /// No connection (0), too slow, too many, or the server's own trouble.
  /// Not when the account changed meanwhile (no response at all).
  static bool _retryable(int? status) =>
      status != null &&
      (status == 0 || status == 408 || status == 429 || status >= 500);
}

class _Slot {
  Map<String, Object?>? inputs;
  Timer? timer;
  bool sending = false;
  int attempt = 0;
}
