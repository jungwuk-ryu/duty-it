import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/services/friends/many_answers.dart';
import 'package:duty_it/app/services/friends/ward_api.dart';
import 'package:duty_it/app/services/friends/wards.dart';
import 'package:get/get.dart';

/// Keeps one of my [Wards] at hand: who is in it, and who works when.
class WardKeeper {
  WardKeeper(this._wards, int this.id) : _api = _wards.api.of(id);

  /// Stands where there is no ward.
  WardKeeper.none(this._wards) : id = null, _api = _wards.api;

  /// As [toValue] had it.
  factory WardKeeper.fromValue(Wards wards, Map<String, dynamic> kept) {
    final ward = Ward.fromValue(kept['ward'] as Map<String, dynamic>);
    final rosters = ServerValue.list(kept['rosters'], WardRoster.fromValue);
    return WardKeeper(wards, ward.me.id)
      .._ward.value = ward
      ..rosterNames = [...?(kept['names'] as List<dynamic>?)?.cast<String>()]
      ..own.value = {
        for (final MapEntry(key: day, value: typeId)
            in (kept['own'] as Map<String, dynamic>).entries)
          ServerValue.day(day): typeId as String,
      }
      ..rosters.value = {for (final roster in rosters) roster.month: roster};
  }

  final Wards _wards;
  final WardApi _api;

  /// The number I have in it, null without a ward.
  final int? id;

  /// Null once I am out of it.
  Ward? get ward => _ward.value;
  final _ward = Rxn<Ward>();

  /// What was read of it, by the first day of the month.
  final rosters = Rx<Map<DateTime, WardRoster>>(const {});

  /// The way in for others, once it was asked for.
  final invite = Rxn<WardInvite>();

  /// What the rosters say on days I would rather have my own way.
  final own = Rx<Map<DateTime, String>>(const {});

  /// Whose the rows of the roster were that was last put in from this phone,
  /// empty where a row was left out. The next photo is easier to read with
  /// them. The server tells nobody the names of those who did not come in, so
  /// this phone keeps them, and nobody else.
  List<String> rosterNames = const [];

  /// Members who are gone here while the server does not know.
  final _leaving = <int>{};

  /// Months that are as new as the ward itself.
  final _fresh = <DateTime>{};

  /// The month somebody looked at last, besides those around today.
  DateTime? _lookedAt;

  /// For keeping on the phone.
  Map<String, dynamic>? toValue() => switch (ward) {
    null => null,
    final ward => {
      'ward': ward.toValue(),
      'rosters': [for (final roster in rosters.value.values) roster.toValue()],
      'own': {
        for (final MapEntry(key: day, value: typeId) in own.value.entries)
          AppUtils.formatIsoDate(day): typeId,
      },
      'names': rosterNames,
    },
  };

  // ---------- Asking ----------

  /// Shows what the server says of it, but for those I put out a moment ago.
  /// Without a [next] I am no longer in it.
  void take(Ward? next) {
    _ward.value = next == null || _leaving.isEmpty
        ? next
        : next.copyWith(
            members: [
              for (final member in next.members)
                if (!_leaving.contains(member.id)) member,
            ],
          );
  }

  /// Reads the months around today, and the one somebody looks at. Whether
  /// nothing else came between.
  Future<bool> readRosters() async {
    _fresh.clear();
    final ward = this.ward;
    if (ward == null) return true;
    final (account, changes) = (_wards.account, _wards.changes);
    final now = _wards.thisMonth;
    final next = DateTime.utc(now.year, now.month + 1);
    final months = {now, if (ward.hasRosterOf(next)) next, ?_lookedAt};
    final answers = await Future.wait([
      for (final month in months) _api.getRoster(month),
    ]);
    if (account != _wards.account) return true;
    if (changes != _wards.changes) return false;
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
        _wards.isBehind.value = true;
      }
    }
    rosters.value = found;
    _wards.keep();
    return true;
  }

  /// Sees to it that [month] is there. The months around today are already.
  Future<void> loadMonth(DateTime month) async {
    final first = DateTime.utc(month.year, month.month);
    if (first != _wards.thisMonth) _lookedAt = first;
    if (ward == null || !_wards.canAsk) return;
    // This month comes with the ward itself.
    if (first == _wards.thisMonth && _wards.running != null) {
      return _wards.running;
    }
    if (!_fresh.add(first)) return;
    final (account, changes) = (_wards.account, _wards.changes);
    final result = await _api.getRoster(first);
    if (account != _wards.account || ward == null) return;
    if (result is RequestSuccess<WardRoster> && changes == _wards.changes) {
      _put(result.data);
    } else {
      _fresh.remove(first);
    }
  }

  void _put(WardRoster roster) {
    rosters.value = {...rosters.value, roster.month: roster};
    _fresh.add(roster.month);
    _wards.keep();
  }

  // ---------- Changes ----------

  void _show(Ward next) {
    _wards.changed();
    take(next);
    _wards.keep();
  }

  /// Shows [next], if given, while [send] tells the server. What it answers is
  /// how things stand; where it says no, they go back to what they were.
  Future<RequestResult<MyWard>> _change(
    Future<RequestResult<MyWard>> Function() send, {
    Ward? next,
  }) async {
    final account = _wards.account;
    final before = ward;
    if (next != null) _show(next);
    final shown = ward;
    final result = await send();
    if (account != _wards.account) return result;
    final isUntouched = identical(ward, shown);
    switch (result) {
      case RequestSuccess(data: MyWard(:final ward?)) when isUntouched:
        _show(ward);
      case RequestFail(:final response) when isUntouched:
        if (next != null && before != null) _show(before);
        // It may know something of the ward that I do not.
        if (response?.statusCode case final status?
            when status >= 400 && status < 500) {
          unawaited(_wards.again());
        }
      case _:
        unawaited(_wards.again());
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
    await _wards.undo.close();
    return _change(() => _api.handOver(successor.id));
  }

  /// Looks for me in the rosters as [name]. What they have for it fills my
  /// calendar.
  Future<RequestResult<MyWard>> saveMyName(
    String name, {
    bool evenIfMissing = false,
  }) async {
    final account = _wards.account;
    final result = await _change(
      () => _api.saveMyName(name, evenIfMissing: evenIfMissing),
    );
    if (account == _wards.account && result is RequestSuccess) {
      await _wards.filled();
    }
    return result;
  }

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
    if (result is RequestSuccess) await _wards.again();
    return result;
  }

  /// Turns somebody down without a word to them.
  Future<RequestResult<bool>> decline(WardJoinRequest request) async {
    final account = _wards.account;
    _show(_without(request));
    final result = await _api.declineRequest(request.id);
    if (account == _wards.account && result is RequestFail) {
      unawaited(_wards.again());
    }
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
    final account = _wards.account;
    final before = ward;
    final ids = [for (final request in requests) request.id];
    _show(_withoutAll(ids));
    final answers = await ManyAnswers.send(
      ids,
      send,
      isOver: () => account != _wards.account,
    );
    if (account != _wards.account) return answers;
    if (answers.left.isNotEmpty && before != null) _show(before);
    await _wards.again();
    return answers;
  }

  /// Puts [member] out of the ward, once it cannot be taken back any more.
  void remove(WardMember member) {
    // Before the next goes: it may be about the same person.
    unawaited(_wards.undo.close());
    final account = _wards.account;
    final before = ward!;
    _leaving.add(member.id);
    _show(before);
    final shown = ward;
    void comeBack() {
      _leaving.remove(member.id);
      if (account != _wards.account || ward == null) return;
      identical(ward, shown) ? _show(before) : unawaited(_wards.again());
    }

    _wards.undo.open(
      send: () async {
        final result = await _api.removeMember(member.id);
        if (account != _wards.account) return;
        if (result is RequestFail) return comeBack();
        await _wards.again();
        _leaving.remove(member.id);
      },
      takeBack: comeBack,
    );
  }

  /// Goes out of the ward, which is left to [successor] if I looked after it.
  Future<RequestResult<bool>> leave({WardMember? successor}) async {
    // Whoever is on the way out goes before me.
    await _wards.undo.close();
    final account = _wards.account;
    final result = await _api.leave(successorId: successor?.id);
    if (account != _wards.account) return result;
    if (result is RequestSuccess) _wards.drop(this);
    // Its days may have been another's, which I am still in.
    if (result is! RequestSuccess || _wards.all.isNotEmpty) {
      unawaited(_wards.again());
    }
    return result;
  }

  /// Asks [member] to be friends, who may have asked me before: then we are.
  Future<RequestResult<int?>> befriend(WardMember member) async {
    final result = await _api.befriend(member.id);
    if (result is RequestSuccess) await _wards.onFriends();
    return result;
  }

  // ---------- Coming in ----------

  Future<RequestResult<WardInvite>> loadInvite() => _invited(_api.getInvite());

  /// Makes another code and link. Those handed out before lead nowhere from
  /// now on.
  Future<RequestResult<WardInvite>> renewInvite() =>
      _invited(_api.renewInvite());

  Future<RequestResult<WardInvite>> _invited(
    Future<RequestResult<WardInvite>> asked,
  ) async {
    final account = _wards.account;
    final result = await asked;
    if (account == _wards.account && result is RequestSuccess<WardInvite>) {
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
    final account = _wards.account;
    final result = await _api.saveRoster(sheet);
    if (account == _wards.account && result is RequestSuccess<WardRoster>) {
      if (names != null) rosterNames = names;
      _put(result.data);
      // It is in. How it changed mine comes when it comes.
      unawaited(_wards.filled());
    }
    return result;
  }

  /// Takes a month away again. What it filled in everybody's calendar goes
  /// with it.
  Future<RequestResult<bool>> deleteRoster(DateTime month) async {
    final account = _wards.account;
    final result = await _api.deleteRoster(month);
    if (account == _wards.account && result is RequestSuccess) {
      _fresh.remove(month);
      rosters.value = {...rosters.value}..remove(month);
      await _wards.filled();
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
    final roster = _wards.store.roster.value;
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
    final today = _wards.today;
    return [
      for (final month in [
        _wards.thisMonth,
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
      _wards.store.setDuties(differencesOn(days));

  /// Leaves [days] as I have them. They are settled until the roster says
  /// something new.
  void keepOwn(Iterable<DateTime> days) {
    final first = _wards.thisMonth;
    own.value = {
      for (final MapEntry(key: day, value: typeId) in own.value.entries)
        if (!day.isBefore(first)) day: typeId,
      ...differencesOn(days),
    };
    _wards.keep();
  }
}
