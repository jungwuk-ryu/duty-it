import 'dart:async';

import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:flutter/foundation.dart';

/// Where somebody is on the way out of bed.
enum WakeStep {
  /// It rings.
  ring,

  /// It is quiet for some minutes.
  waiting,

  /// They do what turns it off.
  mission,

  /// They want it off without that.
  quitting,

  /// It is off.
  done,
}

/// One alarm from its first ring to the last tap, for the page that shows it.
/// The phone rings with or without this page: all that is done here it is told,
/// and what it does on its own is followed.
class WakeSession extends ChangeNotifier {
  WakeSession(WakeWatch watch, {this._now = DateTime.now})
    : _watch = watch,
      isRehearsal = false {
    watch.ringing.addListener(_follow);
    _follow();
  }

  /// To see what it will be like. Nothing rings, and nobody hears of it.
  WakeSession.rehearse(WakeCall call, {this._now = DateTime.now})
    : _watch = null,
      isRehearsal = true,
      _call = call;

  final WakeWatch? _watch;
  final DateTime Function() _now;
  final bool isRehearsal;

  /// Someone who did something this lately is awake enough to go on in peace.
  static const _lately = Duration(seconds: 45);

  WakeCall? _call;
  int _index = 0;
  bool _isSounding = true;
  WakeStep _step = WakeStep.ring;
  double _progress = 0;
  bool _isWon = false;
  bool _hasQuit = false;
  bool _hasSnoozed = false;
  WakeMission? _instead;
  String? _because;
  DateTime? _asksAt;
  DateTime? _touchedAt;
  Timer? _win;

  /// Null where nothing is there to show.
  WakeCall? get call => _call;
  WakeStep get step => _step;

  /// Whether it can be heard, more or less.
  bool get isSounding => _isSounding;

  /// Whether it is as loud as it gets, rather than turned down for someone who
  /// is at it.
  bool get isLoud => _watch?.ringing.value?.phase == WakePhase.sounding;

  /// How far they are from bed, from 0 to 1. The room gets lighter with it.
  double get progress => switch (_step) {
    WakeStep.done => 1,
    WakeStep.mission || WakeStep.quitting => .12 + .7 * _progress,
    _ => 0,
  };

  /// Whether the mission is done, a moment before the page goes on.
  bool get isWon => _isWon;

  /// Whether they turned it off without the mission.
  bool get hasQuit => _hasQuit;

  /// Whether it is quiet because they asked for some minutes more.
  bool get hasSnoozed => _hasSnoozed;

  /// What turns it off, null where a tap does.
  WakeMission? get mission => _instead ?? _call?.page.mission;

  /// Why it is another one than they chose.
  String? get because => _because;

  /// When it asks once more whether they are up, once it is off.
  DateTime? get asksAt => _asksAt;

  DateTime get now => _now();

  /// When it began to ring this time.
  DateTime? get ringsAt => _call?.rings[_index];

  /// When it rings again, null after the last time.
  DateTime? get next => _call?.rings.elementAtOrNull(_index + 1);

  /// Whether what comes next is the last.
  bool get isNextLast => _index + 2 == _call?.rings.length;

  /// All that is still to ring.
  List<DateTime> get left => [...?_call?.rings.skip(_index + 1)];

  void _follow() {
    final ringing = _watch!.ringing.value;
    if (ringing == null) {
      // Turned off elsewhere, or nobody was there for too long. What was done
      // here stays to be read.
      if (_call == null || _step == WakeStep.done) return;
      return _show(null);
    }
    if (ringing.call.key != _call?.key || _step == WakeStep.done) {
      _reset();
      _call = ringing.call;
    }
    final isNew = ringing.index != _index;
    _index = ringing.index;
    _isSounding = switch (ringing.phase) {
      WakePhase.sounding || WakePhase.hushed => true,
      WakePhase.waiting || WakePhase.snoozed => false,
    };
    final isBusy = _step == WakeStep.mission || _step == WakeStep.quitting;
    switch (ringing.phase) {
      case WakePhase.sounding when isBusy:
        // In the middle of it, the next one rings. That is for those who fell
        // asleep over it.
        if (isNew && _isAwake) unawaited(_watch.phone.hush());
      case WakePhase.sounding:
        _step = WakeStep.ring;
        _hasSnoozed = false;
      case WakePhase.hushed when !isBusy && mission != null:
        // They came by the button on the lock screen.
        _step = WakeStep.mission;
        _touchedAt = _now();
      case WakePhase.waiting when !isBusy:
        _step = WakeStep.waiting;
      case WakePhase.snoozed:
        _step = WakeStep.waiting;
        _hasSnoozed = true;
      case _:
        break;
    }
    notifyListeners();
  }

  void _reset() {
    _win?.cancel();
    _index = 0;
    _step = WakeStep.ring;
    _progress = 0;
    _isWon = false;
    _hasQuit = false;
    _hasSnoozed = false;
    _instead = null;
    _because = null;
    _asksAt = null;
    _touchedAt = null;
  }

  void _show(WakeCall? call) {
    _reset();
    _call = call;
    notifyListeners();
  }

  void _go(WakeStep step) {
    _step = step;
    notifyListeners();
  }

  bool get _isAwake {
    final at = _touchedAt;
    return at != null && _now().difference(at) < _lately;
  }

  /// They did something, whatever it was. It is hardly to be heard then.
  void touch() {
    _touchedAt = _now();
    if (_step == WakeStep.mission && isLoud) unawaited(_watch!.phone.hush());
  }

  /// Goes to the mission, or on with it.
  void begin() {
    if (mission == null) return turnOff();
    _touchedAt = _now();
    _go(WakeStep.mission);
    if (_watch != null) unawaited(_watch.phone.hush());
  }

  void snooze() {
    _hasSnoozed = true;
    _isSounding = false;
    _go(WakeStep.waiting);
    if (_watch != null) unawaited(_watch.phone.snooze());
  }

  /// Asks before a mission is given up.
  void askToQuit() {
    touch();
    _go(WakeStep.quitting);
  }

  /// The mission cannot be done here and now. Something has to get them up all
  /// the same, so they are asked for the duty of the day.
  void askInstead({required String because}) {
    if (_isWon) return;
    final hasDuties = _call?.page.duties.isNotEmpty ?? false;
    _instead = hasDuties ? WakeMission.duty : WakeMission.drip;
    _because = because;
    _progress = 0;
    notifyListeners();
  }

  /// How far the mission is, from 0 to 1.
  void advance(double progress) {
    if (_isWon) return;
    if (progress > _progress) touch();
    _progress = progress.clamp(0, 1).toDouble();
    notifyListeners();
  }

  /// The mission is done.
  void win() {
    if (_isWon || _step != WakeStep.mission) return;
    _isWon = true;
    _progress = 1;
    notifyListeners();
    _win = Timer(const Duration(milliseconds: 1100), turnOff);
  }

  /// They are up. After a mission it asks once more in a while: many a one has
  /// gone back to bed.
  void turnOff({bool quits = false}) {
    final call = _call;
    if (call == null || _step == WakeStep.done) return;
    _win?.cancel();
    _hasQuit = quits;
    _isSounding = false;
    final question = call.page.asksAgain && !quits
        ? WakeCall.question(call, _now())
        : null;
    _asksAt = question?.rings.first;
    _go(WakeStep.done);
    if (_watch != null) {
      unawaited(
        _watch.phone.off(
          call.key,
          question: question,
          isHeard: !quits || call.page.kind != WakePageKind.trial,
        ),
      );
    }
  }

  /// The page is no longer needed.
  void close() => _show(null);

  @override
  void dispose() {
    _win?.cancel();
    _watch?.ringing.removeListener(_follow);
    super.dispose();
  }
}
