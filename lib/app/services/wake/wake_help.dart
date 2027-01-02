import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/phone_call.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/core/wake/wake_candidate.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Why somebody could not be asked, or told yes.
enum HelpFailure {
  /// They are no friend any more, or took back what they asked for.
  gone,

  /// I blocked them myself.
  blocked,

  /// It may work in a while.
  failed,
}

/// Keeps who would call when this account does not get up, and who asked the
/// same of it. The server does the asking and the telling, but it knows no
/// phone numbers: the one to call is on this phone alone.
class WakeHelp extends GetxService with WidgetsBindingObserver {
  WakeHelp({
    required this._store,
    required this._api,
    required this._isOffered,
    required this._currentUid,
    required this._authChanges,
    this._now = DateTime.now,
  });

  factory WakeHelp.firebase(DutyStore store) {
    final auth = FirebaseAuth.instance;
    return WakeHelp(
      store: store,
      api: WakeApi(Get.find<ApiClient>()),
      isOffered: () => Get.find<AuthService>().listsDevices,
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
    );
  }

  static WakeHelp? get current =>
      Get.isRegistered<WakeHelp>() ? Get.find<WakeHelp>() : null;

  static const _key = 'local/wakePeople';
  static const _missingKey = 'local/wakeMissing';
  static const _contactPrefix = 'local/wakeContact/';
  static const _staleAfter = Duration(minutes: 1);

  final DutyStore _store;
  final WakeApi _api;
  final bool Function() _isOffered;
  final String? Function() _currentUid;
  final Stream<String?> _authChanges;
  final DateTime Function() _now;

  /// The server knows of waking each other, as far as it is known.
  final isOffered = false.obs;
  final isSignedIn = false.obs;

  /// Who would call me. Null for nobody, and until the server was asked.
  final helper = Rxn<WakeHelper>();

  /// Those who asked me: first whoever needs a call now, then those waiting
  /// for an answer.
  final requests = Rx<List<WakeRequest>>(const []);

  /// Where to call them, by the number of the request.
  final contacts = Rx<Map<int, WakeContact>>(const {});

  /// When the server last told all of it, null until it did.
  final at = Rxn<DateTime>();

  /// The server could not be asked the last time. What is there is from
  /// before.
  final isBehind = false.obs;

  /// Whom there is something to do about at [now]: whoever waits for an
  /// answer, and whoever needs a call.
  List<(WakeRequest, WakeContact?)> waitingAt(DateTime now) => [
    for (final it in requests.value)
      if (!it.isAccepted || it.isUrgentAt(now)) (it, contacts.value[it.id]),
  ];

  /// Whom I could ask at [now], by the clock in Korea: those first who are the
  /// most likely to be up on the next early morning.
  List<WakeCandidate> candidatesAt(DateTime now) {
    final friends = FriendService.current;
    final book = friends?.book.value ?? const FriendBook();
    final alarm = WakeKeeper.current?.plan.value.nextMorning(now);
    final month = alarm == null
        ? null
        : DateTime.utc(alarm.day.year, alarm.day.month);
    return WakeCandidate.among(
      today: AppUtils.calendarDay(now),
      alarm: alarm,
      friends: book.friends,
      rosters: book.rosters,
      groups: book.groups,
      wards: [
        for (final keeper in friends?.wards.all ?? const <WardKeeper>[])
          if (keeper.ward case final ward?)
            (ward, keeper.rosters.value[month]?.people ?? const []),
      ],
    );
  }

  final undo = UndoWindow();

  StreamSubscription<String?>? _authSubscription;
  String? _uid;
  bool _isMissing = false;
  Future<void>? _running;

  /// Counts what was changed here, which an answer from before knows nothing
  /// of.
  int _changes = 0;

  /// All that the server has, also what was just turned down while it does
  /// not know.
  List<WakeRequest> _requests = const [];
  final _declining = <int>{};

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _uid = _currentUid();
    _isMissing = _store.box.read<bool>(_missingKey) ?? false;
    _recall();
    _authSubscription = _authChanges.listen((_) => _checkAccount());
    unawaited(check());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    undo.dispose();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _checkAccount();
    // Of the first one a push tells.
    if (_knowsSomebody) unawaited(refreshIfOld());
  }

  bool get _knowsSomebody => helper.value != null || _requests.isNotEmpty;

  void _checkAccount() {
    final uid = _currentUid();
    if (isClosed || uid == _uid) return;
    _uid = uid;
    _changes++;
    _recall();
    unawaited(check());
  }

  // ---------- What is kept on the phone ----------

  /// Shows what was kept for the account that is signed in. With it the number
  /// to call is there at once, whatever the line is like.
  void _recall() {
    final uid = _uid;
    isSignedIn.value = uid != null;
    helper.value = null;
    at.value = null;
    isBehind.value = false;
    _requests = const [];
    _declining.clear();
    _readContacts();
    final kept = _store.box.read<Map<String, dynamic>>(_key);
    if (kept != null) {
      try {
        if (uid == null || kept['owner'] != uid) throw const FormatException();
        _requests = ServerValue.list(kept['requests'], WakeRequest.fromValue);
        helper.value = switch (kept['helper']) {
          final Map<String, dynamic> helper => WakeHelper.fromValue(helper),
          _ => null,
        };
        at.value = DateTime.fromMillisecondsSinceEpoch(kept['at'] as int);
      } catch (_) {
        // Somebody else's, or written by another version.
        unawaited(_store.box.remove(_key).catchError((_) {}));
      }
    }
    _show();
  }

  void _keep() {
    final (uid, at) = (_uid, this.at.value);
    if (uid == null || at == null) return;
    unawaited(
      _store.box
          .write(_key, {
            'owner': uid,
            'helper': helper.value?.toValue(),
            'requests': [for (final request in _requests) request.toValue()],
            'at': at.millisecondsSinceEpoch,
          })
          .catchError((_) {}),
    );
  }

  Iterable<(String key, int id)> get _contactKeys => [
    for (final key in _store.box.keys)
      if (key.startsWith(_contactPrefix))
        if (int.tryParse(key.substring(_contactPrefix.length)) case final id?)
          (key, id),
  ];

  /// Numbers are for the account they were put down with. They outlast its
  /// signing out, but not that somebody else signs in here.
  void _readContacts() {
    final uid = _uid;
    final next = <int, WakeContact>{};
    var isLess = false;
    for (final (key, id) in _contactKeys) {
      switch (_store.box.read<Map<String, dynamic>>(key)) {
        case {'p': final String number, 'o': final String owner} && final kept
            when uid == null || owner == uid:
          if (uid != null) {
            next[id] = WakeContact(name: kept['n'] as String?, number: number);
          }
        case _:
          _store.box.removeInMemory(key);
          isLess = true;
      }
    }
    if (isLess) unawaited(_store.box.save().catchError((_) {}));
    contacts.value = next;
  }

  /// Has [contact] called for the request [id] from now on, or nobody yet.
  void saveContact(int id, WakeContact? contact) {
    final uid = _uid;
    if (uid == null) return;
    final key = '$_contactPrefix$id';
    if (contact == null) {
      _store.box.removeInMemory(key);
    } else {
      _store.box.writeInMemory(key, {
        'n': ?contact.name,
        'p': contact.number,
        // For the button in a notification, which has to do without the app.
        't': ?PhoneCall.dialable(contact.number),
        'o': uid,
      });
    }
    unawaited(_store.box.save().catchError((_) {}));
    contacts.value = {
      for (final MapEntry(key: other, :value) in contacts.value.entries)
        if (other != id) other: value,
      id: ?contact,
    };
  }

  /// Nobody's number stays longer than what it was put down for.
  void _dropContacts() {
    final listed = {for (final request in _requests) request.id};
    for (final id in [...contacts.value.keys]) {
      if (!listed.contains(id)) saveContact(id, null);
    }
  }

  /// The account is gone for good, and all that was put down for it.
  void forgetAccount() {
    for (final (key, _) in _contactKeys) {
      _store.box.removeInMemory(key);
    }
    _store.box.removeInMemory(_key);
    unawaited(_store.box.save().catchError((_) {}));
  }

  // ---------- What the server says ----------

  /// Whether there is anything to ask the server for. One that knows nothing
  /// of it is asked again each time the app starts.
  Future<void> check() async {
    isOffered.value = _isOffered() && !_isMissing;
    if (_isForPeople || _knowsSomebody) await refresh();
  }

  /// Those who have a page for friends, beside their roster or before it.
  bool get _isForPeople => switch (_store.settings.value.role) {
    DutyRole.nurse || DutyRole.waiting => true,
    _ => false,
  };

  /// How long the server waits before it says that there is no answer.
  static const _noAnswerAfter = Duration(minutes: 10);

  /// Takes in what a [push] tells. It is newer than what is kept, and there is
  /// not always a line to ask by.
  void hear(Map<String, dynamic> push) {
    _changes++;
    if (push case {
      'type': 'wake_no_answer',
      'requestId': final requestId,
      'ringsAt': final ringsAt,
    }) {
      final id = int.tryParse('$requestId');
      final at = int.tryParse('$ringsAt');
      if (at != null) {
        final until = DateTime.fromMillisecondsSinceEpoch(
          at,
          isUtc: true,
        ).add(_noAnswerAfter);
        _requests = [
          for (final it in _requests) it.id == id ? it.alerted(until) : it,
        ];
        _show();
        _keep();
      }
    }
    unawaited(refresh());
  }

  Future<void> refreshIfOld() async {
    final at = this.at.value;
    if (at != null && _now().difference(at).abs() < _staleAfter) return;
    await refresh();
  }

  /// Asks the server for everything. Calls made meanwhile share the answer.
  Future<void> refresh() =>
      _running ??= _refresh().whenComplete(() => _running = null);

  Future<void> _refresh() async {
    while (!isClosed) {
      final uid = _uid;
      if (uid == null || !_isOffered()) return;
      final changes = _changes;
      final (helper, requests) = await (_api.helper(), _api.requests()).wait;
      if (isClosed) return;
      // An answer from before a change would undo it on the screen.
      if (uid != _uid || changes != _changes) continue;
      if (helper case final RequestFail failure
          when WakeApi.isUnknown(failure)) {
        return _learn(isMissing: true);
      }
      isBehind.value = helper is RequestFail || requests is RequestFail;
      if (helper case RequestSuccess(:final data)) {
        _learn(isMissing: false);
        this.helper.value = data;
      }
      if (requests case RequestSuccess(:final data)) {
        _requests = data;
        _dropContacts();
        _show();
      }
      if (!isBehind.value) at.value = _now();
      _keep();
      return;
    }
  }

  /// Remembers whether the server has come to it, so that nothing shows for a
  /// moment at each start that goes away again.
  void _learn({required bool isMissing}) {
    isOffered.value = !isMissing;
    if (isMissing == _isMissing) return;
    _isMissing = isMissing;
    unawaited(_store.box.write(_missingKey, isMissing).catchError((_) {}));
  }

  void _show() {
    final now = _now();
    final shown = [
      for (final request in _requests)
        if (!_declining.contains(request.id)) request,
    ];
    requests.value = [
      for (final it in shown)
        if (it.isUrgentAt(now)) it,
      for (final it in shown)
        if (!it.isUrgentAt(now) && !it.isAccepted) it,
      for (final it in shown)
        if (!it.isUrgentAt(now) && it.isAccepted) it,
    ];
  }

  // ---------- Asking somebody ----------

  /// Asks [person] to call me, in place of whoever was asked before.
  Future<HelpFailure?> ask(WakePerson person) async {
    final uid = _uid;
    final result = await _api.askForHelp(person);
    if (isClosed || uid != _uid) return HelpFailure.failed;
    switch (result) {
      case RequestSuccess(:final data):
        _changes++;
        helper.value = data;
        _keep();
        return null;
      case final RequestFail failure:
        return _failureOf(failure);
    }
  }

  /// Asks nobody any more. Whoever was asked hears nothing of it.
  Future<HelpFailure?> drop() async {
    final uid = _uid;
    final result = await _api.dropHelper();
    if (isClosed || uid != _uid) return HelpFailure.failed;
    if (result case final RequestFail failure) return _failureOf(failure);
    _changes++;
    helper.value = null;
    _keep();
    return null;
  }

  static HelpFailure _failureOf(RequestFail failure) =>
      switch (failure.response?.statusCode) {
        HttpStatus.notFound => HelpFailure.gone,
        HttpStatus.conflict => HelpFailure.blocked,
        _ => HelpFailure.failed,
      };

  // ---------- Being asked ----------

  void _changeRequests(List<WakeRequest> next) {
    _changes++;
    _requests = next;
    _dropContacts();
    _show();
    _keep();
  }

  Future<HelpFailure?> accept(WakeRequest request) async {
    final uid = _uid;
    final result = await _api.accept(request.id);
    if (isClosed || uid != _uid) return HelpFailure.failed;
    if (result case final RequestFail failure) {
      final why = _failureOf(failure);
      if (why == HelpFailure.gone) _changeRequests(_without(request.id));
      return why;
    }
    _changeRequests([
      for (final it in _requests) it.id == request.id ? it.accepted() : it,
    ]);
    return null;
  }

  /// Says no, or that it is over after a yes. Nobody hears of it for as long
  /// as it can be taken back.
  void decline(WakeRequest request) {
    // Before the next goes: it may be about the same person.
    unawaited(undo.close());
    final uid = _uid;
    _declining.add(request.id);
    _show();
    void comeBack() {
      _declining.remove(request.id);
      if (!isClosed && uid == _uid) _show();
    }

    undo.open(
      send: () async {
        final result = await _api.decline(request.id);
        if (result is RequestFail) return comeBack();
        _declining.remove(request.id);
        if (!isClosed && uid == _uid) _changeRequests(_without(request.id));
      },
      takeBack: comeBack,
    );
  }

  List<WakeRequest> _without(int id) => [
    for (final request in _requests)
      if (request.id != id) request,
  ];

  /// Tells the server what can still be taken back, before the person signs
  /// out.
  Future<void> finish() =>
      undo.close().timeout(const Duration(seconds: 3), onTimeout: () {});
}
