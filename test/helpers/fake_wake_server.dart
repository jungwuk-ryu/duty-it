import 'fake_friend_server.dart';
import 'fake_ward_server.dart';

/// An alarm one phone handed in.
class FakeAlarm {
  FakeAlarm(this.day, this.kind, this.ringsAt);

  final String day;
  final String kind;

  /// Epoch milliseconds, as all times of this part of the server.
  int ringsAt;
  int? awakeAt;
  int? alertedAt;
  int? nudgedAt;
}

/// The phone that rings for somebody, and what it handed in.
class FakeSleeper {
  String name = 'iPhone 17e';
  String platform = 'IPHONE';
  int confirmedAt = 0;
  bool isUpToDate = true;
  Map<String, dynamic>? check;
  final alarms = <String, FakeAlarm>{};
}

class _Help {
  _Help(this.id, this.asker, this.helper);

  int id;
  final int asker;
  final int helper;
  bool isChosen = true;
  bool isAccepted = false;
  bool isDeclined = false;
}

/// Waking up as the server keeps it, for the people of [friends].
class FakeWakeServer {
  FakeWakeServer(this.friends);

  final FakeFriendServer friends;

  /// The phones that ring, by the person's number.
  final phones = <int, FakeSleeper>{};

  /// Those who cannot be told anything.
  final unreachable = <int>{};

  /// Those who would rather not get up together.
  final alone = <int>{};

  /// Everybody an answer or a nudge went to, as `AWAKE 3` or `NUDGE 4`.
  final told = <String>[];

  /// Whether the phone it is asked by may hand in alarms.
  bool isPhone = true;
  final _helps = <_Help>[];
  var _last = 0;

  static const _hour = Duration.millisecondsPerHour;

  /// The clock on Korea's walls is nine hours ahead of the epoch's.
  int get now => friends.now().millisecondsSinceEpoch - 9 * _hour;

  static int instantOf(String wallTime) =>
      DateTime.parse('${wallTime.replaceFirst(' ', 'T')}:00Z')
          .millisecondsSinceEpoch -
      9 * _hour;

  // ---------- Setting the scene ----------

  /// The phone of [person] rings [at] by the wall clock for a duty of [day].
  FakeAlarm rings(
    FakePerson person,
    String day,
    String at, {
    String kind = 'WAKE',
  }) {
    final phone = phones[person.id] ??= FakeSleeper()..confirmedAt = now;
    return phone.alarms['$day:$kind'] = FakeAlarm(day, kind, instantOf(at));
  }

  /// [asker] would like to be woken by [helper]. Gives the number of it.
  int ask(FakePerson asker, FakePerson helper, {bool isAccepted = false}) {
    final help = _choose(asker.id, helper.id)..isAccepted = isAccepted;
    return help.id;
  }

  bool isAccepted(FakePerson asker, FakePerson helper) => _helps.any(
    (it) =>
        it.asker == asker.id &&
        it.helper == helper.id &&
        it.isChosen &&
        it.isAccepted,
  );

  /// Ten minutes have gone by without an answer from [asker].
  void alert(FakePerson asker, String key) =>
      phones[asker.id]!.alarms[key]!.alertedAt = now;

  // ---------- Who knows whom ----------

  /// Everybody in a ward with [person].
  Iterable<FakeWardMember> _colleaguesOf(int person) => [
    for (final ward in friends.wards?.wardsOf(person) ?? const <FakeWard>[])
      ...ward.members,
  ];

  int _find(int me, Map<String, dynamic> body) {
    final (friend, member) = (body['friendId'], body['wardMemberId']);
    if ((friend == null) == (member == null)) throw FakeRefusal.wrong;
    final other = friend == null
        ? _colleaguesOf(me)
              .where((it) => it.id == member)
              .firstOrNull
              ?.person
              .id
        : friends.people.keys
              .where((id) => friends.friendIdOf(me, id) == friend)
              .firstOrNull;
    if (other == null) throw FakeRefusal.gone;
    if (other == me) throw FakeRefusal.wrong;
    return other;
  }

  /// What [me] sees of [other], or null where they do not know each other.
  Map<String, Object?>? _person(int me, int other) {
    final friend = friends.friendIdOf(me, other);
    final member = _colleaguesOf(me)
        .where((it) => it.person.id == other)
        .firstOrNull;
    if (friend == null && member == null) return null;
    return {
      'name': friend == null ? member!.name : friends.people[other]!.name,
      'friendId': friend,
      'wardMemberId': member?.id,
    };
  }

  // ---------- Answering ----------

  FakeAnswer answer(
    int me,
    String method,
    List<String> path,
    Map<String, String> query,
    Map<String, dynamic> body,
  ) => switch ((method, path)) {
    ('PUT', ['wake', 'alarms']) => (204, _handIn(me, body)),
    ('GET', ['wake', 'alarms']) => (200, _alarms(me)),
    ('POST', ['wake', 'awake']) => (204, _awake(me, body)),
    ('GET', ['wake', 'helper']) => (200, {'helper': _helper(me)}),
    ('PUT', ['wake', 'helper']) => (200, _askFor(me, body)),
    ('DELETE', ['wake', 'helper']) => (204, _drop(me)),
    ('GET', ['wake', 'requests']) => (200, _requests(me)),
    ('POST', ['wake', 'requests', final id, 'accept']) => (
      204,
      _accept(me, int.parse(id)),
    ),
    ('DELETE', ['wake', 'requests', final id]) => (
      204,
      _decline(me, int.parse(id)),
    ),
    ('GET', ['wake', 'mates']) => (200, _mates(me, query['dutyDate']!)),
    ('POST', ['wake', 'mates', 'nudge']) => (204, _nudge(me, body)),
    _ => throw FakeRefusal.gone,
  };

  Object? _handIn(int me, Map<String, dynamic> body) {
    if (!isPhone) throw FakeRefusal.wrong;
    final sent = (body['alarms'] as List).cast<Map<String, dynamic>>();
    final items = (body['check'] as Map<String, dynamic>?)?['items'] as List?;
    if (sent.length > 100 ||
        (items?.length ?? 0) > 12 ||
        body['sentAt'] is! int ||
        sent.any(
          (it) =>
              (it['ringsAt'] as int) >
              now + const Duration(days: 62).inMilliseconds,
        ) ||
        {for (final it in sent) _keyOf(it)}.length != sent.length) {
      throw FakeRefusal.wrong;
    }
    final phone = phones[me] ??= FakeSleeper();
    final given = {for (final it in sent) _keyOf(it): it['ringsAt'] as int};
    phone.alarms.removeWhere(
      (key, alarm) =>
          !given.containsKey(key) &&
          alarm.awakeAt == null &&
          alarm.ringsAt > (body['sentAt'] as int),
    );
    for (final it in sent) {
      final at = it['ringsAt'] as int;
      final alarm = phone.alarms[_keyOf(it)];
      if (alarm == null) {
        if (at <= now) continue;
        phone.alarms[_keyOf(it)] = FakeAlarm(
          it['dutyDate'] as String,
          it['kind'] as String,
          at,
        );
      } else if (alarm.ringsAt != at) {
        alarm.ringsAt = at;
        if (at > now) alarm.awakeAt = alarm.alertedAt = null;
      }
    }
    phone
      ..confirmedAt = now
      ..isUpToDate = body['cursor'] != null
      ..check = body['check'] as Map<String, dynamic>?;
    return null;
  }

  static String _keyOf(Map<String, dynamic> value) =>
      '${value['dutyDate']}:${value['kind']}';

  Object _alarms(int me) {
    final phone = phones[me];
    return {
      'phone': phone == null
          ? null
          : {
              'name': phone.name,
              'platform': phone.platform,
              'confirmedAt': phone.confirmedAt,
              'upToDate': phone.isUpToDate,
              'check': phone.check,
            },
      'alarms': [
        for (final alarm in [
          ...?phone?.alarms.values,
        ]..sort((a, b) => a.ringsAt.compareTo(b.ringsAt)))
          if (alarm.ringsAt > now - 12 * _hour)
            {
              'dutyDate': alarm.day,
              'kind': alarm.kind,
              'ringsAt': alarm.ringsAt,
              'awakeAt': alarm.awakeAt,
            },
      ],
    };
  }

  Object? _awake(int me, Map<String, dynamic> body) {
    final alarm = phones[me]?.alarms[_keyOf(body)];
    if (alarm == null) return null;
    if (alarm.ringsAt > now && alarm.ringsAt != body['ringsAt']) return null;
    if (now <= alarm.ringsAt - 12 * _hour) throw FakeRefusal.conflict;
    if (alarm.awakeAt != null) return null;
    alarm.awakeAt = body['awakeAt'] as int? ?? now;
    told.add('AWAKE $me');
    return null;
  }

  _Help _choose(int asker, int helper) {
    for (final it in _helps) {
      if (it.asker == asker && it.helper != helper) it.isChosen = false;
    }
    final known = _helps
        .where((it) => it.asker == asker && it.helper == helper)
        .firstOrNull;
    if (known != null) return known..isChosen = true;
    final help = _Help(++_last, asker, helper);
    _helps.add(help);
    return help;
  }

  Map<String, Object?>? _helper(int me) {
    final help = _helps
        .where((it) => it.asker == me && it.isChosen)
        .firstOrNull;
    final person = help == null ? null : _person(me, help.helper);
    if (person == null) return null;
    return {
      ...person,
      'state': !help!.isAccepted
          ? 'WAITING'
          : unreachable.contains(help.helper)
          ? 'UNREACHABLE'
          : 'ACCEPTED',
    };
  }

  Object _askFor(int me, Map<String, dynamic> body) {
    final other = _find(me, body);
    if (friends.hasBlocked(friends.people[me]!, friends.people[other]!)) {
      throw FakeRefusal.conflict;
    }
    _choose(me, other);
    told.add('ASK $other');
    return {'helper': _helper(me)};
  }

  Object? _drop(int me) {
    for (final it in _helps) {
      if (it.asker == me) it.isChosen = false;
    }
    return null;
  }

  Object _requests(int me) => [
    for (final help in _helps.reversed)
      if (help.helper == me && help.isChosen && !help.isDeclined)
        if (_person(me, help.asker) case final person?)
          {
            'id': help.id,
            'name': person['name'],
            'accepted': help.isAccepted,
            'lastAlert': _alertOf(help.asker),
          },
  ];

  Object? _alertOf(int asker) {
    final last = phones[asker]?.alarms.values
        .where((it) => (it.alertedAt ?? 0) > now - 12 * _hour)
        .lastOrNull;
    return last == null
        ? null
        : {'alertedAt': last.alertedAt, 'awakeAt': last.awakeAt};
  }

  Object? _accept(int me, int id) {
    final help = _helps
        .where((it) => it.id == id && it.helper == me && it.isChosen)
        .firstOrNull;
    if (help == null) throw FakeRefusal.gone;
    help
      ..isAccepted = true
      ..isDeclined = false;
    told.add('ACCEPT ${help.asker}');
    return null;
  }

  Object? _decline(int me, int id) {
    final help = _helps
        .where((it) => it.id == id && it.helper == me)
        .firstOrNull;
    if (help == null) return null;
    if (!help.isAccepted) {
      help.isDeclined = true;
    } else {
      _helps.remove(help);
      told.add('END ${help.asker}');
    }
    return null;
  }

  // ---------- Getting up together ----------

  /// Those of the ward first, then friends, the favorites ahead.
  List<int> _mateIds(int me, String day) {
    final mine = phones[me]?.alarms['$day:WAKE'];
    final kind = friends.people[me]!.typeOn(day)?.kind;
    if (mine == null || kind == null || alone.contains(me)) return const [];
    if (day.compareTo(isoDay(friends.now())) < 0) return const [];
    return [
      for (final id in {
        for (final it in _colleaguesOf(me)) it.person.id,
        ...friends.people.keys,
      })
        if (id != me &&
            _person(me, id) != null &&
            !alone.contains(id) &&
            friends.people[id]!.typeOn(day)?.kind == kind &&
            phones[id]?.alarms['$day:WAKE'] != null)
          id,
    ];
  }

  bool _canNudge(int id, FakeAlarm alarm) =>
      alarm.awakeAt == null &&
      now >= alarm.ringsAt &&
      now < alarm.ringsAt + 3 * _hour &&
      !unreachable.contains(id);

  Object _mates(int me, String day) => [
    for (final id in _mateIds(me, day).take(3))
      if (phones[id]!.alarms['$day:WAKE'] case final alarm?)
        {
          ..._person(me, id)!,
          'state': alarm.awakeAt != null
              ? 'AWAKE'
              : now < alarm.ringsAt
              ? 'BEFORE_ALARM'
              : 'NO_ANSWER',
          'awakeAt': alarm.awakeAt,
          'canNudge': _canNudge(id, alarm),
        },
  ];

  Object? _nudge(int me, Map<String, dynamic> body) {
    final day = body['dutyDate'] as String;
    final other = _find(me, body);
    if (!_mateIds(me, day).contains(other)) throw FakeRefusal.gone;
    final alarm = phones[other]!.alarms['$day:WAKE']!;
    if (!_canNudge(other, alarm)) throw FakeRefusal.conflict;
    if (now - (alarm.nudgedAt ?? 0) < Duration.millisecondsPerMinute) {
      return null;
    }
    alarm.nudgedAt = now;
    told.add('NUDGE $other');
    return null;
  }
}
