import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/ward_api.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:get/get.dart';

/// Keeps the wards of the signed-in account at hand, for as far back as the
/// server last answered: those it is in, each with a [WardKeeper] of its own,
/// and those that have yet to let it in.
///
/// Their rosters fill the calendars of those who are in them, mine as well. The
/// server does that, so whatever may have changed mine has the phone ask for
/// it.
class Wards {
  Wards({
    required this.api,
    required this._box,
    required this.store,
    required this._now,
    required this.undo,
    required this._canAsk,
    required this._keepInBox,
    required this._syncDuties,
    required this.onFriends,
  });

  static const _keptKey = 'wards';

  /// Where the ward was while nobody could be in two.
  static const _oldKey = 'ward';
  static const _missingKey = 'wardMissing';

  final WardApi api;
  final LocalBox _box;
  final DutyStore store;
  final DateTime Function() _now;
  final UndoWindow undo;

  /// Somebody is signed in who the server would answer.
  final bool Function() _canAsk;

  /// Writes to the box, together with whose it is.
  final void Function(String key, Object value) _keepInBox;
  final Future<void> Function() _syncDuties;

  /// Somebody in a ward became a friend, or was asked to be one.
  final Future<void> Function() onFriends;

  /// The server has wards, as far as it is known.
  final isOffered = false.obs;

  /// The server could not be asked the last time. What is there is from
  /// before.
  final isBehind = false.obs;

  /// Null until the server answered for the first time.
  final _all = Rxn<List<WardKeeper>>();

  /// Those I asked to be let into, and who said no of them.
  final applications = Rx<List<WardApplication>>(const []);

  /// The number I have in the one that is looked at.
  final _pickedId = RxnInt();

  /// Stands where there is none.
  late final _none = WardKeeper.none(this);

  /// Whether the server said which ones I am in.
  bool get isKnown => isOffered.value && _all.value != null;

  /// In the order I came into them.
  List<WardKeeper> get all =>
      isOffered.value ? _all.value ?? const [] : const [];

  /// The one that is looked at: the first until another is picked. Without any
  /// it is one that has no ward.
  WardKeeper get current {
    final id = _pickedId.value;
    final all = this.all;
    return all.where((keeper) => keeper.id == id).firstOrNull ??
        all.firstOrNull ??
        _none;
  }

  /// The one in which I am the member [id].
  WardKeeper? of(int id) => all.where((keeper) => keeper.id == id).firstOrNull;

  /// Looks at the one in which I am the member [id]. It may yet have to come.
  void pick(int id) => _pickedId.value = id;

  /// Whether there is room for another.
  bool get hasRoom =>
      isKnown &&
      all.length + applications.value.where((it) => !it.isDeclined).length <
          Ward.most;

  /// When the server last told of them.
  DateTime? get at => _at;
  DateTime? _at;

  bool _isMissing = false;

  /// Goes up with each account. What was asked for in the time of another is
  /// not for this one.
  int get account => _account;
  int _account = 0;

  /// Counts what was changed here, which an answer from before knows nothing
  /// of.
  int get changes => _changes;
  int _changes = 0;

  bool get canAsk => _canAsk();

  DateTime get today => AppUtils.calendarDay(_now().toUtc().seoulWallTime);

  /// The first day of it.
  DateTime get thisMonth => DateTime.utc(today.year, today.month);

  // ---------- What was there before ----------

  /// Finds out whether there are wards at all, as far as an earlier run knew.
  void check({required bool isOffered}) {
    _isMissing = _box.read<bool>(_missingKey) ?? false;
    this.isOffered.value = isOffered && !_isMissing;
  }

  /// Shows what was kept for the account that is signed in.
  void recall() {
    final kept = _box.read<Map<String, dynamic>>(_keptKey);
    final old = kept == null ? _box.read<Map<String, dynamic>>(_oldKey) : null;
    if (kept == null && old == null) return;
    try {
      _at = DateTime.fromMillisecondsSinceEpoch((kept ?? old!)['at'] as int);
      _all.value = [
        for (final ward in kept?['wards'] as List? ?? [?_renewed(old!)])
          WardKeeper.fromValue(this, ward as Map<String, dynamic>),
      ];
      applications.value = ServerValue.list(
        kept?['requests'] ?? const [],
        WardApplication.fromValue,
      );
    } catch (_) {
      // Written by another version. The server has it all.
      _all.value = null;
      _at = null;
      unawaited(_box.remove(_keptKey).catchError((_) {}));
    }
    if (old == null) return;
    keep();
    unawaited(_box.remove(_oldKey).catchError((_) {}));
  }

  /// The one ward as it was kept before.
  static Map<String, dynamic>? _renewed(Map<String, dynamic> old) =>
      switch ((old['mine'] as Map<String, dynamic>)['ward']) {
        null => null,
        final ward => {...old, 'ward': ward},
      };

  /// Forgets what belongs to the account.
  void forget() {
    _account++;
    _changes++;
    _running = null;
    _at = null;
    _pickedId.value = null;
    final gone = _all.value;
    _all.value = null;
    gone?.forEach((keeper) => keeper.take(null));
    applications.value = const [];
    isBehind.value = false;
    _box
      ..removeInMemory(_keptKey)
      ..removeInMemory(_oldKey);
    unawaited(_box.save().catchError((_) {}));
  }

  void keep() {
    final all = _all.value;
    if (all == null) return;
    _keepInBox(_keptKey, {
      'wards': [for (final keeper in all) ?keeper.toValue()],
      'requests': [for (final it in applications.value) it.toValue()],
      'at': _at?.millisecondsSinceEpoch ?? 0,
    });
  }

  // ---------- Asking ----------

  Future<void>? _running;

  /// The answer that is on its way, if one is.
  Future<void>? get running => _running;

  /// Asks the server for everything. Calls made meanwhile share the answer.
  Future<void> refresh() {
    if (_running case final running?) return running;
    late final Future<void> running;
    running = _refresh().whenComplete(() {
      if (_running == running) _running = null;
    });
    return _running = running;
  }

  Future<void> _refresh() async {
    final account = _account;
    while (account == _account && _canAsk()) {
      final changes = _changes;
      final result = await api.getAll();
      if (account != _account) return;
      // An answer from before a change would undo it on the screen.
      if (changes != _changes) continue;
      switch (result) {
        case RequestSuccess(:final data):
          if (_isMissing) {
            _isMissing = false;
            unawaited(_box.remove(_missingKey).catchError((_) {}));
          }
          isOffered.value = true;
          isBehind.value = false;
          _at = _now();
          _take(data);
        case RequestFail(:final response):
          _failed(response?.statusCode);
          return;
      }
      final isDone = await Future.wait([
        for (final keeper in all) keeper.readRosters(),
      ]);
      if (isDone.every((it) => it)) return;
    }
  }

  void _failed(int? status) {
    if (status == HttpStatus.notFound ||
        status == HttpStatus.methodNotAllowed) {
      // It has not come to wards yet.
      _isMissing = true;
      isOffered.value = false;
      unawaited(_box.write(_missingKey, true).catchError((_) {}));
    } else {
      isBehind.value = true;
    }
  }

  /// Shows what the server says of them. Each that is still there keeps what
  /// was read of it.
  void _take(MyWards next) {
    final before = {
      for (final keeper in _all.value ?? const <WardKeeper>[])
        keeper.id: keeper,
    };
    _all.value = [
      for (final ward in next.wards)
        (before.remove(ward.me.id) ?? WardKeeper(this, ward.me.id))..take(ward),
    ];
    for (final gone in before.values) {
      gone.take(null);
    }
    applications.value = next.applications;
    keep();
  }

  // ---------- Changes ----------

  /// Something is no longer as the server last said it.
  void changed() => _changes++;

  /// Asks the server once more, whatever it is asked already.
  Future<void> again() {
    _changes++;
    return refresh();
  }

  /// Fetches what a roster just put into my calendar, and into the others'.
  Future<void> filled() => Future.wait([again(), _syncDuties()]);

  /// I am out of the ward of [keeper].
  void drop(WardKeeper keeper) {
    _changes++;
    _all.value = [
      for (final other in _all.value ?? const <WardKeeper>[])
        if (other != keeper) other,
    ];
    keeper.take(null);
    keep();
  }

  // ---------- Coming in ----------

  Future<RequestResult<MyWard>> create({
    required String hospital,
    required String name,
    required String myName,
    required WardVisibility visibility,
    required bool asksFirst,
    required bool isOpenToUploads,
  }) => _enter(
    api.create(
      hospital: hospital,
      name: name,
      myName: myName,
      visibility: visibility,
      asksFirst: asksFirst,
      isOpenToUploads: isOpenToUploads,
    ),
  );

  Future<RequestResult<MyWard>> join(
    WardPreview invited, {
    required String name,
    required WardVisibility visibility,
  }) => _enter(api.join(invited.token, name: name, visibility: visibility));

  Future<RequestResult<MyWard>> _enter(
    Future<RequestResult<MyWard>> asked,
  ) async {
    final account = _account;
    final result = await asked;
    if (account != _account) return result;
    switch (result) {
      case RequestSuccess(data: MyWard(:final ward?)):
        _changes++;
        pick(ward.me.id);
        final known = _all.value ?? const <WardKeeper>[];
        final mine = known.where((it) => it.id == ward.me.id).firstOrNull;
        _all.value = [...known, if (mine == null) WardKeeper(this, ward.me.id)];
        (mine ?? _all.value!.last).take(ward);
        _apply(ward.hospital, ward.name);
        keep();
        await filled();
      case RequestSuccess(data: MyWard(:final application?)):
        _changes++;
        _apply(application.hospital, application.name, application);
        keep();
      case RequestFail(:final response):
        // It may know something of me that I do not.
        if (response?.statusCode case final status?
            when status >= 400 && status < 500) {
          unawaited(again());
        }
      case _:
        unawaited(again());
    }
    return result;
  }

  /// Has [next] in the place of what I asked of that ward before.
  void _apply(String hospital, String name, [WardApplication? next]) =>
      applications.value = [
        ?next,
        for (final it in applications.value)
          if (it.hospital != hospital || it.name != name) it,
      ];

  /// No longer waits to be let in there, or to be told that I may not.
  Future<RequestResult<bool>> dropApplication(
    WardApplication application,
  ) async {
    final account = _account;
    final result = await api.dropApplication(application.id);
    if (account != _account) return result;
    if (result is RequestSuccess) {
      _changes++;
      applications.value = [
        for (final it in applications.value)
          if (it.id != application.id) it,
      ];
      keep();
    } else {
      unawaited(again());
    }
    return result;
  }
}
