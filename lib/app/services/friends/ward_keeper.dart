import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/many_answers.dart';
import 'package:duty_it/app/services/friends/ward_api.dart';
import 'package:get/get.dart';

/// Keeps the ward of the signed-in account at hand, for as far back as the
/// server last answered: who is in it, and who works when.
///
/// Its rosters fill the calendars of those who are in it, mine as well. The
/// server does that, so whatever may have changed mine has the phone ask for
/// it.
class WardKeeper {
  WardKeeper({
    required this._api,
    required this._box,
    required this._store,
    required this._now,
    required this._undo,
    required this._canAsk,
    required this._keepInBox,
    required this._syncDuties,
    required this._onFriends,
  });

  static const _keptKey = 'ward';
  static const _missingKey = 'wardMissing';

  final WardApi _api;
  final LocalBox _box;
  final DutyStore _store;
  final DateTime Function() _now;
  final UndoWindow _undo;

  /// Somebody is signed in who the server would answer.
  final bool Function() _canAsk;

  /// Writes to the box, together with whose it is.
  final void Function(String key, Object value) _keepInBox;
  final Future<void> Function() _syncDuties;

  /// Somebody in the ward became a friend, or was asked to be one.
  final Future<void> Function() _onFriends;

  /// The server has wards, as far as it is known.
  final isOffered = false.obs;

  /// Where I stand, null until the server answered for the first time.
  final mine = Rxn<MyWard>();

  /// What was read of it, by the first day of the month.
  final rosters = Rx<Map<DateTime, WardRoster>>(const {});

  /// The server could not be asked the last time. What is there is from
  /// before.
  final isBehind = false.obs;

  /// The way in for others, once it was asked for.
  final invite = Rxn<WardInvite>();

  /// What the rosters say on days I would rather have my own way.
  final own = Rx<Map<DateTime, String>>(const {});

  /// Whose the rows of the roster were that was last put in from this phone,
  /// empty where a row was left out. The next photo is easier to read with
  /// them. The server tells nobody the names of those who did not come in, so
  /// this phone keeps them, and nobody else.
  List<String> rosterNames = const [];

  Ward? get ward => mine.value?.ward;

  /// When the server last told of it.
  DateTime? get at => _at;
  DateTime? _at;

  bool _isMissing = false;

  /// Goes up with each account. What was asked for in the time of another is
  /// not for this one.
  int _accounts = 0;

  /// Counts what was changed here, which an answer from before knows nothing
  /// of.
  int _changes = 0;

  /// Members who are gone here while the server does not know.
  final _leaving = <int>{};

  /// Months that are as new as the ward itself.
  final _fresh = <DateTime>{};

  /// The month somebody looked at last, besides those around today.
  DateTime? _lookedAt;

  // ---------- What was there before ----------

  /// Finds out whether there are wards at all, as far as an earlier run knew.
  void check({required bool isOffered}) {
    _isMissing = _box.read<bool>(_missingKey) ?? false;
    this.isOffered.value = isOffered && !_isMissing;
  }

  /// Shows what was kept for the account that is signed in.
  void recall() {
    final kept = _box.read<Map<String, dynamic>>(_keptKey);
    if (kept == null) return;
    try {
      final rosters = ServerValue.list(kept['rosters'], WardRoster.fromValue);
      _at = DateTime.fromMillisecondsSinceEpoch(kept['at'] as int);
      own.value = {
        for (final MapEntry(key: day, value: typeId)
            in (kept['own'] as Map<String, dynamic>).entries)
          ServerValue.day(day): typeId as String,
      };
      rosterNames = [...?(kept['names'] as List<dynamic>?)?.cast<String>()];
      mine.value = MyWard.fromValue(kept['mine'] as Map<String, dynamic>);
      this.rosters.value = {for (final roster in rosters) roster.month: roster};
    } catch (_) {
      // Written by another version. The server has it all.
      unawaited(_box.remove(_keptKey).catchError((_) {}));
    }
  }

  /// Forgets what belongs to the account.
  void forget() {
    _accounts++;
    _changes++;
    _running = null;
    _leaving.clear();
    _fresh.clear();
    _lookedAt = null;
    _at = null;
    mine.value = null;
    rosters.value = const {};
    own.value = const {};
    rosterNames = const [];
    invite.value = null;
    isBehind.value = false;
    _box.removeInMemory(_keptKey);
    unawaited(_box.save().catchError((_) {}));
  }

  void _keep() {
    final mine = this.mine.value;
    if (mine == null) return;
    _keepInBox(_keptKey, {
      'mine': mine.toValue(),
      'rosters': [for (final roster in rosters.value.values) roster.toValue()],
      'own': {
        for (final MapEntry(key: day, value: typeId) in own.value.entries)
          AppUtils.formatIsoDate(day): typeId,
      },
      'names': rosterNames,
      'at': _at?.millisecondsSinceEpoch ?? 0,
    });
  }

  // ---------- Asking ----------

  DateTime get _thisMonth {
    final today = AppUtils.calendarDay(_now().toUtc().seoulWallTime);
    return DateTime.utc(today.year, today.month);
  }

  Future<void>? _running;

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
    final account = _accounts;
    while (account == _accounts && _canAsk()) {
      final changes = _changes;
      final result = await _api.getMine();
      if (account != _accounts) return;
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
          _fresh.clear();
          _at = _now();
          _take(data);
        case RequestFail(:final response):
          _failed(response?.statusCode);
          return;
      }
      if (await _readRosters(account)) return;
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

  /// Shows what the server says of my ward, but for those I put out a moment
  /// ago.
  void _take(MyWard next) {
    var ward = next.ward;
    if (ward?.me.id != this.ward?.me.id) {
      // Another ward, or none.
      _fresh.clear();
      _lookedAt = null;
      rosters.value = const {};
      own.value = const {};
      rosterNames = const [];
      invite.value = null;
    }
    if (ward != null && _leaving.isNotEmpty) {
      ward = ward.copyWith(
        members: [
          for (final member in ward.members)
            if (!_leaving.contains(member.id)) member,
        ],
      );
    }
    mine.value = MyWard(ward: ward, application: next.application);
    _keep();
  }

  /// Reads the months around today, and the one somebody looks at. Whether
  /// nothing else came between.
  Future<bool> _readRosters(int account) async {
    final ward = this.ward;
    if (ward == null) return true;
    final changes = _changes;
    final now = _thisMonth;
    final next = DateTime.utc(now.year, now.month + 1);
    final months = {now, if (ward.hasRosterOf(next)) next, ?_lookedAt};
    final answers = await Future.wait([
      for (final month in months) _api.getRoster(month),
    ]);
    if (account != _accounts) return true;
    if (changes != _changes) return false;
    final found = {...rosters.value};
    // Rosters of long ago are not worth their place on the phone.
    found.removeWhere(
      (month, _) => !months.contains(month) && month.isBefore(now),
    );
    for (final (index, month) in months.indexed) {
      if (answers[index] case RequestSuccess<WardRoster>(:final data)) {
        found[month] = data;
        _fresh.add(month);
      } else {
        isBehind.value = true;
      }
    }
    rosters.value = found;
    _keep();
    return true;
  }

  /// Sees to it that [month] is there. The months around today are already.
  Future<void> loadMonth(DateTime month) async {
    final first = DateTime.utc(month.year, month.month);
    if (first != _thisMonth) _lookedAt = first;
    if (ward == null || !_canAsk()) return;
    // This month comes with the ward itself.
    if (first == _thisMonth && _running != null) return _running;
    if (!_fresh.add(first)) return;
    final account = _accounts;
    final changes = _changes;
    final result = await _api.getRoster(first);
    if (account != _accounts || ward == null) return;
    if (result is RequestSuccess<WardRoster> && changes == _changes) {
      _put(result.data);
    } else {
      _fresh.remove(first);
    }
  }

  void _put(WardRoster roster) {
    rosters.value = {...rosters.value, roster.month: roster};
    _fresh.add(roster.month);
    _keep();
  }

  // ---------- Changes ----------

  /// Asks the server once more, whatever it is asked already.
  Future<void> _again() {
    _changes++;
    return refresh();
  }

  void _show(MyWard next) {
    _changes++;
    _take(next);
  }

  /// Shows [next], if given, while [send] tells the server. What it answers is
  /// how things stand; where it says no, they go back to what they were.
  Future<RequestResult<MyWard>> _change(
    Future<RequestResult<MyWard>> Function() send, {
    Ward? next,
  }) async {
    final account = _accounts;
    final before = mine.value;
    if (next != null) _show(MyWard(ward: next));
    final shown = mine.value;
    final result = await send();
    if (account != _accounts) return result;
    final isUntouched = identical(mine.value, shown);
    switch (result) {
      case RequestSuccess(:final data) when isUntouched:
        _show(data);
      case RequestFail(:final response) when isUntouched:
        if (next != null && before != null) _show(before);
        // It may know something of the ward that I do not.
        if (response?.statusCode case final status?
            when status >= 400 && status < 500) {
          unawaited(_again());
        }
      case _:
        unawaited(_again());
    }
    return result;
  }

  Future<RequestResult<MyWard>> saveRules({
    bool? asksFirst,
    bool? isOpenToUploads,
  }) {
    final next = ward!.copyWith(
      asksFirst: asksFirst,
      isOpenToUploads: isOpenToUploads,
    );
    return _change(
      () => _api.saveRules(
        asksFirst: next.asksFirst,
        isOpenToUploads: next.isOpenToUploads,
      ),
      next: next,
    );
  }

  Future<RequestResult<MyWard>> saveMembership({
    WardVisibility? visibility,
    bool? hearsOfRosters,
  }) {
    final ward = this.ward!;
    final me = ward.me.copyWith(
      visibility: visibility,
      hearsOfRosters: hearsOfRosters,
    );
    return _change(
      () => _api.saveMembership(
        visibility: me.visibility,
        hearsOfRosters: me.hearsOfRosters,
      ),
      next: ward.copyWith(me: me),
    );
  }

  Future<RequestResult<MyWard>> setUploader(
    WardMember member, {
    required bool isUploader,
  }) => _change(
    () => _api.setUploader(member.id, isUploader: isUploader),
    next: ward!.withMember(
      member.id,
      (member) => member.copyWith(isUploader: isUploader),
    ),
  );

  /// Leaves looking after the ward to [successor], and stays in it.
  Future<RequestResult<MyWard>> handOver(WardMember successor) async {
    // Whoever is on the way out goes while I may still put them out.
    await _undo.close();
    return _change(() => _api.handOver(successor.id));
  }

  /// Looks for me in the rosters as [name]. What they have for it fills my
  /// calendar.
  Future<RequestResult<MyWard>> saveMyName(
    String name, {
    bool evenIfMissing = false,
  }) async {
    final account = _accounts;
    final result = await _change(
      () => _api.saveMyName(name, evenIfMissing: evenIfMissing),
    );
    if (account == _accounts && result is RequestSuccess) await _filled();
    return result;
  }

  /// Fetches what a roster just put into my calendar, and into the others'.
  Future<void> _filled() => Future.wait([_again(), _syncDuties()]);

  Ward _without(WardJoinRequest request) => _withoutAll([request.id]);

  Ward _withoutAll(List<int> ids) => ward!.copyWith(
    requests: [
      for (final other in ward!.requests)
        if (!ids.contains(other.id)) other,
    ],
  );

  /// Lets somebody in. Their duties are in the rosters from then on.
  Future<RequestResult<MyWard>> accept(WardJoinRequest request) async {
    final result = await _change(
      () => _api.acceptRequest(request.id),
      next: _without(request),
    );
    if (result is RequestSuccess) await _again();
    return result;
  }

  /// Turns somebody down without a word to them.
  Future<RequestResult<bool>> decline(WardJoinRequest request) async {
    final account = _accounts;
    _show(MyWard(ward: _without(request)));
    final result = await _api.declineRequest(request.id);
    if (account == _accounts && result is RequestFail) unawaited(_again());
    return result;
  }

  /// Lets all of [requests] in.
  Future<ManyAnswers> acceptAll(List<WardJoinRequest> requests) =>
      _answer(requests, _api.acceptRequest);

  /// Turns all of [requests] down without a word to them.
  Future<ManyAnswers> declineAll(List<WardJoinRequest> requests) =>
      _answer(requests, _api.declineRequest);

  Future<ManyAnswers> _answer(
    List<WardJoinRequest> requests,
    Future<RequestResult<Object?>> Function(int id) send,
  ) async {
    final account = _accounts;
    final before = mine.value;
    final ids = [for (final request in requests) request.id];
    _show(MyWard(ward: _withoutAll(ids)));
    final answers = await ManyAnswers.send(
      ids,
      send,
      isOver: () => account != _accounts,
    );
    if (account != _accounts) return answers;
    if (answers.left.isNotEmpty && before != null) _show(before);
    await _again();
    return answers;
  }

  /// Puts [member] out of the ward, once it cannot be taken back any more.
  void remove(WardMember member) {
    // Before the next goes: it may be about the same person.
    unawaited(_undo.close());
    final account = _accounts;
    final before = mine.value!;
    _leaving.add(member.id);
    _show(before);
    final shown = mine.value;
    void comeBack() {
      _leaving.remove(member.id);
      if (account != _accounts) return;
      identical(mine.value, shown) ? _show(before) : unawaited(_again());
    }

    _undo.open(
      send: () async {
        final result = await _api.removeMember(member.id);
        if (account != _accounts) return;
        if (result is RequestFail) return comeBack();
        await _again();
        _leaving.remove(member.id);
      },
      takeBack: comeBack,
    );
  }

  /// Goes out of the ward, which is left to [successor] if I looked after it.
  Future<RequestResult<bool>> leave({WardMember? successor}) async {
    // Whoever is on the way out goes before me.
    await _undo.close();
    final account = _accounts;
    final result = await _api.leave(successorId: successor?.id);
    if (account != _accounts) return result;
    if (result is RequestSuccess) {
      _show(MyWard.none);
    } else {
      unawaited(_again());
    }
    return result;
  }

  /// Asks [member] to be friends, who may have asked me before: then we are.
  Future<RequestResult<int?>> befriend(WardMember member) async {
    final result = await _api.befriend(member.id);
    if (result is RequestSuccess) await _onFriends();
    return result;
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
    _api.create(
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
  }) => _enter(_api.join(invited.token, name: name, visibility: visibility));

  Future<RequestResult<MyWard>> _enter(
    Future<RequestResult<MyWard>> asked,
  ) async {
    final account = _accounts;
    final result = await _change(() => asked);
    if (account == _accounts &&
        result is RequestSuccess<MyWard> &&
        result.data.ward != null) {
      await _filled();
    }
    return result;
  }

  /// No longer waits to be let in.
  Future<RequestResult<bool>> dropApplication() async {
    final account = _accounts;
    final result = await _api.dropApplication();
    if (account == _accounts) {
      result is RequestSuccess ? _show(MyWard.none) : unawaited(_again());
    }
    return result;
  }

  Future<RequestResult<WardInvite>> loadInvite() => _invited(_api.getInvite());

  /// Makes another code and link. Those handed out before lead nowhere from
  /// now on.
  Future<RequestResult<WardInvite>> renewInvite() =>
      _invited(_api.renewInvite());

  Future<RequestResult<WardInvite>> _invited(
    Future<RequestResult<WardInvite>> asked,
  ) async {
    final account = _accounts;
    final result = await asked;
    if (account == _accounts && result is RequestSuccess<WardInvite>) {
      invite.value = result.data;
    }
    return result;
  }

  // ---------- Rosters ----------

  /// Puts a month in for everybody. [names] are those of all rows, for the next
  /// time.
  Future<RequestResult<WardRoster>> upload(
    WardSheet sheet, {
    List<String>? names,
  }) async {
    final account = _accounts;
    final result = await _api.saveRoster(sheet);
    if (account == _accounts && result is RequestSuccess<WardRoster>) {
      if (names != null) rosterNames = names;
      _put(result.data);
      // It is in. How it changed mine comes when it comes.
      unawaited(_filled());
    }
    return result;
  }

  /// Takes a month away again. What it filled in everybody's calendar goes
  /// with it.
  Future<RequestResult<bool>> deleteRoster(DateTime month) async {
    final account = _accounts;
    final result = await _api.deleteRoster(month);
    if (account == _accounts && result is RequestSuccess) {
      _fresh.remove(month);
      rosters.value = {...rosters.value}..remove(month);
      await _filled();
    }
    return result;
  }

  /// What the member [id] does, as far as months of it are at hand.
  SharedRoster rosterOf(int id) => SharedRoster(
    days: {
      for (final roster in rosters.value.values)
        for (final person in roster.people)
          if (person.memberId == id) ...person.roster.days,
    },
  );

  /// The days on which the roster says something else than my calendar, which
  /// may have changed since the server compared them.
  Map<DateTime, String> differencesIn(DateTime month) {
    final roster = _store.roster.value;
    return {
      for (final MapEntry(key: day, value: typeId)
          in (rosters.value[month]?.differences ?? const {}).entries)
        if (roster.dayOf(day).typeId != typeId) day: typeId,
    };
  }

  /// Those of [days] on which the two differ, with what the roster says.
  Map<DateTime, String> differencesOn(Iterable<DateTime> days) => {
    for (final day in days)
      day: ?differencesIn(DateTime.utc(day.year, day.month))[day],
  };

  /// The days still to come on which the two differ, but for those I settled.
  List<DateTime> get openDifferences {
    final today = AppUtils.calendarDay(_now().toUtc().seoulWallTime);
    return [
      for (final month in [
        _thisMonth,
        DateTime.utc(today.year, today.month + 1),
      ])
        for (final MapEntry(key: day, value: typeId) in differencesIn(
          month,
        ).entries)
          if (!day.isBefore(today) && own.value[day] != typeId) day,
    ]..sort();
  }

  /// Writes what the roster of the ward says on [days] into my calendar, and
  /// gives what was there.
  Map<DateTime, String?> follow(Iterable<DateTime> days) =>
      _store.setDuties(differencesOn(days));

  /// Leaves [days] as I have them. They are settled until the roster says
  /// something new.
  void keepOwn(Iterable<DateTime> days) {
    final first = _thisMonth;
    own.value = {
      for (final MapEntry(key: day, value: typeId) in own.value.entries)
        if (!day.isBefore(first)) day: typeId,
      ...differencesOn(days),
    };
    _keep();
  }
}
