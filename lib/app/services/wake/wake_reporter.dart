import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/login_device.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

/// Tells the account what this phone is going to ring, and that they got up,
/// so that somebody can help where no answer comes. No alarm waits for that:
/// the phone rings by itself, with or without a server.
class WakeReporter extends GetxService with WidgetsBindingObserver {
  WakeReporter({
    required this._store,
    required this._keeper,
    required this._sync,
    required this._api,
    required this._isOffered,
    required this._currentUid,
    required this._authChanges,
    this._readDevice = LoginDevice.read,
    this._now = DateTime.now,
  });

  factory WakeReporter.firebase({
    required DutyStore store,
    required WakeKeeper keeper,
    required DutySyncService sync,
  }) {
    final auth = FirebaseAuth.instance;
    return WakeReporter(
      store: store,
      keeper: keeper,
      sync: sync,
      api: WakeApi(Get.find<ApiClient>()),
      isOffered: () => Get.find<AuthService>().listsDevices,
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
    );
  }

  static WakeReporter? get current =>
      Get.isRegistered<WakeReporter>() ? Get.find<WakeReporter>() : null;

  /// The phone that rings for this device, which never does by itself, such as
  /// a tablet. Null where none does, and on a phone. To be read in an `Obx`.
  static AccountPhone? get ringer {
    final reporter = current;
    if (reporter?._keeper.standing != WakeStanding.timesOnly) return null;
    final phone = reporter!.account.value?.phone;
    return phone != null && phone.isOn ? phone : null;
  }

  final DutyStore _store;
  final WakeKeeper _keeper;
  final DutySyncService _sync;
  final WakeApi _api;
  final bool Function() _isOffered;
  final String? Function() _currentUid;
  final Stream<String?> _authChanges;
  final Future<LoginDevice?> Function() _readDevice;
  final DateTime Function() _now;

  /// What the account knows, as far as this device has asked. A tablet also
  /// has it from the last time, for when there is no line.
  final account = Rxn<AccountAlarms>();

  /// Whether they have a tablet that could ring where their phone gets no
  /// answer. Null while nobody has looked.
  final hasTablet = RxnBool();

  static const _key = 'local/wakeLine';
  static const _accountKey = 'local/wakeAccount';

  /// The server takes no more at once, and none further ahead than 62 days by
  /// its own clock. It turns down the whole list for a single one.
  static const _most = 100;
  static const _ahead = Duration(days: 61);

  /// How long an alarm stays with the account after it rang.
  static const _recent = Duration(hours: 12);

  /// The first tries after the line broke. An answer is worth most while
  /// somebody is about to be called.
  static const _waits = [5, 10, 20, 40, 60];
  static const _urgentFor = Duration(hours: 1);

  final _lock = Lock();
  final _workers = <Worker>[];
  StreamSubscription<String?>? _authSubscription;
  String? _uid;
  Timer? _retry;
  Timer? _syncing;
  int _failures = 0;

  /// The server knows devices by name, and still nothing of alarms.
  bool _isMissing = false;

  /// What this phone told the signed-in account last.
  ({DateTime at, int count})? _told;
  List<AccountAlarm>? _toldAlarms;
  List<(String, bool)>? _toldItems;
  final _answered = <AccountAlarm>{};

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _uid = _currentUid();
    _recall();
    _sync.onEven = _onEven;
    final phone = _keeper.watch.phone
      ..onAwake = _onAwake
      ..onSync = follow;
    unawaited(phone.ready());
    _authSubscription = _authChanges.listen((_) => _checkAccount());
    _workers.addAll([
      ever(_keeper.isOn, (_) => _syncSoon()),
      ever(_keeper.phone, (_) => _followCheck()),
      ever(_keeper.records, (_) => unawaited(answer())),
    ]);
  }

  @override
  void onReady() {
    super.onReady();
    if (!isClosed) unawaited(answer());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    if (_sync.onEven == _onEven) _sync.onEven = null;
    final phone = _keeper.watch.phone;
    if (phone.onAwake == _onAwake) phone.onAwake = null;
    if (phone.onSync == follow) phone.onSync = null;
    for (final worker in _workers) {
      worker.dispose();
    }
    _retry?.cancel();
    _syncing?.cancel();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _checkAccount();
    unawaited(answer());
    // A push that says so may have got lost.
    if (_isExpecting) unawaited(look());
  }

  void _checkAccount() {
    final uid = _currentUid();
    if (isClosed || uid == _uid) return;
    _uid = uid;
    _isMissing = false;
    _failures = 0;
    _retry?.cancel();
    _forget();
  }

  void _recall() {
    final kept = _store.box.read<Map<String, dynamic>>(_key);
    if (kept
        case {
          'owner': final String owner,
          'at': final int at,
          'count': final int count,
        }
        when owner == _uid) {
      _told = (
        at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
        count: count,
      );
    } else if (kept != null) {
      _forget();
    }
    final seen = _store.box.read<Map<String, dynamic>>(_accountKey);
    if (seen
        case {
          'owner': final String owner,
          'account': final Map<String, dynamic> alarms,
        }
        when owner == _uid) {
      account.value = AccountAlarms.fromValue(alarms);
    } else if (seen != null) {
      _forget();
    }
    _keeper.reports = _told != null || account.value != null;
  }

  void _forget() {
    _told = null;
    _toldAlarms = null;
    _toldItems = null;
    _answered.clear();
    account.value = null;
    hasTablet.value = null;
    _keeper.reports = false;
    for (final key in const [_key, _accountKey]) {
      unawaited(_store.box.remove(key).catchError((_) {}));
    }
  }

  void _remember(String uid, AlarmReport report) {
    _told = (at: report.sentAt, count: report.alarms.length);
    _toldAlarms = report.alarms;
    _toldItems = _pairsOf(report.items);
    unawaited(
      _store.box
          .write(_key, {
            'owner': uid,
            'at': report.sentAt.millisecondsSinceEpoch,
            'count': report.alarms.length,
          })
          .catchError((_) {}),
    );
  }

  void _onEven() => unawaited(report());
  void _onAwake() => unawaited(look());

  /// All goes out behind a sync, which tells how much of the roster this phone
  /// knows.
  void _syncSoon() {
    if (isClosed || _uid == null) return;
    _syncing?.cancel();
    _syncing = Timer(const Duration(seconds: 2), () {
      unawaited(_sync.sync());
    });
  }

  /// The account hears of a phone that got quiet, not of every percent of its
  /// battery.
  void _followCheck() {
    final told = _toldItems;
    if (told != null && !listEquals(_pairsOf(_items), told)) _syncSoon();
  }

  static List<(String, bool)> _pairsOf(List<AccountCheckItem> items) => [
    for (final item in items) (item.name, item.isOk),
  ];

  List<AccountCheckItem> get _items => switch (_keeper.standing) {
    // Also where it may not ring: the account is there for just that.
    WakeStanding.on || WakeStanding.refused => [
      for (final point in _keeper.check?.points ?? const [])
        AccountCheckItem.of(point),
    ],
    _ => const [],
  };

  /// Those to come, and those of the last hours, of which the account may have
  /// another time.
  List<AccountAlarm> get _alarms {
    final now = _now().toUtc();
    final (first, last) = (now.subtract(_recent), now.add(_ahead));
    return [
      for (final alarm in _keeper.plan.value.alarms)
        if (!alarm.isSkipped)
          if (alarm.ringsAt.seoulInstant case final at
              when at.isAfter(first) && at.isBefore(last))
            ?AccountAlarm.of(alarm.key, at),
    ].take(_most).toList();
  }

  bool get _canAsk => _uid != null && _isOffered() && !_isMissing;

  /// Has this phone ring by what was changed on another device, also while the
  /// app is not to be seen, and lets the account know that it does.
  Future<void> follow() async {
    await _sync.sync();
    await _keeper.settle();
    // The sync has set a report off, unless there was no line.
    await _lock.synchronized(() async {});
  }

  /// Hands in what this phone rings, or asks what another one does where this
  /// device never will.
  Future<void> report() => _lock.synchronized(() async {
    final uid = _uid;
    if (uid == null || !_canAsk || _store.records.owner != uid) return;
    // The account hears only what the phone has been given.
    await _keeper.settle();
    if (isClosed || _uid != uid) return;
    switch (_keeper.standing) {
      case WakeStanding.on || WakeStanding.refused:
        await _handIn(uid, _alarms, _items);
      case WakeStanding.off:
        if (await _isInCharge(uid)) await _handIn(uid, const [], const []);
      case WakeStanding.timesOnly:
        await _ask(uid);
      case null:
    }
  });

  Future<void> _handIn(
    String uid,
    List<AccountAlarm> alarms,
    List<AccountCheckItem> items,
  ) async {
    final list = AlarmReport(
      cursor: _store.records.cursor,
      sentAt: _now().toUtc(),
      alarms: alarms,
      items: items,
    );
    final result = await _api.handIn(list);
    if (isClosed || _uid != uid) return;
    switch (result) {
      case RequestSuccess():
        _failures = 0;
        final isNew = !listEquals(alarms, _toldAlarms);
        _remember(uid, list);
        _keeper.reports = alarms.isNotEmpty;
        // An answer may have come before the time it was for.
        if (isNew) _answered.clear();
        await _answer(uid, again: isNew);
      case final RequestFail failure when WakeApi.isUnknown(failure):
        _giveUp();
      case final RequestFail failure:
        if (WakeApi.mayWorkLater(failure)) _planRetry(report);
    }
  }

  /// Whether the account still goes by this phone, which rings no more.
  /// Another one of theirs may have taken over.
  Future<bool> _isInCharge(String uid) async {
    final told = _told;
    if (told == null || told.count == 0) return false;
    final result = await _api.alarms();
    final device = await _readDevice();
    if (isClosed || _uid != uid || result is! RequestSuccess<AccountAlarms>) {
      return false;
    }
    final phone = result.data.phone;
    final isOther =
        phone == null ||
        phone.isIPhone != (device?.platform == 'IPHONE') ||
        (phone.name != device?.name &&
            phone.confirmedAt.isAfter(told.at.add(const Duration(minutes: 2))));
    if (isOther) _forget();
    return !isOther;
  }

  /// Tells the account that they got up, for every alarm it has not heard of.
  Future<void> answer() => _lock.synchronized(() async {
    final uid = _uid;
    if (uid != null && _canAsk && _keeper.reports) await _answer(uid);
  });

  Future<void> _answer(String uid, {bool again = false}) async {
    final now = _now().toUtc();
    for (final record in [..._keeper.records]) {
      final alarm = AccountAlarm.answered(record);
      if (alarm == null || _answered.contains(alarm)) continue;
      final age = now.difference(alarm.awakeAt!);
      final isDue = record.isSent
          ? again && age < _recent
          : age < const Duration(days: 1);
      if (!isDue) continue;
      final result = await _api.answer(alarm);
      if (isClosed || _uid != uid) return;
      if (result case final RequestFail failure) {
        if (WakeApi.isUnknown(failure)) return _giveUp();
        if (WakeApi.mayWorkLater(failure)) {
          if (age < _urgentFor) _planRetry(answer);
          return;
        }
      }
      // What the server turns down once it always will.
      _failures = 0;
      _answered.add(alarm);
      if (!record.isSent) unawaited(_keeper.watch.phone.markSent(record));
    }
  }

  void _planRetry(Future<void> Function() again) {
    if (_failures >= 20) return;
    final wait = _waits[_failures.clamp(0, _waits.length - 1).toInt()];
    _failures++;
    _retry?.cancel();
    _retry = Timer(Duration(seconds: wait), () => unawaited(again()));
  }

  /// The next start of the app asks again.
  void _giveUp() {
    _isMissing = true;
    _forget();
  }

  /// An alarm of this phone that nobody has answered here, around now.
  bool get _isExpecting {
    if (_keeper.watch.ringing.value != null) return true;
    if (!_keeper.isOn.value) return false;
    final now = _now().toUtc();
    return _alarms.any(
      (alarm) =>
          alarm.ringsAt.isAfter(now.subtract(const Duration(hours: 1))) &&
          alarm.ringsAt.isBefore(now.add(_recent)) &&
          !_hasAnswer(alarm),
    );
  }

  bool _hasAnswer(AccountAlarm alarm) => _keeper.records.any(
    (record) =>
        record.key == alarm.key &&
        record.offAt != null &&
        record.at.isAtSameMomentAs(alarm.ringsAt),
  );

  /// Reads what the account knows, and has quiet what they turned off
  /// elsewhere: once up is up on all of their devices.
  Future<void> look() => _lock.synchronized(() async {
    final uid = _uid;
    if (uid != null && _canAsk) await _ask(uid);
  });

  Future<void> _ask(String uid) async {
    final result = await _api.alarms();
    if (isClosed || _uid != uid) return;
    switch (result) {
      case RequestSuccess(:final data):
        account.value = data;
        if (_keeper.standing == WakeStanding.timesOnly) {
          _keeper.reports = true;
          unawaited(
            _store.box
                .write(_accountKey, {'owner': uid, 'account': data.toValue()})
                .catchError((_) {}),
          );
        }
        for (final alarm in data.alarms) {
          if (alarm.awakeAt != null && _ringsHere(alarm)) {
            await _keeper.watch.phone.off(alarm.key, isKnown: true);
          }
        }
      case final RequestFail failure:
        if (WakeApi.isUnknown(failure)) _giveUp();
    }
  }

  /// Looks for a tablet among the devices of the account.
  Future<void> findTablet() async {
    final uid = _uid;
    if (uid == null || !_canAsk) return;
    final result = await _api.devices();
    if (isClosed || _uid != uid) return;
    if (result case RequestSuccess(:final data)) {
      hasTablet.value = data.any((device) => device.isTablet);
    }
  }

  bool _ringsHere(AccountAlarm alarm) {
    if (_hasAnswer(alarm)) return false;
    if (_keeper.watch.ringing.value?.call
        case WakeCall(:final key, :final rings)
        when key == alarm.key && rings.first.isAtSameMomentAs(alarm.ringsAt)) {
      return true;
    }
    return _keeper.isOn.value && _alarms.any(alarm.isSameAs);
  }
}
