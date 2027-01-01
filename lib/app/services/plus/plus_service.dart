import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/server_answer.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Knows how much the account may use, with and without 듀잇 플러스, as the
/// server last said.
class PlusService extends GetxService with WidgetsBindingObserver {
  PlusService({
    required this._api,
    required this._box,
    required this._isOffered,
    required this._currentUid,
    required this._authChanges,
    this._onChange,
    this._now = DateTime.now,
  });

  factory PlusService.firebase() {
    final auth = FirebaseAuth.instance;
    return PlusService(
      api: Get.find<ApiClient>(),
      box: LocalBox(DutyRecords.boxName),
      isOffered: () => Get.find<AuthService>().listsDevices,
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
      // It answers more often from now on, or not any more.
      onChange: () => unawaited(
        AssistantService.current?.refreshStatus(force: true) ?? Future.value(),
      ),
    );
  }

  static PlusService? get current =>
      Get.isRegistered<PlusService>() ? Get.find<PlusService>() : null;

  final ApiClient _api;
  final LocalBox _box;

  /// Whether the server is one that may have it at all.
  final bool Function() _isOffered;
  final String? Function() _currentUid;
  final Stream<String?> _authChanges;

  /// Is called when 듀잇 플러스 begins or ends for the account.
  final void Function()? _onChange;
  final DateTime Function() _now;

  static const _key = 'local/plus';
  static const _staleAfter = Duration(hours: 1);

  /// Null while the server has nothing of the kind.
  final plans = Rxn<PlusPlans>();

  /// What the account that is signed in has. Null for a guest, and as long as
  /// the server has not said.
  final mine = Rxn<MyPlus>();

  /// Whom [mine] is about. Null for a guest.
  final account = RxnString();
  DateTime? _askedAt;

  /// Counts what was taken over, which an answer from before knows nothing of.
  int _taken = 0;
  Future<void>? _running;
  StreamSubscription<String?>? _authSubscription;

  bool get isSignedIn => account.value != null;

  /// The day in Korea.
  DateTime get today => kstToday(now: _now());

  /// How many items of one's own there is room for; null while nobody knows.
  int? get itemSlots =>
      isSignedIn ? mine.value?.plan.itemSlots : plans.value?.free.itemSlots;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    account.value = _currentUid();
    _recall();
    _authSubscription = _authChanges.listen((_) => _checkAccount());
  }

  @override
  void onReady() {
    super.onReady();
    if (!isClosed) unawaited(check());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _checkAccount();
    if (_askedAt case final at?
        when _now().difference(at).abs() < _staleAfter) {
      return;
    }
    unawaited(check());
  }

  void _checkAccount() {
    final uid = _currentUid();
    if (isClosed || uid == account.value) return;
    // First, so that nobody who follows the account finds what another had.
    mine.value = null;
    account.value = uid;
    unawaited(check());
  }

  void _recall() {
    try {
      final kept = _box.read<Map<String, dynamic>>(_key);
      if (kept == null) return;
      plans.value = PlusPlans.fromValue(kept['plans'] as Map<String, dynamic>);
      if (kept['owner'] != account.value) return;
      if (kept['mine'] case final Map<String, dynamic> value) {
        mine.value = MyPlus.fromValue(value);
      }
    } catch (_) {
      // Written by another version. The server is asked anyway.
    }
  }

  void _keep() {
    final plans = this.plans.value;
    unawaited(
      (plans == null
              ? _box.remove(_key)
              : _box.write(_key, {
                  'plans': plans.toValue(),
                  'owner': account.value,
                  'mine': mine.value?.toValue(),
                }))
          .catchError((_) {}),
    );
  }

  /// Takes over what the server said of [uid] besides, as after a purchase.
  void take(String uid, MyPlus value) {
    if (isClosed || uid != account.value) return;
    _taken++;
    _put(value);
    _keep();
  }

  void _put(MyPlus value) {
    final before = mine.value?.isPlus ?? false;
    mine.value = value;
    if (value.isPlus != before) _onChange?.call();
  }

  /// Asks the server how it stands now. Calls made meanwhile share the answer.
  Future<void> check() =>
      _running ??= _check().whenComplete(() => _running = null);

  Future<void> _check() async {
    while (!isClosed && _isOffered()) {
      final uid = account.value;
      final taken = _taken;
      final (offer, own) = await (
        _api.ask(
          'GET',
          '/v1/plus/plans',
          read: ServerAnswer.one(PlusPlans.fromValue),
        ),
        uid == null
            ? Future.value(null)
            : _api.ask(
                'GET',
                '/v1/plus',
                read: ServerAnswer.one(MyPlus.fromValue),
              ),
      ).wait;
      if (isClosed) return;
      if (uid != account.value || taken != _taken) continue;
      switch (offer) {
        case RequestSuccess(:final data):
          _askedAt = _now();
          plans.value = data;
          if (own case RequestSuccess(:final data)) _put(data);
          _keep();
        // An older server knows of no such page.
        case RequestFail(response: final response?)
            when const {401, 403, 404, 405}.contains(response.statusCode):
          _askedAt = _now();
          plans.value = null;
          mine.value = null;
          _keep();
        case RequestFail():
      }
      return;
    }
  }
}
