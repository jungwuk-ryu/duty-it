import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_links.dart';
import 'package:duty_it/app/services/friends/friend_room_visit.dart';
import 'package:duty_it/app/services/friends/many_answers.dart';
import 'package:duty_it/app/services/friends/past_days_off.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/services/friends/wards.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Keeps the friends of the signed-in account at hand, for as far back as the
/// server last answered, wherever it knows of friends at all.
///
/// Changes show at once and go to the server after. It refuses few of them,
/// and what it refuses goes back to how it was.
class FriendService extends GetxService with WidgetsBindingObserver {
  FriendService({
    required this._store,
    required this.api,
    required this._isOffered,
    required this._currentUid,
    required this._authChanges,
    this._now = DateTime.now,
    LocalBox? box,
    this._isOnWeb,
  }) : _box = box ?? LocalBox(boxName);

  factory FriendService.firebase(DutyStore store) {
    final auth = FirebaseAuth.instance;
    return FriendService(
      store: store,
      api: FriendApi(Get.find<ApiClient>()),
      isOffered: () => Get.find<AuthService>().listsDevices,
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
    );
  }

  static FriendService? get current =>
      Get.isRegistered<FriendService>() ? Get.find<FriendService>() : null;

  /// Other people's rosters are in a box of their own, which goes with the
  /// account they were shown to.
  static const boxName = 'friends';
  static const _bookKey = 'book';
  static const _ownerKey = 'owner';
  static const _missingKey = 'missing';
  static const _besideKey = 'beside';

  final FriendApi api;
  final DutyStore _store;
  final bool Function() _isOffered;
  final String? Function() _currentUid;
  final Stream<String?> _authChanges;
  final DateTime Function() _now;
  final LocalBox _box;

  /// Whether the website has a page at an address, for tests to say.
  final Future<bool?> Function(String url)? _isOnWeb;

  /// The server has friends, as far as it is known. Nothing of them is on the
  /// screen before.
  final isOffered = false.obs;
  final isSignedIn = false.obs;
  final book = const FriendBook().obs;

  /// The server could not be asked the last time. What is there is from before.
  final isBehind = false.obs;

  final undo = UndoWindow();

  final _besideId = Rxn<int>();

  /// The friends who show me anything of their days.
  List<Friend> get withDays => [
    for (final friend in book.value.friends)
      if (!friend.sharesWithMe.hidesRoster) friend,
  ];

  /// The friends who show me when they are off.
  List<Friend> get withDaysOff => [
    for (final friend in book.value.friends)
      if (friend.sharesWithMe.shows(SharePart.daysOff)) friend,
  ];

  late final _past = PastDaysOff(api: api, now: _now);

  /// The days they have off, those of [year] all among them. Null while the
  /// server has not told of all of them: of this month with everything else,
  /// and of those before it once [lookAtDaysOff] asks.
  Map<Friend, Set<DateTime>>? daysOffIn(int year) {
    final book = this.book.value;
    final at = book.at?.toUtc().seoulWallTime;
    if (at == null || !AppUtils.calendarDay(at).isAfter(_span.from)) {
      return null;
    }
    return _past.of(year, {
      for (final friend in withDaysOff) friend: book.rosterOf(friend.id),
    });
  }

  Future<void> lookAtDaysOff(int year) async {
    if (_uid != null && isOffered.value) await _past.look(year, withDaysOff);
  }

  /// The friend whose days stand under mine in the calendar.
  Friend? get beside => switch (_besideId.value) {
    final id? => book.value.friend(id),
    null => null,
  };

  /// Lays the roster of the friend [id] under mine, until another or none is
  /// picked.
  void layBeside(int? id) {
    _besideId.value = id;
    unawaited(
      (id == null ? _box.remove(_besideKey) : _box.write(_besideKey, id))
          .catchError((_) {}),
    );
  }

  /// The room I am in, while everybody in one place becomes friends.
  late final room = FriendRoomVisit(api: api, onFriends: _again);

  /// The ways to me over the web.
  late final links = FriendLinks(
    api: api,
    box: _box,
    now: _now,
    isThere: _isOnWeb,
  );

  /// The wards I work on, for those who are in them with me.
  late final wards = Wards(
    api: api.ward,
    box: _box,
    store: _store,
    now: _now,
    undo: undo,
    canAsk: () => _uid != null && _isOffered(),
    keepInBox: _write,
    syncDuties: () async => DutySyncService.current?.sync(),
    onFriends: _again,
  );

  /// The one of them that is looked at.
  WardKeeper get ward => wards.current;

  /// The name friends see, once it was asked for.
  final profile = Rxn<MyProfile>();

  StreamSubscription<String?>? _authSubscription;
  StreamSubscription<DutySpaceSettings>? _settingsChanges;
  String? _uid;
  bool _hasFriends = false;
  bool _isMissing = false;
  Future<void>? _running;

  /// Counts what was changed here, which an answer from before knows nothing
  /// of.
  int _changes = 0;

  /// Friends and meetups that are gone here while the server does not know.
  final _leaving = <int>{};
  final _cancelling = <DateTime>{};

  static const _staleAfter = Duration(minutes: 1);

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _uid = _currentUid();
    _hasFriends = _isForFriends(_store.settings.value.role);
    _authSubscription = _authChanges.listen((_) => _checkAccount());
    _settingsChanges = _store.settings.listen((settings) {
      final had = _hasFriends;
      _hasFriends = _isForFriends(settings.role);
      if (_hasFriends && !had) unawaited(check());
    });
    unawaited(_open());
  }

  Future<void> _open() async {
    await _box.initStorage;
    if (isClosed) return;
    _isMissing = _box.read<bool>(_missingKey) ?? false;
    _recall();
    await check();
  }

  /// Shows what was kept for the account that is signed in.
  void _recall() {
    final uid = _uid;
    isSignedIn.value = uid != null;
    final owner = _box.read<String>(_ownerKey);
    if (owner != null && owner != uid) _forget();
    if (uid == null || owner != uid) return;
    wards.recall();
    _besideId.value = _box.read<int>(_besideKey);
    final kept = _box.read<Map<String, dynamic>>(_bookKey);
    if (kept == null) return;
    try {
      book.value = FriendBook.fromValue(kept);
    } catch (_) {
      // Written by another version. The server has it all.
      unawaited(_box.remove(_bookKey).catchError((_) {}));
    }
  }

  void _forget() {
    wards.forget();
    book.value = const FriendBook();
    _besideId.value = null;
    isBehind.value = false;
    _leaving.clear();
    _cancelling.clear();
    _box
      ..removeInMemory(_ownerKey)
      ..removeInMemory(_bookKey)
      ..removeInMemory(_besideKey);
    unawaited(_box.save().catchError((_) {}));
  }

  void _checkAccount() {
    final uid = _currentUid();
    if (isClosed || uid == _uid) return;
    _uid = uid;
    _changes++;
    profile.value = null;
    room.leaveBehind();
    links.forget();
    wards.forget();
    _past.forget();
    _recall();
    unawaited(check());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    unawaited(_settingsChanges?.cancel());
    undo.dispose();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _checkAccount();
    if (book.value.at != null) unawaited(refreshIfOld());
  }

  /// Whether there is anything to ask the server for. One that has no friends
  /// is asked again each time the app starts.
  Future<void> check() async {
    isOffered.value = _isOffered() && !_isMissing;
    wards.check(isOffered: _isOffered());
    if (_isOffered() && _hasFriends && _uid != null) await refresh();
  }

  /// Whether there is a place for friends on the calendar of a [role]: beside
  /// the roster, or for those who start to work together.
  static bool _isForFriends(DutyRole? role) =>
      role == DutyRole.nurse || role == DutyRole.waiting;

  /// Tells the server what can still be taken back, before the person signs
  /// out.
  Future<void> finish() =>
      undo.close().timeout(const Duration(seconds: 3), onTimeout: () {});

  Future<void> refreshIfOld() async {
    final at = book.value.at;
    if (at != null && _now().difference(at).abs() < _staleAfter) return;
    await refresh();
  }

  /// Asks the server for everything. Calls made meanwhile share the answer.
  Future<void> refresh() => Future.wait([
    _running ??= _refresh().whenComplete(() => _running = null),
    wards.refresh(),
  ]);

  Future<void> _refresh() async {
    while (!isClosed) {
      final uid = _uid;
      if (uid == null || !_isOffered()) return;
      final changes = _changes;
      final next = await _read();
      if (isClosed) return;
      // An answer from before a change would undo it on the screen.
      if (uid != _uid || changes != _changes) continue;
      if (next == null) return;
      // Months further away are asked for anew once they are looked at.
      _months.clear();
      book.value = next;
      _keep();
      return;
    }
  }

  /// The days asked for: this month, whose nights may start the day before,
  /// and the next one.
  ({DateTime from, DateTime to}) get _span {
    final today = AppUtils.calendarDay(_now().toUtc().seoulWallTime);
    return (
      from: DateTime.utc(today.year, today.month, 0),
      to: DateTime.utc(today.year, today.month + 2, 0),
    );
  }

  Future<FriendBook?> _read() async {
    final (friends, groups, requests, meetups) = await (
      api.getFriends(),
      api.getGroups(),
      api.getRequests(),
      api.getMeetups(),
    ).wait;
    if (isClosed) return null;
    if (friends is! RequestSuccess<List<Friend>>) {
      _failed(friends);
      return null;
    }
    if (_isMissing) {
      _isMissing = false;
      unawaited(_box.remove(_missingKey).catchError((_) {}));
    }
    isOffered.value = true;

    final before = book.value;
    final rosters = await _readRosters(friends.data, before.rosters);
    if (isClosed) return null;
    isBehind.value =
        rosters == null ||
        groups is RequestFail ||
        requests is RequestFail ||
        meetups is RequestFail;
    var next = before.copyWith(
      friends: friends.data,
      groups: groups is RequestSuccess<List<FriendGroup>> ? groups.data : null,
      requests: requests is RequestSuccess<FriendRequests>
          ? requests.data
          : null,
      meetups: meetups is RequestSuccess<Meetups> ? meetups.data : null,
      rosters: rosters,
      at: isBehind.value ? null : _now(),
    );
    for (final id in _leaving) {
      next = next.without(id);
    }
    for (final day in _cancelling) {
      next = next.withoutMeetup(day);
    }
    return next;
  }

  void _failed(RequestResult<Object?> result) {
    if (result is! RequestFail) return;
    final status = result.response?.statusCode;
    if (status == HttpStatus.notFound ||
        status == HttpStatus.methodNotAllowed) {
      // It has not come to friends yet.
      _isMissing = true;
      isOffered.value = false;
      unawaited(_box.write(_missingKey, true).catchError((_) {}));
      return;
    }
    isBehind.value = true;
  }

  /// The rosters of [friends], null when the server did not answer for all of
  /// them. What is known of other months stays.
  Future<Map<int, SharedRoster>?> _readRosters(
    List<Friend> friends,
    Map<int, SharedRoster> before,
  ) async {
    if (friends.isEmpty) return const {};
    final (:from, :to) = _span;
    final ids = [for (final friend in friends) friend.id];
    final found = await api.readRosters(
      ids,
      from: from,
      to: to,
      isEverybody: true,
    );
    if (found == null) return null;
    return {
      for (final id in ids)
        id: (before[id] ?? SharedRoster.empty).updatedWith(
          found[id] ?? SharedRoster.empty,
          from: from,
          to: to,
        ),
    };
  }

  final _months = <(int, DateTime)>{};

  /// Sees to it that the roster of the friend [id] covers [month]. The months
  /// around today are there already.
  Future<void> loadMonth(int id, DateTime month) async {
    final first = DateTime.utc(month.year, month.month);
    final last = DateTime.utc(month.year, month.month + 1, 0);
    final (:from, :to) = _span;
    if (!first.isBefore(from) && !last.isAfter(to)) return;
    final uid = _uid;
    if (uid == null || !_months.add((id, first))) return;
    final start = DutyRoster.dayAfter(first, -1);
    final result = await api.getRosters(ids: [id], from: start, to: last);
    if (isClosed || uid != _uid) return;
    if (result is! RequestSuccess<Map<int, SharedRoster>>) {
      _months.remove((id, first));
      return;
    }
    final known = book.value;
    if (known.friend(id) == null) return;
    book.value = known.copyWith(
      rosters: {
        ...known.rosters,
        id: known
            .rosterOf(id)
            .updatedWith(
              result.data[id] ?? SharedRoster.empty,
              from: start,
              to: last,
            ),
      },
    );
  }

  /// Brings in those who became friends since the last look, as with a code
  /// that was scanned a moment ago.
  Future<void> lookForNew() async {
    final uid = _uid;
    final known = {
      for (final friend in book.value.friends) friend.id,
      ..._leaving,
    };
    final result = await api.getFriends();
    if (isClosed || uid != _uid || result is! RequestSuccess<List<Friend>>) {
      return;
    }
    if (result.data.any((friend) => !known.contains(friend.id))) {
      await _again();
    }
  }

  void _keep() {
    if (book.value.at != null) _write(_bookKey, book.value.toValue());
  }

  void _write(String key, Object value) {
    final uid = _uid;
    if (uid == null) return;
    _box
      ..writeInMemory(_ownerKey, uid)
      ..writeInMemory(key, value);
    unawaited(_box.save().catchError((_) {}));
  }

  Future<void> loadProfile() async {
    final uid = _uid;
    if (uid == null || profile.value != null) return;
    final result = await api.getMyProfile();
    if (isClosed || uid != _uid) return;
    if (result is RequestSuccess<MyProfile>) profile.value = result.data;
  }

  Future<RequestResult<MyProfile>> saveMyName(String name) async {
    final uid = _uid;
    final result = await api.saveMyName(name);
    if (!isClosed && uid == _uid && result is RequestSuccess<MyProfile>) {
      profile.value = result.data;
    }
    return result;
  }

  /// Says yes to the link behind [token]. Gives the number of the new friend,
  /// or null while they still have to say yes to me.
  Future<RequestResult<int?>> acceptLink(String token) async {
    final result = await api.acceptLink(token);
    if (result is RequestSuccess<int?> && result.data != null) await _again();
    return result;
  }

  /// Asks [member] of a [ward] of mine to be friends, who may have asked me
  /// before: then we are.
  Future<RequestResult<int?>> askColleague(
    WardKeeper ward,
    WardMember member,
  ) async {
    await loadProfile();
    // They know me by my name in the roster, not by my nickname.
    if (profile.value case final profile? when !profile.isChosen) {
      if (ward.ward case final ward?) await saveMyName(ward.me.name);
    }
    return ward.befriend(member);
  }

  /// Takes back what [member] was asked and has not answered.
  Future<RequestResult<bool>> takeBackFrom(WardMember member) async {
    final request = book.value.requests.sent
        .where((request) => request.id == member.friendRequestId)
        .firstOrNull;
    if (request == null) {
      await refresh();
      return RequestSuccess(true);
    }
    final result = await dropRequest(request);
    await wards.refresh();
    return result;
  }

  // ---------- Changes ----------

  void _show(FriendBook next) {
    _changes++;
    book.value = next;
    _keep();
  }

  /// Shows [next] while [send] tells the server, and what was there before
  /// when it says no.
  Future<RequestResult<T>> _change<T>(
    FriendBook next,
    Future<RequestResult<T>> Function() send,
  ) async {
    final uid = _uid;
    final before = book.value;
    _show(next);
    final result = await send();
    if (!isClosed && uid == _uid && result is RequestFail) {
      _putBack(before, next);
    }
    return result;
  }

  /// Goes from [next] back to [before]. Where something else came in since,
  /// only the server knows how it stands.
  void _putBack(FriendBook before, FriendBook next) =>
      identical(book.value, next) ? _show(before) : unawaited(_again());

  FriendBook _withFriends(
    Iterable<int> ids,
    Friend Function(Friend friend) change,
  ) {
    final changed = ids.toSet();
    return book.value.copyWith(
      friends: [
        for (final friend in book.value.friends)
          changed.contains(friend.id) ? change(friend) : friend,
      ],
    );
  }

  Future<RequestResult<bool>> setFavorite(int id, {required bool isFavorite}) =>
      _change(
        _withFriends([id], (friend) => friend.copyWith(isFavorite: isFavorite)),
        () => api.updateFriends([id], isFavorite: isFavorite),
      );

  /// Shows [part] to all of [ids], or no longer.
  Future<RequestResult<bool>> setSharing(
    Iterable<int> ids,
    SharePart part, {
    required bool isShown,
  }) => _change(
    _withFriends(
      ids,
      (friend) =>
          friend.copyWith(shares: friend.shares.change(part, isShown: isShown)),
    ),
    () => api.updateFriends(ids, shares: {part: isShown}),
  );

  /// Ends the friendship with [friend] without a word to them, once it cannot
  /// be taken back any more.
  void endFriendship(Friend friend) =>
      _leave(friend, () => api.endFriendship(friend.id));

  void block(Friend friend) =>
      _leave(friend, () => api.block(friendId: friend.id));

  void _leave(Friend friend, Future<RequestResult<bool>> Function() send) {
    // Before the next goes: it may be about the same friend.
    unawaited(undo.close());
    final uid = _uid;
    final before = book.value;
    final next = before.without(friend.id);
    _leaving.add(friend.id);
    _show(next);
    void comeBack() {
      _leaving.remove(friend.id);
      if (uid == _uid) _putBack(before, next);
    }

    undo.open(
      send: () async {
        final result = await send();
        _leaving.remove(friend.id);
        if (!isClosed && result is RequestFail) comeBack();
      },
      takeBack: comeBack,
    );
  }

  /// Asks the server once more, whatever it is asked already.
  Future<void> _again() {
    _changes++;
    return refresh();
  }

  /// Tells the people behind the app of [friend], who is blocked with that.
  Future<RequestResult<bool>> report(Friend friend, ReportReason reason) =>
      _change(
        book.value.without(friend.id),
        () => api.report(reason, friendId: friend.id),
      );

  Future<RequestResult<FriendGroup>> saveGroup({
    int? id,
    required String name,
    required Iterable<int> friendIds,
  }) async {
    final result = await api.saveGroup(
      id: id,
      name: name,
      friendIds: friendIds,
    );
    if (result is! RequestSuccess<FriendGroup> || isClosed) return result;
    final group = result.data;
    final groups = book.value.groups;
    _show(
      book.value.copyWith(
        groups: groups.any((other) => other.id == group.id)
            ? [for (final other in groups) other.id == group.id ? group : other]
            : [...groups, group],
      ),
    );
    return result;
  }

  Future<RequestResult<bool>> deleteGroup(int id) => _change(
    book.value.copyWith(
      groups: [
        for (final group in book.value.groups)
          if (group.id != id) group,
      ],
    ),
    () => api.deleteGroup(id),
  );

  Future<RequestResult<bool>> saveStartDate(int groupId, DateTime? day) =>
      _change(
        book.value.copyWith(
          groups: [
            for (final group in book.value.groups)
              group.id == groupId ? group.copyWith(startOn: () => day) : group,
          ],
        ),
        () => api.saveStartDate(groupId, day),
      );

  /// Says yes to somebody who asked. They come in with their roster.
  Future<RequestResult<int?>> acceptRequest(FriendRequest request) async {
    final result = await _change(
      _withoutRequest(request),
      () => api.acceptRequest(request.id),
    );
    if (result is RequestSuccess) await _again();
    return result;
  }

  Future<RequestResult<bool>> dropRequest(FriendRequest request) =>
      _change(_withoutRequest(request), () => api.dropRequest(request.id));

  Future<RequestResult<bool>> blockRequest(FriendRequest request) =>
      _change(_withoutRequest(request), () => api.block(requestId: request.id));

  Future<RequestResult<bool>> reportRequest(
    FriendRequest request,
    ReportReason reason,
  ) => _change(
    _withoutRequest(request),
    () => api.report(reason, requestId: request.id),
  );

  /// Says yes to all of [requests].
  Future<ManyAnswers> acceptRequests(List<FriendRequest> requests) =>
      _answer(requests, api.acceptRequest);

  /// Says no to all of [requests], which nobody is told.
  Future<ManyAnswers> dropRequests(List<FriendRequest> requests) =>
      _answer(requests, api.dropRequest);

  Future<ManyAnswers> _answer(
    List<FriendRequest> requests,
    Future<RequestResult<Object?>> Function(int id) send,
  ) async {
    final uid = _uid;
    final before = book.value.requests.received;
    final ids = [for (final request in requests) request.id];
    _show(_withoutRequests(ids));
    final answers = await ManyAnswers.send(
      ids,
      send,
      isOver: () => isClosed || uid != _uid,
    );
    if (isClosed || uid != _uid) return answers;
    if (answers.left.isNotEmpty) {
      final shown = book.value.requests;
      _show(
        book.value.copyWith(
          requests: FriendRequests(
            received: [
              for (final request in before)
                if (answers.left.contains(request.id)) request,
              for (final request in shown.received)
                if (!answers.left.contains(request.id)) request,
            ],
            sent: shown.sent,
          ),
        ),
      );
    }
    await _again();
    return answers;
  }

  FriendBook _withoutRequest(FriendRequest request) =>
      _withoutRequests([request.id]);

  FriendBook _withoutRequests(List<int> ids) => book.value.copyWith(
    requests: FriendRequests(
      received: [
        for (final other in book.value.requests.received)
          if (!ids.contains(other.id)) other,
      ],
      sent: [
        for (final other in book.value.requests.sent)
          if (!ids.contains(other.id)) other,
      ],
    ),
  );

  Future<RequestResult<Meetup>> saveMeetup(Meetup meetup) async {
    // The day may be the one that is being called off.
    await undo.close();
    final result = await api.saveMeetup(meetup);
    if (result is! RequestSuccess<Meetup> || isClosed) return result;
    final others = book.value.withoutMeetup(meetup.day).meetups;
    _show(
      book.value.copyWith(
        meetups: Meetups(
          hosting: [...others.hosting, result.data]
            ..sort((a, b) => a.day.compareTo(b.day)),
          invited: others.invited,
        ),
      ),
    );
    return result;
  }

  /// Calls [meetup] off. Those who were coming hear of it once it cannot be
  /// taken back any more.
  void cancelMeetup(Meetup meetup) {
    unawaited(undo.close());
    final uid = _uid;
    final before = book.value;
    final next = before.withoutMeetup(meetup.day);
    _cancelling.add(meetup.day);
    _show(next);
    void comeBack() {
      _cancelling.remove(meetup.day);
      if (uid == _uid) _putBack(before, next);
    }

    undo.open(
      send: () async {
        final result = await api.cancelMeetup(meetup.day);
        _cancelling.remove(meetup.day);
        if (!isClosed && result is RequestFail) comeBack();
      },
      takeBack: comeBack,
    );
  }

  Future<RequestResult<bool>> answer(
    Invitation invitation, {
    required bool comes,
  }) => _change(
    book.value.copyWith(
      meetups: Meetups(
        hosting: book.value.meetups.hosting,
        invited: [
          for (final other in book.value.meetups.invited)
            other.id == invitation.id
                ? invitation.answered(comes: comes)
                : other,
        ],
      ),
    ),
    () => api.answerInvitation(invitation.id, comes: comes),
  );
}
