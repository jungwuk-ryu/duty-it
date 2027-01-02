import 'fake_friend_server.dart';

/// Somebody in a ward.
class FakeWardMember {
  FakeWardMember(this.id, this.person, this.name, this.visibility, this.on);

  final int id;
  final FakePerson person;
  String name;
  String visibility;

  /// The day they came in.
  final String on;
  bool isUploader = false;
  bool hearsOfRosters = true;
}

/// Somebody who would like to come into a ward.
class FakeWardRequest {
  FakeWardRequest(
    this.id,
    this.person,
    this.name,
    this.visibility, {
    required this.isInvited,
    required this.at,
  });

  final int id;
  final FakePerson person;
  final String name;
  final String visibility;
  final bool isInvited;
  final DateTime at;
  bool isDeclined = false;
}

/// A month as somebody uploaded it.
class FakeWardRoster {
  FakeWardRoster(this.types, this.rows, this.uploader, this.at);

  final Map<String, FakeType> types;
  final List<({String name, List<String?> duties})> rows;
  final FakePerson uploader;
  final DateTime at;

  /// How many were uploaded before it.
  late final int order;

  FakeType? typeOf(String? id) => types[id] ?? FakeFriendServer.types[id];
}

class FakeWard {
  FakeWard(this.hospital, this.name, this.at);

  final String hospital;
  final String name;
  final DateTime at;
  bool asksFirst = true;
  bool isOpenToUploads = true;

  /// In the order they came in.
  final members = <FakeWardMember>[];
  late FakeWardMember owner;
  final requests = <FakeWardRequest>[];

  /// By month, such as `2026-12`.
  final rosters = <String, FakeWardRoster>{};

  /// Put out, so that the invitation alone does not get them in again.
  final guarded = <FakePerson>{};

  late String code;
  late String token;
  late DateTime inviteEnds;

  FakeWardMember? memberOf(int? person) =>
      members.where((it) => it.person.id == person).firstOrNull;
}

/// Wards as the server keeps them, for the people of [friends].
class FakeWardServer {
  FakeWardServer(this.friends);

  final FakeFriendServer friends;
  final all = <FakeWard>[];

  /// It has no key for names, as on a server that is still being set up.
  bool isReady = true;

  /// What the rosters last had for somebody on a day, and which ward's it is.
  final _followed = <(FakePerson, String), (FakeWard, String)>{};

  /// Wrong codes and names tried since the last right one.
  final _tries = <int, int>{};
  var _last = 0;
  var _uploads = 0;
  int get _next => ++_last;

  static const _shares = {'duty': true, 'daysOff': true, 'sleep': false};

  DateTime get _now => friends.now();
  String get _today => isoDay(_now);

  /// Those [person] is in, in the order they came into them.
  List<FakeWard> wardsOf(int? person) => [
    for (final ward in all)
      if (ward.memberOf(person) != null) ward,
  ]..sort((a, b) => a.memberOf(person)!.id.compareTo(b.memberOf(person)!.id));

  /// The first of them.
  FakeWard? wardOf(int? person) => wardsOf(person).firstOrNull;

  // ---------- Setting the scene ----------

  /// Opens a ward that [owner] looks after.
  FakeWard open(
    FakePerson owner, {
    String hospital = '가나대학교병원',
    String name = '72병동',
    bool asksFirst = true,
    bool isOpenToUploads = true,
  }) {
    final ward = FakeWard(hospital, name, _now)
      ..asksFirst = asksFirst
      ..isOpenToUploads = isOpenToUploads;
    _renew(ward);
    all.add(ward);
    ward.owner = enter(ward, owner);
    return ward;
  }

  FakeWardMember enter(
    FakeWard ward,
    FakePerson person, {
    String? name,
    String visibility = 'JOINED_MONTH',
  }) {
    final member = FakeWardMember(
      _next,
      person,
      name ?? person.name,
      visibility,
      _today,
    );
    ward
      ..members.add(member)
      ..requests.removeWhere((request) => request.person == person);
    for (final month in ward.rosters.keys) {
      _fill(person, month);
    }
    return member;
  }

  /// Uploads a month as [who], each of [rows] as `D E - O` from the first day
  /// on.
  void upload(
    FakeWard ward,
    FakePerson who,
    String month,
    Map<String, String> rows, {
    Map<String, FakeType> types = const {},
  }) => _replace(
    ward,
    month,
    FakeWardRoster(
      types,
      [
        for (final MapEntry(key: name, value: ids) in rows.entries)
          (
            name: name,
            duties: [for (final id in ids.split(' ')) id == '-' ? null : id],
          ),
      ],
      who,
      _now,
    ),
  );

  FakeWardRequest ask(
    FakeWard ward,
    FakePerson person, {
    String? name,
    bool isInvited = true,
  }) {
    final request = FakeWardRequest(
      _next,
      person,
      name ?? person.name,
      'JOINED_MONTH',
      isInvited: isInvited,
      at: _now,
    );
    ward.requests
      ..removeWhere((other) => other.person == person)
      ..add(request);
    return request;
  }

  // ---------- Names and calendars ----------

  static String _key(String name) =>
      name.replaceAll(RegExp(r'\s'), '').toLowerCase();

  /// 강예린 is 강○린 until they come in.
  static String mask(String name) {
    final letters = name.replaceAll(RegExp(r'\s'), '');
    final rest = letters.length > 2 ? letters.substring(2) : '';
    return '${letters[0]}○'
        '${rest.length > 2 ? rest.substring(rest.length - 2) : rest}';
  }

  static ({String name, List<String?> duties})? _row(
    FakeWardRoster? roster,
    String name,
  ) => roster?.rows.where((row) => _key(row.name) == _key(name)).firstOrNull;

  static bool _isInRosters(FakeWard ward, String name) =>
      ward.rosters.values.any((roster) => _row(roster, name) != null);

  static bool _isTaken(FakeWard ward, String name) =>
      ward.members.any((member) => _key(member.name) == _key(name));

  static List<String> _daysOf(String month) {
    final first = DateTime.parse('$month-01T00:00:00Z');
    return [
      for (
        var day = first;
        day.month == first.month;
        day = day.add(const Duration(days: 1))
      )
        isoDay(day),
    ];
  }

  /// What the rosters of [wards] have for [person] on a day: work before a day
  /// off, and of two the one uploaded last.
  (FakeWard, String)? _dutyOf(
    FakePerson person,
    List<FakeWard> wards,
    String month,
    int index,
  ) {
    (FakeWard, String, bool, int)? best;
    for (final ward in wards) {
      final roster = ward.rosters[month];
      final row = _row(roster, ward.memberOf(person.id)!.name);
      final id = row?.duties.elementAtOrNull(index);
      if (id == null) continue;
      final works = roster!.typeOf(id)?.kind != 'OFF';
      if (best == null ||
          works && !best.$3 ||
          works == best.$3 && roster.order > best.$4) {
        best = (ward, id, works, roster.order);
      }
    }
    return best == null ? null : (best.$1, best.$2);
  }

  /// Puts the rosters into the calendar of [person], but for the days they
  /// changed themselves, and those of a ward they are no longer in.
  void _fill(FakePerson person, String month) {
    final wards = wardsOf(person.id);
    for (final (index, day) in _daysOf(month).indexed) {
      final before = _followed[(person, day)];
      final next = _dutyOf(person, wards, month, index);
      if (next == null) {
        if (before == null || !wards.contains(before.$1)) continue;
        _followed.remove((person, day));
        if (person.duties[day] == before.$2) person.duties.remove(day);
        continue;
      }
      _followed[(person, day)] = next;
      if (person.duties[day] != before?.$2) continue;
      final (ward, id) = next;
      person.duties[day] = id;
      if (ward.rosters[month]!.types[id] case final type?) {
        person.types[id] = type;
      }
    }
  }

  void _replace(FakeWard ward, String month, FakeWardRoster? roster) {
    if (roster == null) {
      ward.rosters.remove(month);
    } else {
      ward.rosters[month] = roster..order = _uploads++;
    }
    for (final member in ward.members) {
      _fill(member.person, month);
    }
  }

  static const _signs = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  void _renew(FakeWard ward) {
    var number = 7_242_019 + _next * 7919;
    ward
      ..code = [
        for (var i = 0; i < 6; i++, number ~/= _signs.length)
          _signs[number % _signs.length],
      ].join()
      ..token = 'ward-invite-$number-$_next'
      ..inviteEnds = _now.add(const Duration(days: 7));
  }

  // ---------- Answering ----------

  FakeAnswer answer(
    int? me,
    String method,
    List<String> path,
    Map<String, String> query,
    Map<String, dynamic> body,
  ) {
    // Whoever was invited may look before they sign in.
    switch ((method, path)) {
      case ('GET', ['wards', 'open', final token]):
        return (200, _preview(_invited(token), me));
      case ('POST', ['wards', 'find']):
        return (200, _find(me, body['code'] as String));
    }
    if (me == null) throw const FakeRefusal(401, 'UNAUTHORIZED');
    final person = friends.people[me]!;
    int id(String text) => int.tryParse(text) ?? (throw FakeRefusal.wrong);
    return switch ((method, path)) {
      ('GET', ['wards', 'mine']) => (200, _all(me)),
      ('POST', ['wards']) => (201, _create(person, body)),
      ('POST', ['wards', 'open', final token, 'roster-name']) => (
        200,
        _findName(me, token, body['name'] as String),
      ),
      ('POST', ['wards', 'open', final token, 'join']) => (
        200,
        _join(person, token, body),
      ),
      ('DELETE', ['ward', 'request']) => (
        204,
        _takeBack(person, query['id'] == null ? null : id(query['id']!)),
      ),
      _ => _inside(me, method, path, query, body, id),
    };
  }

  /// What only somebody in a ward can ask.
  FakeAnswer _inside(
    int me,
    String method,
    List<String> path,
    Map<String, String> query,
    Map<String, dynamic> body,
    int Function(String) id,
  ) {
    final ward = query['me'] == null
        ? wardsOf(me).firstOrNull
        : wardsOf(me)
              .where((ward) => ward.memberOf(me)!.id == id(query['me']!))
              .firstOrNull;
    if (ward == null) {
      return method == 'POST' && path.last == 'leave'
          ? (204, null)
          : throw FakeRefusal.gone;
    }
    final mine = ward.memberOf(me)!;
    void owns() {
      if (ward.owner != mine) throw const FakeRefusal(403, 'FORBIDDEN');
    }

    FakeWardMember other(String text) =>
        ward.members.where((it) => it.id == id(text)).firstOrNull ??
        (throw FakeRefusal.gone);

    switch ((method, path)) {
      case ('PUT', ['ward', 'rules']):
        owns();
        ward
          ..asksFirst = body['approvalRequired'] as bool
          ..isOpenToUploads = body['openUpload'] as bool;
        return (200, _mine(ward, me));
      case ('PUT', ['ward', 'membership']):
        mine
          ..visibility = body['visibility'] as String
          ..hearsOfRosters = body['rosterAlarm'] as bool;
        return (200, _mine(ward, me));
      case ('PUT', ['ward', 'my-name']):
        final name = body['name'] as String;
        if (body['evenIfMissing'] != true) {
          _tried(me, () => _isInRosters(ward, name) ? name : null);
        }
        if (_key(name) != _key(mine.name) && _isTaken(ward, name)) {
          throw FakeRefusal.conflict;
        }
        mine.name = name;
        for (final month in ward.rosters.keys) {
          _fill(mine.person, month);
        }
        return (200, _mine(ward, me));
      case ('PUT', ['ward', 'members', final member]):
        owns();
        other(member).isUploader = body['uploader'] as bool;
        return (200, _mine(ward, me));
      case ('PUT', ['ward', 'owner']):
        final next = other('${body['memberId']}');
        if (ward.owner == next && next != mine) return (200, _mine(ward, me));
        owns();
        if (next == mine) throw FakeRefusal.wrong;
        ward.owner = next;
        return (200, _mine(ward, me));
      case ('DELETE', ['ward', 'members', final member]):
        owns();
        if (id(member) == mine.id) throw FakeRefusal.wrong;
        final gone = ward.members.where((it) => it.id == id(member));
        ward.guarded.addAll(gone.map((it) => it.person));
        ward.members.removeWhere((it) => it.id == id(member));
        return (204, null);
      case ('POST', ['ward', 'members', final member, 'friend-request']):
        return (200, {'friendId': _befriend(mine.person, other(member))});
      case ('POST', ['ward', 'leave']):
        _leave(ward, mine, body['successorId'] as int?);
        return (204, null);
      case ('GET', ['ward', 'invite']):
        if (!_now.isBefore(ward.inviteEnds)) _renew(ward);
        return (200, _invite(ward));
      case ('POST', ['ward', 'invite', 'renew']):
        _renew(ward);
        return (200, _invite(ward));
      case ('POST', ['ward', 'requests', final request, 'accept']):
        owns();
        final asking = ward.requests
            .where((it) => it.id == id(request) && !it.isDeclined)
            .firstOrNull;
        if (asking == null) throw FakeRefusal.gone;
        enter(
          ward,
          asking.person,
          name: asking.name,
          visibility: asking.visibility,
        );
        return (200, _mine(ward, me));
      case ('DELETE', ['ward', 'requests', final request]):
        owns();
        for (final asking in ward.requests) {
          if (asking.id == id(request)) asking.isDeclined = true;
        }
        return (204, null);
      case ('GET', ['ward', 'rosters', final month]):
        return (200, _roster(ward, mine, month));
      case ('PUT', ['ward', 'rosters', final month]):
        _upload(ward, mine, month, body);
        return (200, _roster(ward, mine, month));
      case ('DELETE', ['ward', 'rosters', final month]):
        final roster = ward.rosters[month];
        if (roster != null &&
            ward.owner != mine &&
            roster.uploader != mine.person) {
          throw const FakeRefusal(403, 'FORBIDDEN');
        }
        _replace(ward, month, null);
        return (204, null);
    }
    throw FakeRefusal.gone;
  }

  /// Counts what was wrong. After five of them there is a rest.
  T _tried<T extends Object>(int? me, T? Function() find) {
    if (me != null && (_tries[me] ?? 0) >= 5) {
      throw const FakeRefusal(429, 'TOO_MANY_ATTEMPTS');
    }
    final found = find();
    if (me != null) {
      if (found == null) {
        _tries[me] = (_tries[me] ?? 0) + 1;
      } else {
        _tries.remove(me);
      }
    }
    return found ?? (throw FakeRefusal.gone);
  }

  // ---------- Coming in ----------

  FakeWard _invited(String token) =>
      all
          .where(
            (ward) => ward.token == token && _now.isBefore(ward.inviteEnds),
          )
          .firstOrNull ??
      (throw FakeRefusal.gone);

  Map<String, Object?> _preview(FakeWard ward, int? me) => {
    'token': ward.token,
    'hospital': ward.hospital,
    'name': ward.name,
    'memberCount': ward.members.length,
    'joined': ward.memberOf(me) != null,
  };

  Map<String, Object?> _find(int? me, String typed) {
    final code = typed.replaceAll(RegExp('[^0-9A-Za-z]'), '').toUpperCase();
    return _preview(
      _tried(
        me,
        () => all
            .where(
              (ward) => ward.code == code && _now.isBefore(ward.inviteEnds),
            )
            .firstOrNull,
      ),
      me,
    );
  }

  FakeWard? _named(Object? hospital, Object? name) => all
      .where(
        (ward) =>
            _key(ward.hospital) == _key('$hospital') &&
            _key(ward.name) == _key('$name'),
      )
      .firstOrNull;

  Map<String, Object?> _create(FakePerson me, Map<String, dynamic> body) {
    final known = _named(body['hospital'], body['name']);
    if (known?.memberOf(me.id) != null) return _mine(known!, me.id);
    _checkRoom(me);
    final ward = open(
      me,
      hospital: body['hospital'] as String,
      name: body['name'] as String,
      asksFirst: body['approvalRequired'] as bool,
      isOpenToUploads: body['openUpload'] as bool,
    );
    ward.owner
      ..name = body['myName'] as String
      ..visibility = body['visibility'] as String;
    return _mine(ward, me.id);
  }

  /// Nobody is in more than five, those they wait for among them.
  void _checkRoom(FakePerson me, {FakeWard? but}) {
    final waiting = all.where(
      (ward) =>
          ward != but &&
          ward.requests.any((it) => it.person == me && !it.isDeclined),
    );
    if (wardsOf(me.id).length + waiting.length >= 5) {
      throw FakeRefusal.conflict;
    }
  }

  Map<String, Object?> _findName(int me, String token, String name) {
    final ward = _invited(token);
    const none = {'found': false, 'taken': false, 'months': <Object>[]};
    if (ward.rosters.isEmpty) return none;
    try {
      _tried(me, () => _isInRosters(ward, name) ? name : null);
    } on FakeRefusal catch (refusal) {
      if (refusal.status == 429) rethrow;
      return none;
    }
    return {
      'found': true,
      'taken': _isTaken(ward, name),
      'months': [
        for (final MapEntry(key: month, value: roster) in ward.rosters.entries)
          if (_row(roster, name) case final row?)
            {'month': month, 'days': row.duties.nonNulls.length},
      ],
    };
  }

  Map<String, Object?> _join(
    FakePerson me,
    String token,
    Map<String, dynamic> body,
  ) {
    final ward = _invited(token);
    if (ward.memberOf(me.id) != null) return _mine(ward, me.id);
    _checkRoom(me, but: ward);
    final name = body['name'] as String;
    if (ward.asksFirst || ward.guarded.contains(me)) {
      return {
        'ward': null,
        'request': _application(ward, ask(ward, me, name: name)),
      };
    }
    enter(ward, me, name: name, visibility: body['visibility'] as String);
    return _mine(ward, me.id);
  }

  Object? _takeBack(FakePerson me, int? id) {
    for (final ward in all) {
      ward.requests.removeWhere(
        (request) => request.person == me && (id == null || request.id == id),
      );
    }
    return null;
  }

  // ---------- Inside ----------

  Map<String, Object?> _all(int me) => {
    'wards': [for (final ward in wardsOf(me)) _mine(ward, me)['ward']],
    'requests': [
      for (final ward in all)
        for (final request in ward.requests)
          if (request.person.id == me) _application(ward, request),
    ],
  };

  static Map<String, Object?> _application(
    FakeWard ward,
    FakeWardRequest request,
  ) => {
    'id': request.id,
    'hospital': ward.hospital,
    'name': ward.name,
    'ownerName': request.isInvited ? ward.owner.name : null,
    'declined': request.isDeclined,
    'requestedAt': isoTime(request.at),
  };

  Map<String, Object?> _mine(FakeWard ward, int me) {
    final mine = ward.memberOf(me)!;
    final months = ward.rosters.keys.toList()..sort();
    final isOwner = ward.owner == mine;
    return {
      'ward': {
        'hospital': ward.hospital,
        'name': ward.name,
        'approvalRequired': ward.asksFirst,
        'openUpload': ward.isOpenToUploads,
        'me': {
          'memberId': mine.id,
          'name': mine.name,
          'owner': isOwner,
          'canUpload': isOwner || ward.isOpenToUploads || mine.isUploader,
          'inRoster': _isInRosters(ward, mine.name),
          'visibility': mine.visibility,
          'rosterAlarm': mine.hearsOfRosters,
        },
        'members': [
          for (final member in ward.members)
            {
              'memberId': member.id,
              'name': member.name,
              'owner': member == ward.owner,
              'uploader': member.isUploader,
              'friendId': friends.friendIdOf(me, member.person.id),
              'friendRequestId': friends.requestIdOf(me, member.person.id),
            },
        ],
        'waitingNames': [
          if (months.isNotEmpty)
            for (final row in ward.rosters[months.last]!.rows)
              if (!_isTaken(ward, row.name)) mask(row.name),
        ],
        'requests': [
          if (isOwner)
            for (final request in ward.requests)
              if (!request.isDeclined)
                {
                  'id': request.id,
                  'name': request.name,
                  'inRoster': _isInRosters(ward, request.name),
                  'invited': request.isInvited,
                  'requestedAt': isoTime(request.at),
                },
        ],
        'months': months,
      },
      'request': null,
    };
  }

  Map<String, Object?> _invite(FakeWard ward) => {
    'code': ward.code,
    'url': 'https://www.dutyit.net/w/${ward.token}',
    'expiresAt': isoTime(ward.inviteEnds),
  };

  int? _befriend(FakePerson me, FakeWardMember member) {
    final other = member.person;
    if (other == me) throw FakeRefusal.wrong;
    if (friends.friendIdOf(me.id, other.id) case final known?) return known;
    if (friends.requestIdOf(other.id, me.id) != null) {
      return friends.connect(me, other);
    }
    if (friends.requestIdOf(me.id, other.id) == null) {
      friends.request(me, other);
    }
    return null;
  }

  void _leave(FakeWard ward, FakeWardMember mine, int? successorId) {
    if (ward.members.length == 1) {
      all.remove(ward);
      return;
    }
    if (ward.owner == mine) {
      final next = ward.members
          .where((member) => member.id == successorId && member != mine)
          .firstOrNull;
      if (next == null) throw FakeRefusal.wrong;
      ward.owner = next;
    }
    ward.members.remove(mine);
  }

  // ---------- Rosters ----------

  void _upload(
    FakeWard ward,
    FakeWardMember mine,
    String month,
    Map<String, dynamic> body,
  ) {
    if (ward.owner != mine && !ward.isOpenToUploads && !mine.isUploader) {
      throw const FakeRefusal(403, 'FORBIDDEN');
    }
    if (!isReady) throw const FakeRefusal(503, 'FEATURE_NOT_READY');
    final types = {
      for (final type in (body['types'] as List).cast<Map<String, dynamic>>())
        type['id'] as String: (
          kind: type['kind'] as String,
          letter: type['letter'] as String,
          name: type['name'] as String,
          start: type['startMinute'] as int?,
          end: type['endMinute'] as int?,
          quarters: type['leaveQuarters'] as int,
        ),
    };
    final rows = [
      for (final row in (body['rows'] as List).cast<Map<String, dynamic>>())
        (
          name: row['name'] as String,
          duties: (row['duties'] as List).cast<String?>(),
        ),
    ];
    final days = _daysOf(month).length;
    final isRight =
        rows.isNotEmpty &&
        {for (final row in rows) _key(row.name)}.length == rows.length &&
        rows.every(
          (row) =>
              row.name.trim().isNotEmpty &&
              row.name.length <= 20 &&
              row.duties.length <= days &&
              row.duties.nonNulls.every(
                (id) =>
                    types.containsKey(id) ||
                    FakeFriendServer.types.containsKey(id),
              ),
        );
    if (!isRight) throw FakeRefusal.wrong;
    _replace(ward, month, FakeWardRoster(types, rows, mine.person, _now));
  }

  Map<String, Object?> _roster(
    FakeWard ward,
    FakeWardMember mine,
    String month,
  ) {
    final roster = ward.rosters[month];
    final days = _daysOf(month);
    int line(FakeWardMember member) {
      final at = roster?.rows.indexWhere(
        (row) => _key(row.name) == _key(member.name),
      );
      return at == null || at < 0 ? 1000 : at;
    }

    String visibleFrom(FakeWardMember member) => member == mine
        ? days.first
        : switch (member.visibility) {
            'JOINED_MONTH' => '${member.on.substring(0, 7)}-01',
            'TODAY' => _today,
            _ => days.first,
          };

    List<FakeWardMember> sorted = [
      mine,
      ...ward.members.where((member) => member != mine).toList()
        ..sort((a, b) => line(a).compareTo(line(b))),
    ];
    final person = mine.person;
    return {
      'month': month,
      'uploadedAt': roster == null ? null : isoTime(roster.at),
      'uploaderName': roster == null
          ? null
          : ward.memberOf(roster.uploader.id)?.name,
      'people': [
        for (final member in sorted)
          {
            'memberId': member.id,
            'name': member.name,
            'inRoster': line(member) < 1000,
            'duties': FakeFriendServer.shared(
              member.person.typeOn,
              _shares,
              visibleFrom: visibleFrom(member),
              from: days.first,
              to: days.last,
            )['duties'],
            'elsewhere': [
              if (roster != null)
                for (final day in days)
                  if (_followed[(member.person, day)]
                      case (final other, final id)
                      when other != ward &&
                          member.person.duties[day] == id &&
                          member.person.typeOn(day)?.kind != 'OFF' &&
                          day.compareTo(visibleFrom(member)) >= 0)
                    day,
            ],
          },
        if (roster != null)
          for (final row in roster.rows)
            if (!_isTaken(ward, row.name))
              {
                'memberId': null,
                'name': mask(row.name),
                'inRoster': true,
                'duties': FakeFriendServer.shared(
                  (day) => day.startsWith(month)
                      ? roster.typeOf(
                          row.duties.elementAtOrNull(
                            int.parse(day.substring(8)) - 1,
                          ),
                        )
                      : null,
                  _shares,
                  visibleFrom: days.first,
                  from: days.first,
                  to: days.last,
                )['duties'],
                'elsewhere': const <String>[],
              },
      ],
      'differences': [
        for (final day in days)
          if (_followed[(person, day)] case (final from, final id)
              when from == ward && person.duties[day] != id)
            {'date': day, 'typeId': id},
      ],
    };
  }
}
