import 'dart:async';
import 'dart:math';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_engine.dart';
import 'package:duty_it/app/services/diary/diary_ledger.dart';
import 'package:duty_it/app/services/diary/diary_safe.dart';
import 'package:duty_it/app/services/diary/key_locker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// How the diary on this phone stands with the account.
enum DiaryVaultStatus {
  /// The server keeps none, so nothing is said about it.
  notOffered,

  /// It is on this phone alone.
  off,

  /// The account has one, which this phone needs the password for.
  closed,

  /// The account has it, and this phone keeps the two alike.
  open,
}

/// Where the page of a day is kept.
enum DiaryPlace {
  /// On this phone alone.
  phone,

  /// Locked in the account as well.
  account,

  /// On this phone, until the account can be reached.
  waiting,

  /// On this phone, until the password is given.
  closed,

  /// On this phone, since the account does not take it: see
  /// [DiaryVault.refusalOf].
  refused,

  /// On this phone alone, since it was written with another account.
  apart,
}

/// Something about the locked diary that is worth a line on the screen.
sealed class DiaryNews {
  const DiaryNews();
}

/// Two phones wrote on the same days, which [met] tells.
final class DiaryPagesMet extends DiaryNews {
  const DiaryPagesMet(this.met);

  final DiaryMeeting met;
}

/// The locked diary is on here for the first time, and the pages have gone and
/// come, unless there is a [trouble] about it.
final class DiaryArrived extends DiaryNews {
  const DiaryArrived({
    required this.isNew,
    required this.count,
    this.met = const (joined: {}, photos: {}),
    this.trouble,
  });

  /// Whether it was turned on, not opened.
  final bool isNew;

  /// How many pages went there, or were waiting for the password.
  final int count;
  final DiaryMeeting met;
  final DiaryTrouble? trouble;
}

/// Another phone turned the locked diary off, or began a new one.
final class DiaryTurnedOff extends DiaryNews {
  const DiaryTurnedOff();
}

/// Another phone had this one ask for the password again.
final class DiaryLockedFromAfar extends DiaryNews {
  const DiaryLockedFromAfar();
}

typedef _LockedKeys = ({LockedKey password, LockedKey recovery});

/// A locked diary that is about to be turned on. Its key and what opens it were
/// drawn on this phone, and nothing but this knows them.
class DiaryStart {
  DiaryStart._(this._vaultId, this._key, this.code, this._lock) {
    // It takes a moment, which may as well pass while the code is written down.
    _locked().ignore();
  }

  final String _vaultId;
  final Uint8List _key;

  /// What opens the diary when the password is forgotten. It is shown now or
  /// never.
  final String code;
  final Future<_LockedKeys> Function() _lock;
  Future<_LockedKeys>? _locking;

  Future<_LockedKeys> _locked() async {
    try {
      return await (_locking ??= _lock());
    } catch (_) {
      // Another attempt is to be one.
      _locking = null;
      rethrow;
    }
  }
}

/// The diary of the account, opened with a password or a recovery code. It is
/// not on this phone before that is said.
class DiaryOpening {
  DiaryOpening._(this._record, this._key);

  final DiaryVaultRecord _record;
  final Uint8List _key;
}

/// Keeps the diary in the account too, for whoever wants to read it on another
/// phone: locked with a password that only they know.
///
/// Every word is on this phone first, and stays there whatever becomes of the
/// account.
class DiaryVault extends GetxService with WidgetsBindingObserver {
  DiaryVault({
    required this._book,
    required this._account,
    required this._serverKeeps,
    required this._currentUid,
    required this._authChanges,
    LocalBox? box,
    this._safe = const DiarySafe(),
    this._locker = const KeyLocker(),
    this._appVersion = _readAppVersion,
    this._now = DateTime.now,
    Random? random,
  }) : _ledger = DiaryLedger(box ?? LocalBox(DiaryBook.boxName)),
       _random = random ?? Random();

  factory DiaryVault.firebase(DiaryBook book) {
    final auth = FirebaseAuth.instance;
    String? currentUid() => auth.currentUser?.uid;
    return DiaryVault(
      book: book,
      account: DiaryAccount(api: Get.find<ApiClient>(), currentUid: currentUid),
      serverKeeps: () => Get.find<AuthService>().listsDevices,
      currentUid: currentUid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
    );
  }

  static DiaryVault? get current =>
      Get.isRegistered<DiaryVault>() ? Get.find<DiaryVault>() : null;

  final DiaryBook _book;
  final DiaryAccount _account;

  /// Whether the server is new enough to keep locked diaries.
  final bool Function() _serverKeeps;
  final String? Function() _currentUid;
  final Stream<String?> _authChanges;
  final DiaryLedger _ledger;
  final DiarySafe _safe;
  final KeyLocker _locker;
  final Future<String> Function() _appVersion;
  final DateTime Function() _now;
  final Random _random;

  /// Null until that is known.
  final status = Rxn<DiaryVaultStatus>();

  /// How many pages the account has.
  final count = 0.obs;

  /// How many of those are not on this phone: they wait for the password.
  final unseen = 0.obs;

  /// How many pages here were written with another account. They go to this one
  /// only once somebody says so.
  final apart = 0.obs;

  /// Whether they go along when the diary is turned on or opened next.
  bool takesAlong = false;

  /// Whether that is still to be asked.
  bool get asksAboutApart => apart.value > 0 && !_ledger.isJoined;

  /// Whether the page of a day is one of those the account has, or gets.
  bool goesAlong(DiaryDay at) => switch (_uid) {
    final uid? when !takesAlong => !_ledger.isAnothers(at, uid),
    _ => true,
  };

  /// Whether every page here is one of those. Its password says nothing about
  /// what somebody else wrote.
  bool get isAllItsOwn => _book.pages.value.keys.every(goesAlong);

  /// Whether there is a page here that the account lacks, and gets as soon as
  /// the diary is open.
  bool get bringsPages => _book.pages.value.keys.any(
    (at) => _ledger.markOf(at).edits > 0 && goesAlong(at),
  );

  /// Goes up with everything that may change the place of a page.
  final _changes = 0.obs;

  /// Hears what is worth telling the person.
  void Function(DiaryNews news)? onNews;

  /// Letters come one by one: they go out together once the hand rests.
  static const _rest = Duration(seconds: 1);
  static const _longestWait = Duration(minutes: 4);

  /// For how long the account is taken at its word.
  static const _staleAfter = Duration(minutes: 5);

  StreamSubscription<String?>? _authSubscription;
  String? _uid;
  String _version = '';

  /// Whether the phone has said if it has the key.
  bool _isKnown = false;

  /// When the server, which knows phones by name, said that it keeps no
  /// diaries. It may have been asked while it was just being renewed.
  DateTime? _turnedAwayAt;

  /// For how long it is taken at its word.
  static const _turnedAwayFor = Duration(minutes: 10);

  /// Goes up whenever the diary is another one than before, or is opened or
  /// closed. An answer to a question from before that says nothing any more.
  int _era = 0;
  DiaryCipher? _cipher;
  DiaryEngine? _engine;
  Future<void>? _starting;
  Future<void>? _recalling;
  Future<DiaryTrouble?>? _checking;
  Future<DiaryTrouble?>? _running;
  bool _runsAgain = false;

  /// Attempts since the account last answered.
  int _failures = 0;
  DateTime? _askedAt;
  Timer? _next;

  /// What to tell of the first exchange, once it is over.
  ({bool isNew, int count})? _arrival;

  /// Nothing goes to and fro while the account is told to drop it all.
  bool _isTurningOff = false;

  /// What nobody was there to be told.
  final _untold = <DiaryNews>[];

  bool get isSignedIn => _uid != null;

  /// Whether there is anything to say about it here.
  bool get isOffered => switch (status.value) {
    null || DiaryVaultStatus.notOffered => false,
    _ => true,
  };

  /// A diary that was there once is spoken of even while the server is silent.
  bool get _isOn =>
      (_serverKeeps() || _ledger.vaultId != null) &&
      switch (_turnedAwayAt) {
        null => true,
        final at => _now().difference(at).abs() >= _turnedAwayFor,
      };

  static Future<String> _readAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _uid = _currentUid();
    _authSubscription = _authChanges.listen((_) => _checkAccount());
    _starting = _start();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    if (_book.onEdit == _edited) _book.onEdit = null;
    _next?.cancel();
    _engine?.stop();
    super.onClose();
  }

  Future<void> _start() async {
    await _book.ready;
    // What cannot be read is not to be taken for nothing.
    if (isClosed || !(_book.isReadable.value ?? false)) return;
    _ledger.open();
    _noteWriter();
    _book.onEdit = _edited;
    try {
      _version = await _appVersion();
    } catch (_) {
      // Pages this version cannot read are tried once more, that is all.
    }
    await _recall();
    unawaited(refresh());
  }

  // ---------- The key ----------

  /// Takes up the diary where this phone has the key to it.
  Future<void> _recall() => _recalling = _readKey();

  Future<void> _readKey() async {
    if (isClosed) return;
    final era = ++_era;
    final uid = _uid;
    final DiaryKey? key;
    try {
      key = await _safe.read();
    } catch (error, stack) {
      // Such as before the phone was first unlocked. Asked again later.
      unawaited(
        reportError('Diary key unreadable (${error.runtimeType})', stack),
      );
      return;
    }
    if (isClosed || era != _era) return;
    _isKnown = true;
    if (uid != null && _ledger.owner != null && _ledger.owner != uid) {
      // Somebody else's account. The pages are the phone's, and stay.
      _forget();
    } else if (key != null && key.vaultId != _ledger.vaultId) {
      // An iPhone keeps it when the app is deleted, but nothing it opens.
      _dropKey();
    } else if (key != null && uid != null) {
      _begin(key);
    }
    _show();
  }

  void _begin(DiaryKey key) {
    _engine?.stop();
    final cipher = _cipher = DiaryCipher(vaultId: key.vaultId, key: key.bytes);
    _engine = DiaryEngine(
      book: _book,
      ledger: _ledger,
      cipher: cipher,
      account: _account,
      appVersion: _version,
    );
  }

  /// Has the diary be open on this phone from now on.
  Future<void> _take(
    DiaryKey key, {
    required String uid,
    required int count,
    required bool takesAlong,
  }) async {
    _era++;
    if (_ledger.vaultId != key.vaultId || _ledger.owner != uid) {
      _ledger.begin(key.vaultId, owner: uid, count: count);
    }
    if (takesAlong) _ledger.takeAlong();
    this.takesAlong = false;
    _ledger.join();
    _failures = 0;
    _begin(key);
    _show();
    try {
      await _safe.keep(key);
    } catch (error, stack) {
      // It is open until the app is closed. Then the password is asked for
      // once more.
      unawaited(
        reportError('Diary key not kept (${error.runtimeType})', stack),
      );
    }
  }

  void _dropKey() => unawaited(
    _safe.drop().catchError(
      (Object error, StackTrace stack) =>
          reportError('Diary key stays (${error.runtimeType})', stack),
    ),
  );

  /// Closes the diary: the password is asked for before anything goes on. What
  /// waits stays, and goes on from there.
  void _letGo() {
    _era++;
    _arrival = null;
    _next?.cancel();
    _engine?.stop();
    _engine = null;
    _cipher = null;
    _dropKey();
  }

  /// There is no such diary in the account any more.
  void _forget() {
    _letGo();
    _ledger.forget();
  }

  /// Pages are brought together in the background too, after a push. It is
  /// told when somebody is there to hear it.
  void _tell(DiaryNews news) {
    _untold.add(news);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) _tellAll();
  }

  void _tellAll() {
    final news = [..._untold];
    _untold.clear();
    for (final each in news) {
      onNews?.call(each);
    }
  }

  // ---------- What there is to see ----------

  void _show() {
    final uid = _uid;
    status.value = switch (null) {
      _ when !_isKnown => null,
      _ when !_isOn => DiaryVaultStatus.notOffered,
      _ when uid == null || _ledger.vaultId == null => DiaryVaultStatus.off,
      _ when _engine == null => DiaryVaultStatus.closed,
      _ => DiaryVaultStatus.open,
    };
    count.value = _engine == null
        ? _ledger.count
        : _book.pages.value.keys
              .where((at) => _ledger.markOf(at).version > 0)
              .length;
    unseen.value = _engine == null ? _unseenOf(_ledger.count) : 0;
    apart.value = uid == null ? 0 : _ledger.pagesNotOf(uid).length;
    _changes.value++;
  }

  /// How many of the [count] pages in the account this phone never had.
  int _unseenOf(int count) {
    final known = _ledger.marked.where((at) {
      final (:version, :edits) = _ledger.markOf(at);
      // One thrown away here is there until the account hears of it.
      return version > 0 && (edits > 0 || _book.find(at) != null);
    });
    return max(0, count - known.length);
  }

  DiaryPlace placeOf(DiaryDay at) {
    _changes.value;
    return switch (status.value) {
      // Signed out, it is as good as closed.
      DiaryVaultStatus.off when _ledger.vaultId != null => DiaryPlace.closed,
      null ||
      DiaryVaultStatus.notOffered ||
      DiaryVaultStatus.off => DiaryPlace.phone,
      DiaryVaultStatus.closed ||
      DiaryVaultStatus.open when _ledger.isApart(at) => DiaryPlace.apart,
      DiaryVaultStatus.closed => DiaryPlace.closed,
      DiaryVaultStatus.open when refusalOf(at) != null => DiaryPlace.refused,
      DiaryVaultStatus.open
          when _failures > 0 && _ledger.markOf(at).edits > 0 =>
        DiaryPlace.waiting,
      DiaryVaultStatus.open => DiaryPlace.account,
    };
  }

  /// Whether something is on its way that the account cannot be reached for.
  bool get isWaiting {
    _changes.value;
    return _failures > 0 && (_engine?.unsent.isNotEmpty ?? false);
  }

  /// Why the account does not have the page of a day as it is here; null for
  /// one that it has, or will have.
  String? refusalOf(DiaryDay at) {
    _changes.value;
    final engine = _engine;
    if (engine == null) return null;
    return engine.isUnreadable(at)
        ? '앱을 업데이트하면 다른 기기와 이어져요.'
        : engine.refusalOf(at);
  }

  // ---------- Keeping both alike ----------

  /// Remembers with which account the pages here were written: the next one
  /// is not to get them unasked.
  void _noteWriter({DiaryDay? edited}) =>
      _ledger.noteWriter(_uid, pages: _book.pages.value.keys, edited: edited);

  void _edited(DiaryDay at) {
    // Without a diary in the account there is nothing it could lack.
    if (_ledger.vaultId != null) {
      _ledger.noteEdit(at, isThere: _book.find(at) != null);
    }
    _noteWriter(edited: at);
    _show();
    // While the server is silent, the attempts already planned will do.
    if (_engine != null && _failures == 0) _plan(_rest);
  }

  void _plan(Duration wait) {
    _next?.cancel();
    _next = Timer(wait, sync);
  }

  void _checkAccount() {
    final uid = _currentUid();
    if (isClosed || uid == _uid) return;
    // Whoever signs out locks the diary, however that came about.
    if (_uid != null) _dropKey();
    _uid = uid;
    _era++;
    _next?.cancel();
    _engine?.stop();
    _engine = null;
    _cipher = null;
    _failures = 0;
    _askedAt = null;
    _arrival = null;
    _turnedAwayAt = null;
    takesAlong = false;
    _show();
    unawaited(_recallAndLook());
  }

  Future<void> _recallAndLook() async {
    await _starting;
    if (_book.onEdit != _edited) return;
    _noteWriter();
    await _recall();
    await refresh();
  }

  /// Asks the account for what is new: the pages, or whether there are any.
  Future<void> refresh() async {
    if (isClosed || !_isKnown) return;
    await (_engine == null ? check() : sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _tellAll();
        _checkAccount();
        if (!_isKnown) {
          unawaited(_recallAndLook());
        } else if (_askedAt case final at?
            when _failures == 0 &&
                _now().difference(at).abs() <
                    (_engine == null
                        ? _staleAfter
                        : const Duration(seconds: 20))) {
          // It has just said.
        } else {
          unawaited(refresh());
        }
      case AppLifecycleState.paused:
        // The last letters go out before the app is put to sleep.
        if (_next?.isActive ?? false) {
          _next!.cancel();
          if (_failures == 0) unawaited(sync());
        }
      default:
        break;
    }
  }

  /// Asks whether there is a locked diary in the account, and whether this
  /// phone may read it. Calls made meanwhile share the answer. Returns why
  /// there is none.
  Future<DiaryTrouble?> check() =>
      _checking ??= _check().whenComplete(() => _checking = null);

  Future<DiaryTrouble?> _check() async {
    // After a sign-in the phone says first whether it has the key.
    await _recalling;
    if (isClosed || !_isKnown || !_isOn) {
      _show();
      return DiaryTrouble.notOffered;
    }
    final uid = _uid;
    if (uid == null) {
      _show();
      return DiaryTrouble.signedOut;
    }
    final era = _era;
    final (value: found, :trouble) = await _account.find();
    // Meanwhile it was turned on, opened or closed here.
    if (isClosed || era != _era) return trouble;
    if (trouble == null) _learn(found, uid: uid);
    return trouble;
  }

  /// Takes the account at its word.
  void _learn(DiaryVaultRecord? found, {required String uid}) {
    _askedAt = _now();
    final wasOpen = _engine != null;
    if (found == null) {
      if (_ledger.vaultId != null) _forget();
      if (wasOpen) _tell(const DiaryTurnedOff());
    } else if (found.vaultId != _ledger.vaultId) {
      _letGo();
      _ledger.begin(found.vaultId, owner: uid, count: found.count);
      if (wasOpen) _tell(const DiaryTurnedOff());
    } else {
      _ledger.count = found.count;
      if (wasOpen && !found.isOpen) {
        _letGo();
        _tell(const DiaryLockedFromAfar());
      }
    }
    _show();
  }

  /// Another phone may have had this one ask for the password again. As long
  /// as nobody says otherwise, it did.
  Future<void> heardOfLock() async {
    if (_engine == null) return;
    final trouble = await check();
    if (trouble == null || _engine == null || isClosed) return;
    _letGo();
    _show();
    _tell(const DiaryLockedFromAfar());
  }

  /// Brings both sides together now, where the diary is open. Calls made
  /// meanwhile share the run, with another after it for what they are about.
  /// Returns why they are not alike.
  Future<DiaryTrouble?> sync() {
    _next?.cancel();
    if (isClosed || _engine == null || _isTurningOff) return Future.value();
    if (_running case final running?) {
      _runsAgain = true;
      return running;
    }
    return _running = _runAll().whenComplete(() => _running = null);
  }

  Future<DiaryTrouble?> _runAll() async {
    DiaryTrouble? trouble;
    do {
      _runsAgain = false;
      final engine = _engine;
      if (engine == null) return trouble;
      final joined = <DiaryDay>{};
      final photos = <DiaryDay>{};
      try {
        trouble = await engine.run(
          onMeeting: (met) {
            joined.addAll(met.joined);
            photos.addAll(met.photos);
          },
        );
      } catch (error, stack) {
        // Such as an answer nobody expected. The next opening tries again.
        unawaited(
          reportError('Diary sync failed (${error.runtimeType})', stack),
        );
        trouble = DiaryTrouble.refused;
      }
      if (isClosed) return trouble;
      // Closed or opened anew meanwhile. What this one says is of no use.
      if (engine != _engine) {
        _runsAgain = _engine != null;
        continue;
      }
      final arrival = _arrival;
      _arrival = null;
      await _settle(trouble);
      final met = (joined: joined, photos: photos);
      if (arrival != null && engine == _engine) {
        _tell(
          DiaryArrived(
            isNew: arrival.isNew,
            count: arrival.isNew ? count.value : arrival.count,
            met: met,
            trouble: trouble,
          ),
        );
      } else if (joined.isNotEmpty || photos.isNotEmpty) {
        _tell(DiaryPagesMet(met));
      }
    } while (_runsAgain && _failures == 0);
    return trouble;
  }

  Future<void> _settle(DiaryTrouble? trouble) async {
    switch (trouble) {
      case null || DiaryTrouble.full:
        _failures = 0;
        _askedAt = _now();
      case DiaryTrouble.unreachable:
        _failures++;
        _planRetry();
      case DiaryTrouble.locked:
        _letGo();
        _tell(const DiaryLockedFromAfar());
      case DiaryTrouble.changed:
        _forget();
        _tell(const DiaryTurnedOff());
        _show();
        await check();
      // The screens leave the account.
      case DiaryTrouble.signedOut:
        break;
      // Asking again soon would not change that.
      default:
        _failures++;
    }
    _show();
  }

  /// Soon at first, then less and less often, and never all phones at once.
  void _planRetry() {
    final wait = _failures == 1
        ? const Duration(seconds: 3)
        : Duration(seconds: 30 * (1 << min(_failures - 2, 3)));
    final longest = wait < _longestWait ? wait : _longestWait;
    _plan(longest * (0.6 + 0.4 * _random.nextDouble()));
  }

  // ---------- What the person does ----------

  /// Locking a key takes a good part of the phone, on purpose, and one short of
  /// memory may not have that just now.
  Future<DiaryTrouble?> _try(Future<DiaryTrouble?> Function() work) async {
    try {
      return await work();
    } catch (error, stack) {
      unawaited(
        reportError('Diary key not locked (${error.runtimeType})', stack),
      );
      return DiaryTrouble.refused;
    }
  }

  /// Draws a new diary's key, and locks it with [password] and with a code
  /// that opens it when the password is forgotten. Whoever thought better of
  /// the password of [before] keeps the code: they may have written it down.
  DiaryStart prepare(String password, {DiaryStart? before}) {
    final vaultId = before?._vaultId ?? DiaryCipher.newVaultId();
    final key = before?._key ?? DiaryCipher.newKey();
    final code = before?.code ?? RecoveryCode.make();
    Future<_LockedKeys> lock() async => (
      password: await _locker.lock(
        key,
        vaultId: vaultId,
        way: DiarySecret.password,
        secret: password,
      ),
      recovery: await _locker.lock(
        key,
        vaultId: vaultId,
        way: DiarySecret.recovery,
        secret: code,
      ),
    );
    return DiaryStart._(vaultId, key, code, lock);
  }

  /// Turns the locked diary on, and has it open here. The same [start] can be
  /// tried again where no answer came. Returns why it is not on.
  Future<DiaryTrouble?> turnOn(DiaryStart start) => _try(() async {
    final uid = _uid;
    final goAlong = takesAlong;
    if (uid == null) return DiaryTrouble.signedOut;
    final locked = await start._locked();
    final (value: made, :trouble) = await _account.turnOn(
      vaultId: start._vaultId,
      passwordKey: locked.password,
      recoveryKey: locked.recovery,
    );
    if (_uid != uid || isClosed) return DiaryTrouble.signedOut;
    if (made == null) {
      if (trouble == DiaryTrouble.notOffered) _turnedAwayAt = _now();
      if (trouble == DiaryTrouble.alreadyOn) await check();
      _show();
      return trouble;
    }
    // An earlier attempt got there without a word, and with another password.
    if (!listEquals(made.passwordKey.salt, locked.password.salt)) {
      final trouble = await _changeKeys(
        start._vaultId,
        password: locked.password,
      );
      if (_uid != uid || isClosed) return DiaryTrouble.signedOut;
      if (trouble != null) return trouble;
    }
    await _take(
      (vaultId: start._vaultId, bytes: start._key),
      uid: uid,
      count: made.count,
      takesAlong: goAlong,
    );
    _arrival = (isNew: true, count: 0);
    unawaited(sync());
    return null;
  });

  /// Opens the diary of the account with [secret]. It stays closed on this
  /// phone until it is given to [enter].
  Future<({DiaryOpening? opening, DiaryTrouble? trouble})> tryToOpen(
    String secret, {
    DiarySecret way = DiarySecret.password,
  }) async {
    ({DiaryOpening? opening, DiaryTrouble? trouble}) not(DiaryTrouble why) =>
        (opening: null, trouble: why);

    final uid = _uid;
    if (uid == null) return not(DiaryTrouble.signedOut);
    final (value: found, :trouble) = await _account.find();
    if (_uid != uid || isClosed) return not(DiaryTrouble.signedOut);
    if (trouble != null) return not(trouble);
    if (found?.vaultId != _ledger.vaultId) _learn(found, uid: uid);
    if (found == null) return not(DiaryTrouble.changed);
    Uint8List? key;
    final failure = await _try(() async {
      key = await _locker.open(
        way == DiarySecret.password ? found.passwordKey : found.recoveryKey,
        vaultId: found.vaultId,
        way: way,
        secret: secret,
      );
      return null;
    });
    if (_uid != uid || isClosed) return not(DiaryTrouble.signedOut);
    if (failure != null) return not(failure);
    return switch (key) {
      null => not(DiaryTrouble.wrongSecret),
      final key => (opening: DiaryOpening._(found, key), trouble: null),
    };
  }

  /// Has the diary be open on this phone from now on, with a new [password]
  /// for one that was forgotten. Returns why it stays closed.
  Future<DiaryTrouble?> enter(DiaryOpening opening, {String? password}) =>
      _try(() async {
        final uid = _uid;
        final goAlong = takesAlong;
        if (uid == null) return DiaryTrouble.signedOut;
        final DiaryOpening(:_record, :_key) = opening;
        final locked = password == null
            ? null
            : await _locker.lock(
                _key,
                vaultId: _record.vaultId,
                way: DiarySecret.password,
                secret: password,
              );
        var trouble = await _account.open(_record.vaultId);
        if (trouble == null && locked != null) {
          trouble = await _changeKeys(_record.vaultId, password: locked);
        }
        if (_uid != uid || isClosed) return DiaryTrouble.signedOut;
        if (trouble == DiaryTrouble.changed) await check();
        if (trouble != null) return trouble;
        await _take(
          (vaultId: _record.vaultId, bytes: _key),
          uid: uid,
          count: _record.count,
          takesAlong: goAlong,
        );
        _arrival = (isNew: false, count: _unseenOf(_record.count));
        unawaited(sync());
        return null;
      });

  /// Has another [password] or recovery [code] open the diary from now on, on
  /// a phone where it is open. The old one opens it no longer. Returns why it
  /// still does.
  Future<DiaryTrouble?> changeKeys({String? password, String? code}) =>
      _try(() async {
        final cipher = _cipher;
        if (cipher == null) return DiaryTrouble.locked;
        Future<LockedKey?> lock(DiarySecret way, String? secret) async =>
            secret == null
            ? null
            : _locker.lock(
                cipher.key,
                vaultId: cipher.vaultId,
                way: way,
                secret: secret,
              );
        final trouble = await _changeKeys(
          cipher.vaultId,
          password: await lock(DiarySecret.password, password),
          recovery: await lock(DiarySecret.recovery, code),
        );
        // Closed or gone, which the next exchange makes known.
        if (trouble case DiaryTrouble.locked || DiaryTrouble.changed) {
          unawaited(sync());
        }
        return trouble;
      });

  Future<DiaryTrouble?> _changeKeys(
    String vaultId, {
    LockedKey? password,
    LockedKey? recovery,
  }) async {
    var trouble = DiaryTrouble.keysChanged;
    // Another phone may be changing them too. The last one counts.
    for (
      var attempt = 0;
      attempt < 3 && trouble == DiaryTrouble.keysChanged;
      attempt++
    ) {
      final (value: found, trouble: unknown) = await _account.find();
      if (unknown != null) return unknown;
      if (found == null || found.vaultId != vaultId) {
        return DiaryTrouble.changed;
      }
      final (value: changed, trouble: refusal) = await _account.changeKeys(
        vaultId: vaultId,
        keyVersion: found.keyVersion,
        passwordKey: password,
        recoveryKey: recovery,
      );
      if (changed != null) return null;
      trouble = refusal ?? DiaryTrouble.unreachable;
    }
    return trouble;
  }

  /// Takes the diary out of the account, which cannot be undone. What is on
  /// this phone stays; where the diary is open, everything is brought here
  /// first. Returns why it is still there.
  Future<DiaryTrouble?> turnOff() async {
    if (_engine != null) {
      if (await sync() case final trouble?) return trouble;
      if (_ledger.unreadable.isNotEmpty) return DiaryTrouble.outdated;
    }
    final vaultId = _ledger.vaultId;
    if (vaultId == null) return null;
    _isTurningOff = true;
    try {
      await _running;
      final era = _era;
      final trouble = await _account.turnOff(vaultId);
      if (isClosed || era != _era) return trouble;
      if (trouble == null) {
        _forget();
        _show();
      } else if (trouble == DiaryTrouble.changed) {
        await check();
      }
      return trouble;
    } finally {
      _isTurningOff = false;
    }
  }

  /// Has the pages written with other accounts go to this one, too. Returns why
  /// they are not there yet.
  Future<DiaryTrouble?> takeAlong() {
    _ledger.takeAlong();
    _show();
    return sync();
  }

  /// Has another device of the account ask for the password again.
  Future<DiaryTrouble?> lockDevice(int id) => _account.lock(id);

  // ---------- Leaving the account ----------

  /// Sends what is left before the person signs out, as far as that goes
  /// quickly, and closes the diary. It waits for the password when they are
  /// back.
  Future<void> finish() async {
    if (_engine?.unsent.isNotEmpty ?? false) {
      try {
        await sync().timeout(const Duration(seconds: 3));
      } on TimeoutException {
        // It stays on this phone, and goes then.
      }
    }
    leave();
  }

  /// The sign-in is over.
  void leave() {
    if (!_isKnown) return;
    _letGo();
    _show();
  }

  /// The account is gone for good, and the diary in it.
  void forgetAccount() {
    if (!_isKnown) return;
    _forget();
    _show();
  }
}
