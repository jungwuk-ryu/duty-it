import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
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
  }) : watch = watch ?? WakeWatch.app,
       _askForNotices = askForNotices ?? Permission.notification.request;

  /// Every build has them, unless it is made with `WAKE_ALARMS=false`.
  /// `android/app/build.gradle.kts` goes by the same name.
  static const isBuiltIn = bool.fromEnvironment(
    'WAKE_ALARMS',
    defaultValue: true,
  );

  static WakeKeeper? get current =>
      Get.isRegistered<WakeKeeper>() ? Get.find<WakeKeeper>() : null;

  final DutyStore _store;

  /// What rings right now and what has rung, with the phone it does so on.
  final WakeWatch watch;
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

  /// What became of those that rang, as [watch] has it.
  final records = <WakeRecord>[].obs;

  /// Whether somebody wants this very phone to ring. Their other devices make
  /// no sound for that.
  final isOn = false.obs;

  /// Whether somebody here has seen to the alarms, or waved them away. Then
  /// they are offered no more.
  final isSettled = false.obs;

  /// The alarm the phone's own clock was given one for as well.
  final inClock = RxnString();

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
  bool _reports = false;
  bool _hasToldReports = false;

  /// Whether the account is waiting to hear that they got up. The phone tells
  /// it then also with the app closed.
  bool get reports => _reports;
  set reports(bool value) {
    if (value == _reports) return;
    _reports = value;
    _schedule();
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    final kept = _store.box.read<Map<String, dynamic>>(_key) ?? const {};
    isOn.value = kept['isOn'] == true;
    isSettled.value = isOn.value || kept['isSettled'] == true;
    inClock.value = kept['inClock'] as String?;
    codes.value = {
      if (kept['codes'] case final Map<String, dynamic> known)
        for (final MapEntry(:key, :value) in known.entries)
          if (value is String) WakeThing.fromCode(key): value,
    };
    _work();
    watch.records.addListener(_remember);
    _remember();
    _workers.add(ever(_store.revision, (_) => _follow()));
    unawaited(look());
    _schedule();
  }

  void _remember() => records.value = watch.records.value;

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    watch.records.removeListener(_remember);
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
    final maySee = !(phone.value?.asksForCamera ?? false);
    return [
      WakeMission.duty,
      WakeMission.drip,
      if (senses.contains('motion')) WakeMission.walk,
      if (senses.contains('light') && maySee) WakeMission.light,
      if (senses.contains('code') &&
          maySee &&
          codes[_store.wake.value.thing] != null)
        WakeMission.scan,
    ];
  }

  /// Those there are to choose from here, also where something is to be seen
  /// to before the phone is able to give them.
  List<WakeMission> get offered {
    final senses = phone.value?.senses ?? const {};
    return [
      if (senses.contains('code')) WakeMission.scan,
      WakeMission.duty,
      if (senses.contains('light')) WakeMission.light,
      if (senses.contains('motion')) WakeMission.walk,
      WakeMission.drip,
      WakeMission.mix,
    ];
  }

  /// How far this phone is from ringing. Null while it has told nothing, and
  /// where there are no alarms of ours.
  WakeStanding? get standing => phone.value?.standing(isOn: isOn.value);

  /// What keeps this phone from ringing as it was asked to.
  WakeTrouble? get trouble => standing == WakeStanding.refused
      ? WakeTrouble.of(phone.value!, isIPhone: isIPhone)
      : null;

  /// The phone looked over, null while it has told nothing.
  WakeCheck? get check => switch (phone.value) {
    null => null,
    final phone => WakeCheck.of(
      phone,
      isOn: isOn.value,
      rings: isOn.value ? [for (final call in _calls) ...call.rings] : const [],
      records: records,
      now: _now().toUtc(),
      isIPhone: isIPhone,
    ),
  };

  static bool get isIPhone => defaultTargetPlatform == TargetPlatform.iOS;

  /// Whether an alarm is going to be heard, be it late, or without a page.
  bool get isHeard => switch (standing) {
    WakeStanding.on => true,
    WakeStanding.refused => !trouble!.isSilent,
    _ => false,
  };

  /// Korea's wall clock.
  DateTime readNow() => _now().toUtc().seoulWallTime;

  DateTime get _today => AppUtils.calendarDay(readNow());

  void _work() {
    // Last night's still have their backups to ring.
    final from = _today.subtract(const Duration(days: 1));
    plan.value = _planOf(_store.wake.value, from, days: 400);
  }

  WakePlan _planOf(WakeSettings settings, DateTime from, {required int days}) =>
      WakePlan.of(
        _store.roster.value,
        timing: _store.timing.value,
        settings: settings,
        days: _store.wakeDays,
        from: from,
        to: from.add(Duration(days: days)),
        missions: missions,
      );

  /// The alarm [key], or what it would be, were those of its kind turned on.
  WakeAlarm? alarmOf(String key) {
    WakeAlarm? find(WakePlan plan) =>
        plan.alarms.where((alarm) => alarm.key == key).firstOrNull;
    final day = AppUtils.parseIsoDate(key.split(':').first);
    return find(plan.value) ??
        (day == null
            ? null
            : find(
                _planOf(
                  _store.wake.value.copyWith(
                    dayOn: true,
                    eveningOn: true,
                    nightOn: true,
                    napOn: true,
                    afterNightOn: true,
                    educationOn: true,
                  ),
                  day,
                  days: 1,
                ),
              ));
  }

  /// Has turning [alarm] off take a mission, or no longer. Only what differs
  /// from the rule for all days is kept, so that the rest follows the rule.
  void toggleMission(WakeAlarm alarm) {
    final uses = alarm.mission == null;
    final usual = WakePlan.takesMission(
      alarm.shift,
      alarm.hard,
      _store.wake.value.missionDays,
    );
    _store.setAlarmMission(alarm.day, uses == usual ? null : uses);
  }

  List<WakeCall> get _calls {
    final last = _today.add(_ahead);
    return [
      for (final alarm in plan.value.alarms)
        if (!alarm.isSkipped && alarm.day.isBefore(last)) _callOf(alarm),
    ];
  }

  WakeCall _callOf(WakeAlarm alarm) {
    final settings = _store.wake.value;
    return WakeCall.of(
      alarm,
      roster: _store.roster.value,
      settings: settings,
      code: codes[settings.thing],
      isReported: _reports,
    );
  }

  /// iPhone and iPad: has the alarm [key] of [at] ring once more for who has
  /// not answered, because of [words]. Android does so before the app hears.
  /// False where it does not ring here.
  Future<bool> ringAgain(String key, DateTime at, String words) async {
    // One that has moved since rings by itself.
    final alarm = plan.value.alarms
        .where(
          (alarm) =>
              alarm.key == key &&
              alarm.ringsAt.seoulInstant.isAtSameMomentAs(at),
        )
        .firstOrNull;
    if (alarm == null) return false;
    // Right after the start the phone has not told yet how it is doing.
    if (phone.value == null) await handIn();
    if (!(phone.value?.canRing ?? false)) return false;
    await watch.phone.again(_callOf(alarm), words);
    return true;
  }

  /// Takes in what the phone told. Only then it is known what it notices: tells
  /// whether that changes the alarms.
  bool _learn(WakePhoneState state) {
    final before = missions;
    phone.value = state;
    if (listEquals(before, missions)) return false;
    _work();
    return true;
  }

  /// Gives the phone the alarms as they are now, and hears how it is doing.
  Future<void> handIn() => _lock.synchronized(() async {
    final state = await watch.phone.state();
    if (state == null || isClosed) return;
    _learn(state);
    // A roster that could not be read this time is not an empty one.
    if (!_store.isReadable) return;
    // A tablet is only ever asked to ring where the phone got no answer, and
    // the account waits for one from there as well.
    final isAsked = standing == WakeStanding.timesOnly;
    final reports = _reports && (isOn.value || isAsked);
    if (!isOn.value && state.set.isEmpty && reports == _hasToldReports) return;
    _hasToldReports = reports;
    final set = await watch.phone.set(
      isOn.value ? _calls : const [],
      reports: reports,
    );
    if (set != null && !isClosed) phone.value = state.withSet(set);
  });

  /// Done once the phone has the alarms as they are now.
  Future<void> settle() {
    if (phone.value != null && !(_timer?.isActive ?? false)) {
      return _lock.synchronized(() async {});
    }
    _timer?.cancel();
    return handIn();
  }

  /// Hears how the phone is doing. Nobody tells when somebody turns its volume
  /// down.
  Future<void> look() async {
    if (_lock.locked) return;
    final state = await watch.phone.state();
    if (state == null || isClosed || _lock.locked) return;
    if (_learn(state)) _schedule();
  }

  /// Has this phone ring from now on, asking for leave where it has none yet.
  Future<void> turnOn() async {
    isOn.value = isSettled.value = true;
    _keep();
    await ask();
  }

  /// Nobody is asked twice, unless they take that back.
  void waveAway([bool isAway = true]) {
    isSettled.value = isAway || isOn.value;
    _keep();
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
    if (state?.isAllowed == null) await watch.phone.ask();
    await handIn();
  }

  /// Rings in a moment, for the ear. Tells when, or null where the phone does
  /// not let it.
  Future<DateTime?> tryOut() async {
    await ask();
    if (phone.value?.isAllowed != true) return null;
    final call = WakeCall.trial(_now());
    await watch.phone.add(call);
    return call.rings.first;
  }

  /// Does what is asked for, or leads to where the phone has it done.
  Future<void> mend(WakeFix fix) async {
    switch (fix) {
      case WakeFix.turnOn:
        await turnOn();
      case WakeFix.handIn:
        await handIn();
      case WakeFix.tryOut:
        await tryOut();
      case _:
        await watch.phone.openSettings(fix.page!);
    }
  }

  /// Android: has the phone's own clock ring as well, [at] a little after
  /// [alarm].
  Future<void> setClock(WakeAlarm alarm, DateTime at) async {
    final minute = at.hour * 60 + at.minute;
    if (!await watch.phone.setClock(minute, alarm.label)) return;
    inClock.value = alarm.key;
    _keep();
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
          if (isSettled.value) 'isSettled': true,
          'inClock': ?inClock.value,
          'codes': {
            for (final MapEntry(:key, :value) in codes.entries) key.code: value,
          },
        })
        .catchError((_) {}),
  );
}
