import 'dart:convert';

import 'fake_wake_server.dart';
import 'fake_ward_server.dart';

typedef FakeAnswer = (int status, Object? body);

/// What a duty is, as the server tells it.
typedef FakeType = ({
  String kind,
  String letter,
  String name,
  int? start,
  int? end,
  int quarters,
});

/// Somebody with an account, and the roster they keep.
class FakePerson {
  FakePerson(this.id, this.name, {this.role = 'NURSE', this.hasChosen = true});

  final int id;
  String name;
  String? role;
  bool hasChosen;

  /// The types of duty by day, by their ids.
  final duties = <String, String>{};

  /// Types they made themselves, or got with a roster.
  final types = <String, FakeType>{};

  FakeType? typeOn(String day) =>
      types[duties[day]] ?? FakeFriendServer.types[duties[day]];

  /// Puts duties in from [first] on, `-` where there is none.
  void works(String first, String ids) {
    var day = DateTime.parse('${first}T00:00:00Z');
    for (final id in ids.split(' ')) {
      if (id != '-') duties[isoDay(day)] = id;
      day = day.add(const Duration(days: 1));
    }
  }
}

String isoDay(DateTime day) => day.toIso8601String().split('T').first;

String isoTime(DateTime at) =>
    at.toIso8601String().replaceAll('Z', '').split('.').first;

/// One's own side of a friendship: the friend, and what is shown to them.
class _Friendship {
  _Friendship(this.id, this.owner, this.other, this.visibleFrom);

  final int id;
  final int owner;
  final int other;
  final String visibleFrom;
  bool favorite = false;
  final shares = <String, bool>{
    'duty': true,
    'daysOff': true,
    'sleep': false,
    'status': false,
  };
}

class _Group {
  _Group(this.id, this.owner, this.name, this.friendships, [this.gathering]);

  final int id;
  final int owner;
  String name;
  List<int> friendships;
  final int? gathering;
  String? startOn;
}

class _Request {
  _Request(this.id, this.from, this.to, this.at);

  final int id;
  final int from;
  final int to;
  final DateTime at;
  bool isDeclined = false;
}

class _Link {
  _Link(this.id, this.owner, this.kind, this.token, this.at);

  final int id;
  final int owner;
  final String kind;
  final String token;
  final DateTime at;
  bool isClosed = false;

  DateTime get instantUntil => switch (kind) {
    'QR' => at.add(const Duration(minutes: 10)),
    'ONE' => expiresAt,
    _ => at,
  };
  DateTime get expiresAt =>
      at.add(kind == 'QR' ? const Duration(days: 1) : const Duration(days: 7));
}

class _Room {
  _Room(this.id, this.host, this.name, this.code, this.token, this.at);

  final int id;
  final int host;
  final String name;
  final String code;
  final String token;
  final DateTime at;

  /// The people in it, by their number in here.
  final members = <int, int>{};
  bool isClosed = false;
  bool isCompleted = false;
  int? gathering;

  DateTime get expiresAt => at.add(const Duration(minutes: 10));
}

class _Meetup {
  _Meetup(this.host, this.day);

  final int host;
  final String day;
  bool settled = false;
  int? from;
  int? until;

  /// What each friendship of the host answered, with the number their
  /// invitation has.
  final guests = <int, ({int id, String? answer})>{};
}

/// The server says no.
class FakeRefusal implements Exception {
  const FakeRefusal(this.status, this.code);

  static const gone = FakeRefusal(404, 'NOT_FOUND');
  static const wrong = FakeRefusal(400, 'INVALID_REQUEST');
  static const conflict = FakeRefusal(409, 'CONFLICT');

  final int status;
  final String code;
}

/// Friends as the server keeps them, for everybody at once. It answers what
/// the app asks for as one person, in the words of the real one.
class FakeFriendServer {
  FakeFriendServer({required this.now});

  /// Korea's wall clock, in UTC fields.
  final DateTime Function() now;

  final people = <int, FakePerson>{};
  final _friendships = <int, _Friendship>{};
  final _groups = <int, _Group>{};
  final _requests = <int, _Request>{};
  final _links = <int, _Link>{};
  final _rooms = <int, _Room>{};
  final _meetups = <_Meetup>[];
  final _blocks = <int, ({int owner, int other, DateTime at})>{};
  final _dutyLinks = <int, ({String token, bool hidesPast, bool showsSleep})>{};

  /// The wards these people work in. A server from before has none.
  late FakeWardServer? wards = FakeWardServer(this);

  /// How they get up. A server from before knows nothing of it either.
  late FakeWakeServer? wake = FakeWakeServer(this);

  /// Who reported whom, and why.
  final reports = <(int who, int whom, String reason)>[];

  /// Wrong numbers tried since the last right one.
  final _tries = <int, int>{};
  var _last = 0;
  int get _next => ++_last;

  static const types = <String, FakeType>{
    'D': (
      kind: 'DAY',
      letter: 'D',
      name: '데이',
      start: 420,
      end: 900,
      quarters: 0,
    ),
    'E': (
      kind: 'EVENING',
      letter: 'E',
      name: '이브닝',
      start: 900,
      end: 1380,
      quarters: 0,
    ),
    'N': (
      kind: 'NIGHT',
      letter: 'N',
      name: '나이트',
      start: 1380,
      end: 420,
      quarters: 0,
    ),
    'T': (
      kind: 'EDUCATION',
      letter: '교',
      name: '교육',
      start: 540,
      end: 1020,
      quarters: 0,
    ),
    'C': (
      kind: 'CALL',
      letter: 'C',
      name: '콜',
      start: 1080,
      end: 480,
      quarters: 0,
    ),
    'O': (
      kind: 'OFF',
      letter: 'O',
      name: '오프',
      start: null,
      end: null,
      quarters: 0,
    ),
    'V': (
      kind: 'LEAVE',
      letter: '연',
      name: '연차',
      start: null,
      end: null,
      quarters: 4,
    ),
    'hf': (
      kind: 'LEAVE',
      letter: '반',
      name: '반차',
      start: null,
      end: null,
      quarters: 2,
    ),
    'sk': (
      kind: 'LEAVE',
      letter: '병',
      name: '병가',
      start: null,
      end: null,
      quarters: 0,
    ),
  };

  // ---------- Setting the scene ----------

  FakePerson add(String name, {String? role = 'NURSE', bool hasChosen = true}) {
    final id = _next;
    return people[id] = FakePerson(id, name, role: role, hasChosen: hasChosen);
  }

  /// Makes [a] and [b] friends, and gives the number [b] has for [a].
  int connect(FakePerson a, FakePerson b, {String? since}) {
    if (_friendshipOf(a.id, b.id) case final known?) return known.id;
    _requests.removeWhere(
      (_, request) => {request.from, request.to}.containsAll([a.id, b.id]),
    );
    final day = since ?? '${isoDay(now()).substring(0, 7)}-01';
    final mine = _Friendship(_next, a.id, b.id, day);
    final theirs = _Friendship(_next, b.id, a.id, day);
    _friendships[mine.id] = mine;
    _friendships[theirs.id] = theirs;
    return mine.id;
  }

  /// What [owner] shows [other].
  void share(FakePerson owner, FakePerson other, Map<String, bool> shares) =>
      _friendshipOf(owner.id, other.id)!.shares.addAll(shares);

  Map<String, bool> sharesOf(FakePerson owner, FakePerson other) => {
    ..._friendshipOf(owner.id, other.id)!.shares,
  };

  /// [from] would like to be friends with [to].
  int request(FakePerson from, FakePerson to) {
    final request = _Request(_next, from.id, to.id, now());
    _requests[request.id] = request;
    return request.id;
  }

  bool areFriends(FakePerson a, FakePerson b) =>
      _friendshipOf(a.id, b.id) != null;

  /// The number [owner] has for [other] as a friend.
  int? friendIdOf(int owner, int other) => _friendshipOf(owner, other)?.id;

  /// The request by which [from] would like to be friends with [to].
  int? requestIdOf(int from, int to) => _requests.values
      .where((request) => request.from == from && request.to == to)
      .firstOrNull
      ?.id;

  bool hasBlocked(FakePerson a, FakePerson b) => _hasBlocked(a.id, b.id);

  _Friendship? _friendshipOf(int owner, int other) => _friendships.values
      .where((row) => row.owner == owner && row.other == other)
      .firstOrNull;

  bool _hasBlocked(int owner, int other) => _blocks.values.any(
    (block) => block.owner == owner && block.other == other,
  );

  void _disconnect(int a, int b) {
    final rows = [?_friendshipOf(a, b), ?_friendshipOf(b, a)];
    for (final row in rows) {
      _friendships.remove(row.id);
      for (final group in _groups.values) {
        group.friendships.remove(row.id);
      }
      for (final meetup in _meetups) {
        meetup.guests.remove(row.id);
      }
    }
    _meetups.removeWhere((meetup) => meetup.guests.isEmpty);
  }

  void _block(int owner, int other) {
    _disconnect(owner, other);
    _requests.removeWhere(
      (_, request) => {request.from, request.to}.containsAll([owner, other]),
    );
    if (!_hasBlocked(owner, other)) {
      _blocks[_next] = (owner: owner, other: other, at: now());
    }
  }

  // ---------- What is shown of a roster ----------

  static ({int start, int end})? _hours(FakeType? type, {required int later}) {
    if (type == null || type.start == null) return null;
    final end = type.end! > type.start! ? type.end! : type.end! + 1440;
    return (start: type.start! - later * 1440, end: end - later * 1440);
  }

  static String _dayBefore(String day) => isoDay(
    DateTime.parse('${day}T00:00:00Z').subtract(const Duration(days: 1)),
  );

  /// The hours slept after a night that ends on [day].
  static ({int start, int end})? _sleep(
    FakeType? Function(String day) typeOn,
    String day,
  ) {
    final before = typeOn(_dayBefore(day));
    if (before?.kind != 'NIGHT') return null;
    final end = _hours(before, later: 1)!.end;
    return (start: end, end: end + 420);
  }

  /// What others are told of a roster.
  static Map<String, Object> shared(
    FakeType? Function(String day) typeOn,
    Map<String, bool> shares, {
    required String visibleFrom,
    required String from,
    required String to,
  }) {
    final duties = <String, (Map<String, Object?>, List<String>)>{};
    final sleeps = <String, (Map<String, Object?>, List<String>)>{};
    void put(
      Map<String, (Map<String, Object?>, List<String>)> into,
      Map<String, Object?> value,
      String day,
    ) => into.putIfAbsent(jsonEncode(value), () => (value, [])).$2.add(day);

    var day = visibleFrom.compareTo(from) > 0 ? visibleFrom : from;
    while (day.compareTo(to) <= 0) {
      final type = typeOn(day);
      final sleep = _sleep(typeOn, day);
      if (type != null) {
        final isOff = type.kind == 'OFF' || type.kind == 'LEAVE';
        if (isOff && shares['daysOff']!) {
          put(duties, {
            'kind': type.kind,
            'letter': null,
            'name': null,
            'startMinute': null,
            'endMinute': null,
            'partial': type.quarters > 0 && type.quarters < 4,
            'freeFromMinute': sleep?.end,
          }, day);
        } else if (!isOff && shares['duty']!) {
          put(duties, {
            'kind': type.kind,
            'letter': type.letter,
            'name': type.name,
            'startMinute': type.start,
            'endMinute': type.end,
            'partial': false,
            'freeFromMinute': null,
          }, day);
        }
      }
      if (sleep != null && shares['sleep']!) {
        put(sleeps, {'startMinute': sleep.start, 'endMinute': sleep.end}, day);
      }
      day = isoDay(
        DateTime.parse('${day}T00:00:00Z').add(const Duration(days: 1)),
      );
    }
    List<Object> listed(
      Map<String, (Map<String, Object?>, List<String>)> all,
    ) => [
      for (final (value, days) in all.values) {...value, 'dates': days},
    ];
    return {'duties': listed(duties), 'sleeps': listed(sleeps)};
  }

  String _status(FakePerson owner) {
    final time = now();
    final today = isoDay(time);
    final minute = time.hour * 60 + time.minute;
    final type = owner.typeOn(today);
    final before = owner.typeOn(_dayBefore(today));
    for (final (duty, later) in [(before, 1), (type, 0)]) {
      final hours = _hours(duty, later: later);
      if (hours != null && minute >= hours.start && minute < hours.end) {
        return duty!.kind == 'CALL' ? 'ON_CALL' : 'WORKING';
      }
    }
    final sleep = _sleep(owner.typeOn, today);
    if (sleep != null && minute >= sleep.start && minute < sleep.end) {
      return 'SLEEPING';
    }
    if (type == null) return 'UNKNOWN';
    if (const {'OFF', 'LEAVE', 'CALL'}.contains(type.kind)) return 'DAY_OFF';
    return minute < type.start! ? 'BEFORE_WORK' : 'AFTER_WORK';
  }

  // ---------- Answering ----------

  /// Answers what [me] asks for, null for somebody who is not signed in.
  /// [path] is as the app writes it, from `/v1/` on.
  FakeAnswer answer(
    int? me,
    String method,
    String path, {
    Map<String, String> query = const {},
    Object? body,
  }) {
    final sent = body == null
        ? const <String, dynamic>{}
        : jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
    try {
      final (status, value) = _route(
        me,
        method,
        path.split('/').skip(2).toList(),
        query,
        sent,
      );
      return (status, value == null ? null : jsonDecode(jsonEncode(value)));
    } on FakeRefusal catch (refusal) {
      return (
        refusal.status,
        {
          'code': refusal.code,
          'message': refusal.code,
          'timestamp': isoTime(now()),
        },
      );
    }
  }

  FakeAnswer _route(
    int? me,
    String method,
    List<String> path,
    Map<String, String> query,
    Map<String, dynamic> body,
  ) {
    int id([int at = 1]) => int.tryParse(path[at]) ?? (throw FakeRefusal.wrong);
    if (path case ['ward' || 'wards', ...]) {
      return (wards ?? (throw FakeRefusal.gone)).answer(
        me,
        method,
        path,
        query,
        body,
      );
    }
    if (path case [final area, 'open', final token] when method == 'GET') {
      if (area == 'friend-links') return (200, _linkPreview(me, token));
      if (area == 'friend-rooms') {
        return (200, _roomPreview(_openRoom(token: token, viewer: me), me));
      }
    }
    if (me == null) throw const FakeRefusal(401, 'UNAUTHORIZED');
    if (path case ['wake', ...]) {
      return (wake ?? (throw FakeRefusal.gone)).answer(
        me,
        method,
        path,
        query,
        body,
      );
    }
    return switch ((method, path)) {
      ('GET', ['friends']) => (
        200,
        [for (final row in _mine(me)) _friend(row)],
      ),
      ('GET', ['friends', 'duties']) => (200, _friendDuties(me, query)),
      ('PATCH', ['friends']) => (204, _updateFriends(me, body)),
      ('DELETE', ['friends', _]) => (204, _end(me, id())),
      ('GET', ['friend-groups']) => (
        200,
        [
          for (final group in _groups.values)
            if (group.owner == me) _groupValue(group),
        ],
      ),
      ('POST', ['friend-groups']) => (201, _saveGroup(me, null, body)),
      ('PUT', ['friend-groups', _]) => (200, _saveGroup(me, id(), body)),
      ('PUT', ['friend-groups', _, 'start-date']) => (
        204,
        _saveStart(me, id(), body['startOn'] as String?),
      ),
      ('DELETE', ['friend-groups', _]) => (
        204,
        _nothing(() {
          if (_groups[id()]?.owner == me) _groups.remove(id());
        }),
      ),
      ('GET', ['friend-requests']) => (200, _requestsOf(me)),
      ('POST', ['friend-requests', _, 'accept']) => (200, _accept(me, id())),
      ('DELETE', ['friend-requests', _]) => (204, _dropRequest(me, id())),
      ('POST', ['friend-links']) => (201, _createLink(me, body['kind'])),
      ('DELETE', ['friend-links', _]) => (
        204,
        _nothing(() {
          if (_links[id()]?.owner == me) _links[id()]!.isClosed = true;
        }),
      ),
      ('POST', ['friend-links', 'open', final token, 'accept']) => (
        200,
        {'friendId': _acceptLink(me, token)},
      ),
      ('POST', ['friend-rooms']) => (201, _createRoom(me, body)),
      ('POST', ['friend-rooms', 'find']) => (200, _findRoom(me, body['code'])),
      ('POST', ['friend-rooms', 'open', final token, 'join']) => (
        200,
        _join(me, token),
      ),
      ('GET', ['friend-rooms', _]) => (200, _roomValue(_roomOf(me, id()), me)),
      ('POST', ['friend-rooms', _, 'complete']) => (
        200,
        _complete(me, id(), (body['memberIds'] as List).cast<int>().toSet()),
      ),
      ('DELETE', ['friend-rooms', _, 'members', _]) => (
        204,
        _removeMember(me, id(), id(3)),
      ),
      ('GET', ['my-profile']) => (200, _profile(me)),
      ('PUT', ['my-profile']) => (200, _rename(me, body['name'] as String)),
      ('GET', ['user-blocks']) => (
        200,
        [
          for (final MapEntry(key: id, value: block) in _blocks.entries)
            if (block.owner == me)
              {
                'id': id,
                'name': people[block.other]!.name,
                'blockedAt': isoTime(block.at),
              },
        ],
      ),
      ('POST', ['user-blocks']) => (
        204,
        _nothing(() => _block(me, _find(me, body))),
      ),
      ('DELETE', ['user-blocks', _]) => (
        204,
        _nothing(() {
          if (_blocks[id()]?.owner == me) _blocks.remove(id());
        }),
      ),
      ('POST', ['user-reports']) => (
        204,
        _nothing(() {
          final other = _find(me, body['person'] as Map<String, dynamic>);
          reports.add((me, other, body['reason'] as String));
          _block(me, other);
        }),
      ),
      ('GET', ['meetups']) => (200, _meetupsOf(me)),
      ('PUT', ['meetups', 'invitations', _, 'answer']) => (
        204,
        _answerInvitation(me, id(2), body['answer'] as String),
      ),
      ('PUT', ['meetups', final day]) => (200, _saveMeetup(me, day, body)),
      ('DELETE', ['meetups', final day]) => (
        204,
        _nothing(
          () => _meetups.removeWhere(
            (meetup) => meetup.host == me && meetup.day == day,
          ),
        ),
      ),
      ('GET', ['duty-link']) => (200, _dutyLink(me)),
      ('PUT', ['duty-link']) => (200, _openDutyLink(me, body)),
      ('DELETE', ['duty-link']) => (204, _nothing(() => _dutyLinks.remove(me))),
      _ => throw FakeRefusal.gone,
    };
  }

  static Object? _nothing(void Function() act) {
    act();
    return null;
  }

  // ---------- Friends and groups ----------

  List<_Friendship> _mine(int me) => [
    for (final row in _friendships.values)
      if (row.owner == me) row,
  ];

  Map<String, Object?> _friend(_Friendship row) {
    final friend = people[row.other]!;
    final theirs = _friendshipOf(row.other, row.owner)!;
    return {
      'id': row.id,
      'name': friend.name,
      'role': friend.role,
      'favorite': row.favorite,
      'shares': row.shares,
      'sharesWithMe': theirs.shares,
      'visibleFrom': row.visibleFrom,
      'status': theirs.shares['status']! ? _status(friend) : null,
    };
  }

  List<Object> _friendDuties(int me, Map<String, String> query) {
    final from = query['from'] ?? (throw FakeRefusal.wrong);
    final to = query['to'] ?? (throw FakeRefusal.wrong);
    final ids = query['friendIds']?.split(',').map(int.parse).toSet();
    final rows = _mine(me).where((row) => ids?.contains(row.id) ?? true);
    final days = DateTime.parse(to).difference(DateTime.parse(from)).inDays + 1;
    if (days < 1 || days > 366 || days * rows.length > 36600) {
      throw FakeRefusal.wrong;
    }
    return [
      for (final row in rows)
        {
          'friendId': row.id,
          ...shared(
            people[row.other]!.typeOn,
            _friendshipOf(row.other, me)!.shares,
            visibleFrom: row.visibleFrom,
            from: from,
            to: to,
          ),
        },
    ];
  }

  Object? _updateFriends(int me, Map<String, dynamic> body) {
    final ids = (body['friendIds'] as List).cast<int>().toSet();
    if (ids.isEmpty) throw FakeRefusal.wrong;
    for (final row in _mine(me)) {
      if (!ids.contains(row.id)) continue;
      row.favorite = body['favorite'] as bool? ?? row.favorite;
      final shares = body['shares'] as Map<String, dynamic>? ?? const {};
      for (final MapEntry(key: part, value: isShown) in shares.entries) {
        if (isShown != null) row.shares[part] = isShown as bool;
      }
    }
    return null;
  }

  Object? _end(int me, int id) {
    final row = _friendships[id];
    if (row?.owner == me) _disconnect(me, row!.other);
    return null;
  }

  Map<String, Object?> _groupValue(_Group group) => {
    'id': group.id,
    'name': group.name,
    'friendIds': group.friendships,
    'gathering': group.gathering != null,
    'startOn': group.startOn,
    'startDates': [
      for (final other in _groups.values)
        if (group.gathering != null &&
            other.gathering == group.gathering &&
            other.startOn != null)
          if (_friendshipOf(group.owner, other.owner) case final friend?)
            {'friendId': friend.id, 'startOn': other.startOn},
    ],
  };

  Map<String, Object?> _saveGroup(int me, int? id, Map<String, dynamic> body) {
    final name = (body['name'] as String).trim();
    if (name.isEmpty) throw FakeRefusal.wrong;
    final ids = (body['friendIds'] as List).cast<int>();
    final friends = [
      for (final row in _mine(me))
        if (ids.contains(row.id)) row.id,
    ];
    final _Group group;
    if (id == null) {
      group = _Group(_next, me, name, friends);
      _groups[group.id] = group;
    } else {
      group = _groups[id]?.owner == me ? _groups[id]! : throw FakeRefusal.gone;
      group
        ..name = name
        ..friendships = friends;
    }
    return _groupValue(group);
  }

  Object? _saveStart(int me, int id, String? day) {
    final group = _groups[id]?.owner == me
        ? _groups[id]!
        : throw FakeRefusal.gone;
    if (group.gathering == null) throw FakeRefusal.conflict;
    group.startOn = day;
    return null;
  }

  // ---------- Requests and links ----------

  Map<String, Object?> _requestsOf(int me) {
    List<Object> listed(
      bool Function(_Request) where,
      int Function(_Request) who,
    ) => [
      for (final request in _requests.values)
        if (where(request))
          {
            'id': request.id,
            'name': people[who(request)]!.name,
            'requestedAt': isoTime(request.at),
          },
    ];
    return {
      'received': listed((r) => r.to == me && !r.isDeclined, (r) => r.from),
      'sent': listed((r) => r.from == me, (r) => r.to),
    };
  }

  Map<String, Object?> _accept(int me, int id) {
    final request = _requests[id];
    if (request?.to != me || request!.isDeclined) throw FakeRefusal.gone;
    return {'friendId': connect(people[me]!, people[request.from]!)};
  }

  Object? _dropRequest(int me, int id) {
    final request = _requests[id];
    if (request?.from == me) _requests.remove(id);
    // They go on waiting, as far as they can see.
    if (request?.to == me) request!.isDeclined = true;
    return null;
  }

  Map<String, Object?> _createLink(int me, Object? kind) {
    final fresh = now().add(const Duration(minutes: 5));
    final known = _links.values
        .where(
          (link) =>
              kind == 'QR' &&
              link.kind == 'QR' &&
              link.owner == me &&
              !link.isClosed &&
              fresh.isBefore(link.instantUntil),
        )
        .firstOrNull;
    final number = _next;
    final link =
        known ?? _Link(number, me, kind! as String, 'link$number', now());
    _links[link.id] = link;
    return {
      'id': link.id,
      'kind': link.kind,
      'url':
          'https://www.dutyit.net/'
          '${link.kind.startsWith('DAYS_OFF') ? 'o' : 'f'}/${link.token}',
      'instantUntil': isoTime(link.instantUntil),
      'expiresAt': isoTime(link.expiresAt),
    };
  }

  _Link _openLink(int? me, String token) {
    final link = _links.values.where((link) => link.token == token).firstOrNull;
    if (link == null ||
        link.isClosed ||
        !now().isBefore(link.expiresAt) ||
        (me != null && _hasBlocked(link.owner, me))) {
      throw FakeRefusal.gone;
    }
    return link;
  }

  Map<String, Object?> _linkPreview(int? me, String token) {
    final link = _openLink(me, token);
    final owner = people[link.owner]!;
    final today = isoDay(now());
    return {
      'ownerName': owner.name,
      'kind': link.kind,
      'instant': now().isBefore(link.instantUntil),
      'mine': me == owner.id,
      'duties': link.kind == 'ONE' || link.kind == 'MANY'
          ? shared(
              owner.typeOn,
              const {'duty': true, 'daysOff': true, 'sleep': false},
              visibleFrom: today,
              from: today,
              to: isoDay(now().add(const Duration(days: 6))),
            )['duties']
          : const <Object>[],
    };
  }

  int? _acceptLink(int me, String token) {
    final owner = _links.values
        .where((link) => link.token == token)
        .firstOrNull
        ?.owner;
    if (owner == null) throw FakeRefusal.gone;
    if (owner == me) throw FakeRefusal.wrong;
    if (_friendshipOf(me, owner) case final known?) return known.id;
    final link = _openLink(me, token);
    if (link.kind.startsWith('DAYS_OFF')) throw FakeRefusal.gone;
    if (_hasBlocked(me, owner)) throw FakeRefusal.conflict;
    if (!now().isBefore(link.instantUntil)) {
      if (!_requests.values.any((r) => r.from == me && r.to == owner)) {
        request(people[me]!, people[owner]!);
      }
      return null;
    }
    if (link.kind == 'ONE') link.isClosed = true;
    return connect(people[me]!, people[owner]!);
  }

  // ---------- Rooms ----------

  Map<String, Object?> _createRoom(int me, Map<String, dynamic> body) {
    final name = (body['name'] as String).trim();
    if (name.isEmpty) throw FakeRefusal.wrong;
    for (final room in _rooms.values) {
      if (room.host == me && !room.isCompleted) room.isClosed = true;
    }
    final id = _next;
    final room = _Room(id, me, name, '${4800 + id % 1000}', 'room$id', now());
    if (body['groupId'] case final int group) {
      room.gathering = _groups[group]?.gathering;
    }
    room.members[_next] = me;
    _rooms[id] = room;
    return _roomValue(room, me);
  }

  /// Has [host] make friends of all [guests] in a room called [name], where
  /// those of [starts] say when they begin to work.
  void gather(
    FakePerson host,
    Iterable<FakePerson> guests, {
    String name = '입사 동기',
    Map<FakePerson, String> starts = const {},
  }) {
    final id = _createRoom(host.id, {'name': name})['id']! as int;
    final room = _rooms[id]!;
    for (final guest in guests) {
      _join(guest.id, room.token);
    }
    _complete(host.id, id, {...room.members.keys});
    for (final MapEntry(key: person, value: day) in starts.entries) {
      _groups.values
              .firstWhere(
                (group) => group.owner == person.id && group.gathering == id,
              )
              .startOn =
          day;
    }
  }

  /// The numbers of the rooms that are open, for somebody to walk in.
  String codeOf(int roomId) => _rooms[roomId]!.code;

  String tokenOf(int roomId) => _rooms[roomId]!.token;

  String _roomStatus(_Room room) => room.isCompleted
      ? 'COMPLETED'
      : room.isClosed || !now().isBefore(room.expiresAt)
      ? 'CLOSED'
      : 'OPEN';

  _Room _openRoom({String? token, String? code, int? viewer}) =>
      _rooms.values
          .where(
            (room) =>
                (room.token == token || room.code == code) &&
                _roomStatus(room) == 'OPEN' &&
                (viewer == null || !_hasBlocked(room.host, viewer)),
          )
          .firstOrNull ??
      (throw FakeRefusal.gone);

  _Room _roomOf(int me, int id) {
    final room = _rooms[id];
    if (room == null || !room.members.containsValue(me)) throw FakeRefusal.gone;
    return room;
  }

  Map<String, Object?> _roomValue(_Room room, int me) => {
    'id': room.id,
    'name': room.name,
    'status': _roomStatus(room),
    'code': room.code,
    'url': 'https://www.dutyit.net/r/${room.token}',
    'expiresAt': isoTime(room.expiresAt),
    'hosting': room.host == me,
    'members': [
      for (final MapEntry(key: id, value: person) in room.members.entries)
        {
          'id': id,
          'name': people[person]!.name,
          'host': person == room.host,
          'me': person == me,
        },
    ],
    'groupId': room.isCompleted
        ? _groups.values
              .where((g) => g.owner == me && g.gathering == room.gathering)
              .firstOrNull
              ?.id
        : null,
  };

  Map<String, Object?> _roomPreview(_Room room, int? me) => {
    'token': room.token,
    'name': room.name,
    'hostName': people[room.host]!.name,
    'memberNames': [
      for (final person in room.members.values.take(3)) people[person]!.name,
    ],
    'memberCount': room.members.length,
    'joined': room.members.containsValue(me),
    'expiresAt': isoTime(room.expiresAt),
  };

  Map<String, Object?> _findRoom(int me, Object? code) {
    if ((_tries[me] ?? 0) >= 5) {
      throw const FakeRefusal(429, 'TOO_MANY_ATTEMPTS');
    }
    try {
      final room = _openRoom(code: code! as String, viewer: me);
      _tries.remove(me);
      return _roomPreview(room, me);
    } on FakeRefusal {
      _tries[me] = (_tries[me] ?? 0) + 1;
      rethrow;
    }
  }

  Map<String, Object?> _join(int me, String token) {
    final room =
        _rooms.values.where((room) => room.token == token).firstOrNull ??
        (throw FakeRefusal.gone);
    if (!room.members.containsValue(me)) {
      _openRoom(token: token, viewer: me);
      if (_hasBlocked(me, room.host) || room.members.length >= 50) {
        throw FakeRefusal.conflict;
      }
      room.members[_next] = me;
    }
    return _roomValue(room, me);
  }

  Object? _removeMember(int me, int roomId, int memberId) {
    final room = _rooms[roomId];
    final person = room?.members[memberId];
    if (room == null || (person != me && room.host != me)) return null;
    person == room.host ? room.isClosed = true : room.members.remove(memberId);
    return null;
  }

  Map<String, Object?> _complete(int me, int roomId, Set<int> seen) {
    final room = _rooms[roomId];
    if (room == null || room.host != me) throw FakeRefusal.gone;
    if (_roomStatus(room) == 'OPEN') {
      if (!room.members.keys.every(seen.contains) || room.members.length < 2) {
        throw FakeRefusal.conflict;
      }
      final here = room.members.values.toList();
      for (final a in here) {
        for (final b in here) {
          if (a < b && !_hasBlocked(a, b) && !_hasBlocked(b, a)) {
            connect(people[a]!, people[b]!);
          }
        }
      }
      final gathering = room.gathering ??= room.id;
      for (final person in here) {
        final friends = [
          for (final other in here)
            if (_friendshipOf(person, other) case final row?) row.id,
        ];
        final known = _groups.values
            .where((g) => g.owner == person && g.gathering == gathering)
            .firstOrNull;
        if (known != null) {
          known.friendships = {...known.friendships, ...friends}.toList();
        } else {
          final id = _next;
          _groups[id] = _Group(id, person, room.name, friends, gathering);
        }
      }
      room.isCompleted = true;
    }
    if (!room.isCompleted) throw FakeRefusal.gone;
    return _roomValue(room, me);
  }

  // ---------- People ----------

  Map<String, Object?> _profile(int me) => {
    'name': people[me]!.name,
    'chosen': people[me]!.hasChosen,
  };

  Map<String, Object?> _rename(int me, String name) {
    final tidy = name.trim();
    if (tidy.isEmpty || tidy.length > 20) throw FakeRefusal.wrong;
    people[me]!
      ..name = tidy
      ..hasChosen = true;
    return _profile(me);
  }

  int _find(int me, Map<String, dynamic> person) {
    if (_friendships[person['friendId']] case final row? when row.owner == me) {
      return row.other;
    }
    if (_requests[person['friendRequestId']] case final request?
        when request.to == me) {
      return request.from;
    }
    throw FakeRefusal.gone;
  }

  // ---------- Meeting ----------

  Map<String, Object?> _meetupsOf(int me) {
    final today = isoDay(now());
    final coming = _meetups.where((meetup) => meetup.day.compareTo(today) >= 0);
    return {
      'hosting': [
        for (final meetup in coming)
          if (meetup.host == me) _meetupValue(meetup),
      ],
      'invited': [
        for (final meetup in coming)
          for (final MapEntry(key: friendship, value: guest)
              in meetup.guests.entries)
            if (_friendships[friendship]!.other == me)
              {
                'id': guest.id,
                'date': meetup.day,
                'settled': meetup.settled,
                'freeFromMinute': meetup.from,
                'freeUntilMinute': meetup.until,
                'friendId': _friendshipOf(me, meetup.host)!.id,
                'name': people[meetup.host]!.name,
                'answer': guest.answer,
              },
      ],
    };
  }

  Map<String, Object?> _meetupValue(_Meetup meetup) => {
    'date': meetup.day,
    'settled': meetup.settled,
    'freeFromMinute': meetup.from,
    'freeUntilMinute': meetup.until,
    'guests': [
      for (final MapEntry(key: friendship, value: guest)
          in meetup.guests.entries)
        {
          'friendId': friendship,
          'name': people[_friendships[friendship]!.other]!.name,
          'answer': guest.answer,
        },
    ],
  };

  Map<String, Object?> _saveMeetup(
    int me,
    String day,
    Map<String, dynamic> body,
  ) {
    final today = isoDay(now());
    final last = '${int.parse(today.substring(0, 4)) + 1}${today.substring(4)}';
    if (day.compareTo(today) < 0 || day.compareTo(last) > 0) {
      throw FakeRefusal.wrong;
    }
    final from = body['freeFromMinute'] as int?;
    final until = body['freeUntilMinute'] as int?;
    bool fits(int? minute) => minute == null || (minute >= 0 && minute < 1440);
    if (!fits(from) || !fits(until) || (until ?? 1440) <= (from ?? 0)) {
      throw FakeRefusal.wrong;
    }
    final ids = (body['friendIds'] as List).cast<int>().toSet();
    final friends = [
      for (final row in _mine(me))
        if (ids.contains(row.id)) row.id,
    ];
    if (friends.isEmpty) throw FakeRefusal.conflict;
    var meetup = _meetups
        .where((meetup) => meetup.host == me && meetup.day == day)
        .firstOrNull;
    if (meetup == null) _meetups.add(meetup = _Meetup(me, day));
    meetup
      ..settled = body['settled'] as bool
      ..from = from
      ..until = until
      ..guests.removeWhere((id, _) => !friends.contains(id));
    for (final id in friends) {
      meetup.guests.putIfAbsent(id, () => (id: _next, answer: null));
    }
    return _meetupValue(meetup);
  }

  Object? _answerInvitation(int me, int id, String answer) {
    for (final meetup in _meetups) {
      for (final MapEntry(key: friendship, value: guest)
          in meetup.guests.entries.toList()) {
        if (guest.id != id || _friendships[friendship]!.other != me) continue;
        meetup.guests[friendship] = (id: id, answer: answer);
        return null;
      }
    }
    throw FakeRefusal.gone;
  }

  // ---------- The roster without the app ----------

  Map<String, Object?> _dutyLink(int me) {
    final link = _dutyLinks[me];
    return {
      'url': link == null ? null : 'https://www.dutyit.net/d/${link.token}',
      'hidesPast': link?.hidesPast ?? true,
      'showsSleep': link?.showsSleep ?? true,
    };
  }

  Map<String, Object?> _openDutyLink(int me, Map<String, dynamic> body) {
    _dutyLinks[me] = (
      token: _dutyLinks[me]?.token ?? 'duty$_next',
      hidesPast: body['hidesPast'] as bool,
      showsSleep: body['showsSleep'] as bool,
    );
    return _dutyLink(me);
  }
}
