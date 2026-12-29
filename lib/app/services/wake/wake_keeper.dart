import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:synchronized/synchronized.dart';

/// Has the phone ring by the roster. It works out the alarms whenever
/// something they depend on changes, and gives them to the phone, which rings
/// by itself from then on, whether the app runs or not.
class WakeKeeper extends GetxService with WidgetsBindingObserver {
  WakeKeeper({
    required this._store,
    WakeWatch? watch,
    this._now = DateTime.now,
    this._patience = const Duration(milliseconds: 500),
    Future<PermissionStatus> Function()? askForNotices,
  }) : _watch = watch ?? WakeWatch.app,
       _askForNotices = askForNotices ?? Permission.notification.request;

  /// A store build has no alarms before they have rung for a month on phones
  /// of real people. `android/app/build.gradle.kts` goes by the same name.
  static const isBuiltIn = bool.fromEnvironment(
    'WAKE_ALARMS',
    defaultValue: !kReleaseMode,
  );

  static WakeKeeper? get current =>
      Get.isRegistered<WakeKeeper>() ? Get.find<WakeKeeper>() : null;

  final DutyStore _store;
  final WakeWatch _watch;
  final DateTime Function() _now;

  /// How long to wait for the next change before the phone gets this one.
  final Duration _patience;
  final Future<PermissionStatus> Function() _askForNotices;

  /// The alarms the roster comes to from last night on, whether or not this
  /// phone rings for them.
  final plan = WakePlan.empty.obs;

  /// What the phone told last, null before it has, and where it has no alarms
  /// of ours at all.
  final phone = Rxn<WakePhoneState>();

  /// Whether somebody wants this very phone to ring. Their other devices make
  /// no sound for that.
  final isOn = false.obs;

  /// What the things for a mission are told by, in a form only this phone can
  /// check. It goes nowhere else.
  final codes = <WakeThing, String>{}.obs;

  static const _key = 'local/alarms';

  /// How far ahead the phone gets them.
  static const _ahead = Duration(days: 62);

  // One phone has one clock, even while a sign-in replaces this service.
  static final _lock = Lock();

  final _workers = <Worker>[];
  Timer? _timer;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    final kept = _store.box.read<Map<String, dynamic>>(_key) ?? const {};
    isOn.value = kept['isOn'] == true;
    codes.value = {
      if (kept['codes'] case final Map<String, dynamic> known)
        for (final MapEntry(:key, :value) in known.entries)
          if (value is String) WakeThing.fromCode(key): value,
    };
    _work();
    _workers.add(ever(_store.revision, (_) => _follow()));
    _schedule();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    for (final worker in _workers) {
      worker.dispose();
    }
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Another day may have begun, and somebody may have been in the settings.
    if (state == AppLifecycleState.resumed) _follow();
  }

  void _follow() {
    _work();
    _schedule();
  }

  void _schedule() {
    if (isClosed) return;
    _timer?.cancel();
    _timer = Timer(_patience, () => unawaited(handIn()));
  }

  /// Those this phone is able to give, in no order of difficulty.
  List<WakeMission> get missions {
    final senses = phone.value?.senses ?? const {};
    return [
      WakeMission.duty,
      WakeMission.drip,
      if (senses.contains('motion')) WakeMission.walk,
      if (senses.contains('light')) WakeMission.light,
      if (senses.contains('code') && codes[_store.wake.value.thing] != null)
        WakeMission.scan,
    ];
  }

  DateTime get _today => AppUtils.calendarDay(_now().toUtc().seoulWallTime);

  void _work() {
    // Last night's still have their backups to ring.
    final from = _today.subtract(const Duration(days: 1));
    plan.value = WakePlan.of(
      _store.roster.value,
      timing: _store.timing.value,
      settings: _store.wake.value,
      days: _store.wakeDays,
      from: from,
      to: from.add(const Duration(days: 400)),
      missions: missions,
    );
  }

  List<WakeCall> get _calls {
    final settings = _store.wake.value;
    final last = _today.add(_ahead);
    return [
      for (final alarm in plan.value.alarms)
        if (!alarm.isSkipped && alarm.day.isBefore(last))
          WakeCall.of(
            alarm,
            roster: _store.roster.value,
            settings: settings,
            code: codes[settings.thing],
          ),
    ];
  }

  /// Gives the phone the alarms as they are now, and hears how it is doing.
  Future<void> handIn() => _lock.synchronized(() async {
    final state = await _watch.phone.state();
    if (state == null || isClosed) return;
    final before = missions;
    phone.value = state;
    // Only now it is known what the phone notices.
    if (!listEquals(before, missions)) _work();
    // A roster that could not be read this time is not an empty one.
    if (!_store.isReadable) return;
    if (!isOn.value && state.set.isEmpty) return;
    final set = await _watch.phone.set(
      isOn.value ? _calls : const [],
      reports: false,
    );
    if (set != null && !isClosed) phone.value = state.withSet(set);
  });

  /// Has this phone ring from now on, asking for leave where it has none yet.
  Future<void> turnOn() async {
    isOn.value = true;
    _keep();
    await ask();
  }

  /// Has it ring no more, whatever the roster says.
  Future<void> turnOff() async {
    isOn.value = false;
    _keep();
    await handIn();
  }

  /// Asks for leave to ring as far as the phone asks people at all. What it
  /// was refused before is only to be had in the phone's settings.
  Future<void> ask() async {
    final state = phone.value;
    if (state != null && !state.notifies) {
      try {
        await _askForNotices();
      } catch (_) {
        // Then it says so where the phone is looked over.
      }
    }
    if (state?.isAllowed == null) await _watch.phone.ask();
    await handIn();
  }

  void saveCode(WakeThing thing, String code) {
    codes[thing] = code;
    _keep();
    _follow();
  }

  void _keep() => unawaited(
    _store.box
        .write(_key, {
          'isOn': isOn.value,
          'codes': {
            for (final MapEntry(:key, :value) in codes.entries) key.code: value,
          },
        })
        .catchError((_) {}),
  );
}
