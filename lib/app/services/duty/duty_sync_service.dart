import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/duty/duty_meeting.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/server_outage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// How the roster on this phone stands with the account.
enum DutySyncStatus {
  /// The server keeps no rosters yet, so nothing is said about it.
  off,

  /// Nobody is signed in: the roster is on this phone alone.
  phoneOnly,

  /// The account has another roster, and the person has not said yet which to
  /// go on with.
  undecided,
  saving,
  saved,

  /// The account cannot be reached. Changes wait on this phone.
  waiting,
}

/// Something about saving that is worth a line on the screen.
sealed class DutySyncNews {
  const DutySyncNews();
}

/// The account has a roster too: see [DutySyncService.meeting].
final class DutyTwoRosters extends DutySyncNews {
  const DutyTwoRosters();
}

/// The account's roster came onto a phone that had none.
final class DutyRosterArrived extends DutySyncNews {
  const DutyRosterArrived();
}

/// Edits made here gave way to later ones made on another phone.
final class DutyEditsOverruled extends DutySyncNews {
  const DutyEditsOverruled(this.edits);

  final List<DutyOverruled> edits;
}

/// The server answers again, and has the [sent] changes that waited.
final class DutyReconnected extends DutySyncNews {
  const DutyReconnected(this.sent);

  final int sent;
}

/// Keeps the roster on this phone and the one in the account alike, wherever
/// the server offers that.
///
/// Every edit is on this phone first; all this does is pass them on and take
/// in the other phones'. So nothing here ever stands in the way of the
/// calendar, and no trouble with the server signs anyone out.
class DutySyncService extends GetxService with WidgetsBindingObserver {
  DutySyncService({
    required this._store,
    required this._api,
    required this._isOffered,
    required this._currentUid,
    required this._authChanges,
    this._sendPicture,
    this._findOutage = ServerOutage.find,
    this._now = DateTime.now,
    Random? random,
  }) : _random = random ?? Random();

  factory DutySyncService.firebase(
    DutyStore store, {
    required DutyPictureSend sendPicture,
  }) {
    final auth = FirebaseAuth.instance;
    return DutySyncService(
      store: store,
      api: Get.find<ApiClient>(),
      isOffered: () => Get.find<AuthService>().listsDevices,
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
      sendPicture: sendPicture,
    );
  }

  static DutySyncService? get current =>
      Get.isRegistered<DutySyncService>() ? Get.find<DutySyncService>() : null;

  final DutyStore _store;
  final ApiClient _api;
  final bool Function() _isOffered;
  final String? Function() _currentUid;
  final Stream<String?> _authChanges;
  final DutyPictureSend? _sendPicture;
  final Future<ServerOutage> Function() _findOutage;
  final DateTime Function() _now;
  final Random _random;

  DutyRecords get _records => _store.records;

  final status = DutySyncStatus.off.obs;

  /// How many changes the account has not heard of.
  final unsent = 0.obs;

  /// Why the account cannot be reached, once that is known.
  final outage = Rxn<ServerOutage>();

  /// This phone's roster and the account's, until the person has said which to
  /// go on with.
  final meeting = Rxn<DutyMeeting>();

  /// Hears what is worth telling the person.
  void Function(DutySyncNews news)? onNews;

  /// Hears of every time this phone and the account have told each other all
  /// they know, whether or not there was any news.
  void Function()? onEven;

  /// Edits come in strokes: they go out together once the hand rests.
  static const _rest = Duration(seconds: 1);

  /// How long a merge can be taken back before the account hears of it.
  static const undoTime = Duration(seconds: 6);
  static const _longestWait = Duration(minutes: 4);

  StreamSubscription<String?>? _authSubscription;
  String? _uid;

  /// A person opened the app, and the server has not heard of it yet.
  bool _opened = false;

  /// When the server, which knows phones by name, said that it keeps no
  /// rosters. It may have been asked while it was just being renewed.
  DateTime? _turnedAwayAt;

  /// For how long it is taken at its word.
  static const _turnedAwayFor = Duration(minutes: 10);
  Future<void>? _running;
  bool _runsAgain = false;

  /// Attempts since the server last answered.
  int _failures = 0;
  DateTime? _evenAt;
  Timer? _next;
  Timer? _undo;
  DutyCopy? _beforeMerge;
  DutyMeeting? _merged;

  /// Whether a merge can still be taken back.
  bool get _mayUndo => _undo?.isActive ?? false;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _store.onEdit = _edited;
    _uid = _currentUid();
    _authSubscription = _authChanges.listen((_) => _checkAccount());
    _noteKeeper();
    _show();
  }

  @override
  void onReady() {
    super.onReady();
    if (!isClosed) unawaited(sync(opened: true));
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    if (_store.onEdit == _edited) _store.onEdit = null;
    _next?.cancel();
    _undo?.cancel();
    super.onClose();
  }

  void _checkAccount() {
    final uid = _currentUid();
    if (isClosed || uid == _uid) return;
    _uid = uid;
    _failures = 0;
    _evenAt = null;
    _turnedAwayAt = null;
    outage.value = null;
    meeting.value = null;
    _beforeMerge = null;
    _noteKeeper();
    unawaited(sync(opened: true));
  }

  /// Remembers whose roster this is, for the day the server offers to keep it:
  /// somebody else may be signed in by then.
  void _noteKeeper({bool edited = false}) {
    if (_uid case final uid? when _records.noteKeeper(uid, edited: edited)) {
      unawaited(_records.save().catchError((_) {}));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _checkAccount();
        final evenAt = _evenAt;
        final justChecked =
            evenAt != null &&
            !_records.hasUnsent &&
            _now().difference(evenAt).abs() < const Duration(seconds: 20);
        if (!justChecked) unawaited(sync(opened: true));
      case AppLifecycleState.paused:
        // The last strokes go out before the app is put to sleep.
        if (_next?.isActive ?? false) {
          _next!.cancel();
          if (_failures == 0) unawaited(sync());
        }
      default:
        break;
    }
  }

  bool get _isOn =>
      _isOffered() &&
      switch (_turnedAwayAt) {
        null => true,
        final at => _now().difference(at).abs() >= _turnedAwayFor,
      };

  void _show() {
    unsent.value = _records.unsentCount;
    status.value = switch (_uid) {
      _ when !_isOn => DutySyncStatus.off,
      null => DutySyncStatus.phoneOnly,
      _ when meeting.value != null => DutySyncStatus.undecided,
      _ when _failures > 0 => DutySyncStatus.waiting,
      final uid when _records.owner != uid || _records.hasUnsent =>
        DutySyncStatus.saving,
      _ => DutySyncStatus.saved,
    };
  }

  void _edited() {
    _noteKeeper(edited: true);
    _show();
    if (!_isOn || _uid == null || meeting.value != null) return;
    // While the server is silent, the attempts already planned will do.
    if (_failures == 0) _plan(_rest);
  }

  void _plan(Duration wait) {
    _next?.cancel();
    _next = Timer(wait, sync);
  }

  /// Brings both sides together now. Calls made meanwhile share the run, with
  /// another after it for what they are about. [opened] tells that a person
  /// has just opened the app.
  Future<void> sync({bool opened = false}) {
    if (opened) _opened = true;
    if (isClosed || _mayUndo) return Future.value();
    _next?.cancel();
    if (_running case final running?) {
      _runsAgain = true;
      return running;
    }
    return _running = _runAll().whenComplete(() => _running = null);
  }

  Future<void> _runAll() async {
    do {
      _runsAgain = false;
      try {
        await _run();
      } catch (error, stack) {
        // Such as an answer nobody expected. The next opening tries again.
        unawaited(
          reportError('Duty sync failed (${error.runtimeType})', stack),
        );
      }
      if (isClosed) return;
      _show();
    } while (_runsAgain && _failures == 0);
  }

  Future<void> _run() async {
    final uid = _uid = _currentUid();
    if (!_isOn || uid == null) return;
    // It is the person's turn, or they may still take back what they said.
    if (meeting.value != null && !_opened || _mayUndo) return;
    final opened = _opened;
    _opened = false;

    final isFirst = _records.owner != uid;
    var failure = isFirst ? await _meet(uid, opened) : null;
    // A first meeting has just read all that the account has.
    if (failure == null &&
        _records.owner == uid &&
        !_mayUndo &&
        (!isFirst || _records.hasUnsent)) {
      failure = await _exchange(uid, opened && !isFirst);
    }
    if (isClosed || _currentUid() != uid) return;

    switch (failure) {
      case null:
        _failures = 0;
        _evenAt = _now();
        outage.value = null;
        onEven?.call();
      case DutySyncFailure.unreachable:
        _opened |= opened;
        _failures++;
        _planRetry();
        // One lost answer is nothing to worry anyone with.
        if (_failures > 1) unawaited(_explain());
      case DutySyncFailure.refused:
        _failures++;
      case DutySyncFailure.notOffered:
        _turnedAwayAt = _now();
      case DutySyncFailure.signedOut:
        // The screens leave the account; the roster stays.
        break;
    }
  }

  /// Soon at first, then less and less often, and never all phones at once:
  /// a server that comes back would go down again.
  void _planRetry() {
    final wait = _failures == 1
        ? const Duration(seconds: 3)
        : Duration(seconds: 30 * (1 << min(_failures - 2, 3)));
    final longest = wait < _longestWait ? wait : _longestWait;
    _plan(longest * (0.6 + 0.4 * _random.nextDouble()));
  }

  Future<void> _explain() async {
    final found = await _findOutage();
    if (!isClosed && _failures > 1) outage.value = found;
  }

  Future<DutySyncFailure?> _exchange(String uid, bool opened) async {
    final waited = _records.unsentCount;
    final overruled = <DutyOverruled>[];
    final failure =
        await DutySyncEngine(
          _records,
          now: _now,
          send: (request) => _send(uid, request),
          sendPicture: _sendPicture,
        ).run(
          opened: opened,
          onNews: _store.refreshFromRecords,
          onOverruled: overruled.add,
        );
    if (isClosed || _currentUid() != uid) return failure;
    if (overruled.isNotEmpty) onNews?.call(DutyEditsOverruled(overruled));
    if (failure == null && outage.value != null) {
      onNews?.call(DutyReconnected(waited));
    }
    return failure;
  }

  /// The first exchange with an account this phone's roster does not go with
  /// yet. Leaves [meeting] where the person has to say how to go on.
  Future<DutySyncFailure?> _meet(String uid, bool opened) async {
    final (:account, :failure) = await DutySyncEngine.fetch(
      owner: uid,
      opened: opened,
      now: _now,
      send: (request) => _send(uid, request),
    );
    if (account == null) return failure;
    if (isClosed || _currentUid() != uid) return DutySyncFailure.signedOut;
    // The person said how to go on while the account was answering.
    if (_records.owner == uid) return null;
    final met = DutyMeeting(
      _records,
      account,
      wasElsewhere: _records.isAnothers(uid),
    );
    if (met.needsAnswer) {
      final isNews = meeting.value == null;
      meeting.value = met;
      if (isNews) onNews?.call(const DutyTwoRosters());
      return null;
    }
    final hadNone = _store.roster.value.days.isEmpty;
    met.settle(met.plain);
    meeting.value = null;
    await _save();
    // It may have been here all along, only not to be read.
    if (hadNone && !met.isAccountEmpty && _store.isReadable) {
      onNews?.call(const DutyRosterArrived());
    }
    return null;
  }

  Future<void> _save() async {
    _store.refreshFromRecords();
    try {
      await _records.save();
    } catch (_) {
      // The box tells the person, and tries again.
    }
  }

  Future<({Map<String, dynamic>? answer, DutySyncFailure? failure})> _send(
    String uid,
    Map<String, dynamic> request,
  ) async {
    if (!_api.isSignedInAsDevice) {
      // Signed in since before the server knew phones by name.
      final login = await _api.loginAndRefreshToken();
      if (_currentUid() != uid) {
        return (answer: null, failure: DutySyncFailure.signedOut);
      }
      if (login is RequestFail) {
        return (answer: null, failure: _failureOf(login));
      }
      if (!_api.isSignedInAsDevice) {
        return (answer: null, failure: DutySyncFailure.notOffered);
      }
    }
    final result = await _api.syncDuty(request);
    if (_currentUid() != uid) {
      return (answer: null, failure: DutySyncFailure.signedOut);
    }
    return switch (result) {
      RequestSuccess(:final data) => (answer: data, failure: null),
      _ => (answer: null, failure: _failureOf(result)),
    };
  }

  static DutySyncFailure _failureOf(RequestResult<Object?> result) {
    if (SessionEnd.of(result) != null) return DutySyncFailure.signedOut;
    if (result is! RequestFail) return DutySyncFailure.unreachable;
    return switch (result.response?.statusCode) {
      HttpStatus.notFound ||
      HttpStatus.methodNotAllowed => DutySyncFailure.notOffered,
      // Said of a phone without a name. Phones that write at the very same time
      // may get another one, and only have to try again.
      HttpStatus.conflict when result.serverFail?.code == 'CONFLICT' =>
        DutySyncFailure.notOffered,
      HttpStatus.badRequest ||
      HttpStatus.forbidden ||
      HttpStatus.requestEntityTooLarge => DutySyncFailure.refused,
      _ => DutySyncFailure.unreachable,
    };
  }

  /// Goes on with one roster. The account hears of it after [undoTime]; until
  /// then [undoMerge] takes it back.
  Future<void> merge(DutyMerge choice) async {
    final met = meeting.value;
    if (met == null) return;
    _beforeMerge = _records.copy();
    _merged = met;
    met.settle(choice);
    meeting.value = null;
    _undo?.cancel();
    _undo = Timer(undoTime, sync);
    await _save();
    _show();
  }

  Future<void> undoMerge() async {
    final before = _beforeMerge;
    if (before == null || !_mayUndo) return;
    _undo?.cancel();
    _beforeMerge = null;
    _records.replaceWith(before);
    meeting.value = _merged;
    await _save();
    _show();
  }

  /// Sends what is left before the person signs out, as far as that goes
  /// quickly. The rest goes when they are back.
  Future<void> finish() async {
    _undo?.cancel();
    await sendNow();
  }

  /// Sends what is left ahead of something the account answers from it, as
  /// far as that goes quickly. Null when there is nothing to wait for, as
  /// while a merge can still be undone.
  Future<void>? sendNow() {
    if (!_isOn || _uid == null || !_records.hasUnsent || _mayUndo) return null;
    // What takes longer stays unsent.
    return sync().timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  /// The account is gone for good, and what this phone was told of it with it.
  Future<void> forgetAccount() async {
    _records.forgetOwner();
    await _save();
  }
}
