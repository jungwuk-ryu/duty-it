import 'dart:async';

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/friend_phone.dart';

/// My phone in December 2026, with a friend since [since].
class _Phone extends FriendPhone {
  FakePerson meet(String name, {String? since}) {
    final person = server.add(name);
    server.connect(me, person, since: since);
    return person;
  }

  /// The days off of everybody, or null while they are not known.
  Map<String, List<String>>? daysOff([int year = 2026]) {
    final found = service.daysOffIn(year);
    if (found == null) return null;
    return {
      for (final MapEntry(key: friend, value: days) in found.entries)
        friend.name: [for (final day in days) AppUtils.formatIsoDate(day)]
          ..sort(),
    };
  }

  Future<void> look([int year = 2026]) => service.lookAtDaysOff(year);

  /// What was asked about rosters since the last look.
  List<String> takeAsked() {
    final asked = [
      for (final line in line.asked)
        if (line.contains('/duties')) line,
    ];
    line.asked.clear();
    return asked;
  }
}

void _on(String what, Future<void> Function(_Phone phone) body) =>
    testWidgets(what, (tester) async {
      final phone = _Phone();
      await body(phone);
      phone.service.onClose();
      await tester.pump(const Duration(seconds: 10));
    });

void main() {
  _on('needs no question for those who came this month', (phone) async {
    phone.meet('서연').works('2026-12-07', 'N O O D');
    await phone.open();
    phone.takeAsked();
    expect(phone.daysOff(), {
      '서연': ['2026-12-09'],
    });
    await phone.look();
    expect(phone.takeAsked(), isEmpty);
  });

  _on('asks for the months before, once', (phone) async {
    final seoyeon = phone.meet('서연', since: '2026-10-01');
    seoyeon
      ..works('2026-10-03', 'O D O')
      ..works('2026-11-30', 'O O D O');
    phone.meet('지우').works('2026-12-02', 'O');
    await phone.open();
    expect(phone.daysOff(), isNull, reason: 'it would be too few');

    phone.takeAsked();
    final look = phone.look();
    unawaited(phone.look());
    await look;
    final id = phone.service.book.value.friends
        .firstWhere((friend) => friend.name == '서연')
        .id;
    expect(phone.takeAsked(), [
      'GET /v1/friends/duties?from=2026-10-01&to=2026-11-30&friendIds=$id',
    ]);
    final known = {
      '서연': [
        '2026-10-03',
        '2026-10-05',
        '2026-11-30',
        '2026-12-01',
        '2026-12-03',
      ],
      '지우': ['2026-12-02'],
    };
    expect(phone.daysOff(), known);

    await phone.look();
    expect(phone.takeAsked(), isEmpty);
    // What is over may still be put right, though seldom.
    seoyeon.works('2026-10-03', 'E');
    phone.now = phone.now.add(const Duration(hours: 13));
    await phone.look();
    expect(phone.daysOff()!['서연']!.first, '2026-10-05');
    // The book is as it was: it goes to the phone's storage.
    expect(
      phone.service.book.value.rosterOf(id).days.keys,
      isNot(contains(dutyDate('2026-10-05'))),
    );
  });

  _on('does not take the last month for this one', (phone) async {
    phone.meet('서연').works('2026-12-31', 'O O O');
    await phone.open();
    expect(phone.daysOff()!['서연'], hasLength(3));
    phone.now = dutyTime('2027-01-01 00:01');
    expect(phone.daysOff(), isNull);
    expect(phone.daysOff(2027), isNull);
    await phone.service.refresh();
    expect(phone.daysOff(2027)!['서연'], contains('2027-01-02'));
    expect(phone.daysOff(), isNull, reason: 'December is over');
    await phone.look();
    expect(phone.daysOff()!['서연'], contains('2026-12-31'));
  });

  _on('looks at another year for itself', (phone) async {
    phone.meet('서연', since: '2025-11-01')
      ..works('2025-12-31', 'O O')
      ..works('2026-12-07', 'O');
    phone.meet('지우').works('2026-12-07', 'O');
    await phone.open();
    phone.takeAsked();
    await phone.look(2025);
    expect(phone.takeAsked().single, contains('from=2025-11-01&to=2025-12-31'));
    expect(phone.daysOff(2025)!['서연'], contains('2025-12-31'));
    expect(phone.daysOff(), isNull);
    await phone.look();
    expect(phone.takeAsked().single, contains('from=2026-01-01&to=2026-11-30'));
    expect(phone.daysOff()!['서연'], ['2026-01-01', '2026-12-07']);
    // Nobody shows anything of what comes.
    await phone.look(2027);
    expect(phone.takeAsked(), isEmpty);
  });

  _on('says nothing until the server answers', (phone) async {
    phone.meet('서연', since: '2026-11-01').works('2026-11-05', 'O');
    await phone.open();
    phone.line.trouble = 500;
    await phone.look();
    expect(phone.daysOff(), isNull);
    phone.line.trouble = null;
    await phone.look();
    expect(phone.daysOff(), {
      '서연': ['2026-11-05'],
    });
  });

  _on('leaves out who does not show it', (phone) async {
    final seoyeon = phone.meet('서연', since: '2026-11-01')
      ..works('2026-11-05', 'O');
    phone.server.share(seoyeon, phone.me, {'daysOff': false});
    await phone.open();
    phone.takeAsked();
    await phone.look();
    expect(phone.takeAsked(), isEmpty);
    expect(phone.daysOff(), isEmpty);
  });

  _on('goes with the account', (phone) async {
    phone.meet('서연', since: '2026-11-01').works('2026-11-05', 'O');
    await phone.open();
    // An answer that comes after somebody else signed in is not theirs.
    final late = Completer<void>();
    phone.line.holdsBack = late;
    final look = phone.look();
    phone.signIn('B');
    phone.line.holdsBack = null;
    late.complete();
    await look;
    await settle();
    expect(phone.daysOff(), isNull);
    await phone.look();
    expect(phone.daysOff(), isNotEmpty);
    phone.signIn('C');
    await settle();
    expect(phone.daysOff(), isNull);
  });

  test('splits a year of many friends', () async {
    final phone = _Phone();
    for (var i = 0; i < 230; i++) {
      phone.meet('친구$i', since: '2026-01-01');
    }
    await phone.open();
    phone.takeAsked();
    await phone.look();
    // 334 days of 109 friends are what one answer holds.
    expect(phone.takeAsked(), hasLength(3));
    expect(phone.daysOff(), hasLength(230));
    phone.service.onClose();
  });
}
