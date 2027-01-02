import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/wake/wake_candidate.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// Everything here is about the day duty of the 10th, for which I get up at
/// 05:20.
final _today = dutyDate('2026-12-08');

WakePlan _plan(String first, String ids) => WakePlan.of(
  dutyRoster(first, ids),
  timing: const DutyTiming(commuteMinutes: 40),
  settings: const WakeSettings(),
  from: dutyDate(first),
  to: DutyRoster.dayAfter(dutyDate(first), 60),
);

final _alarm = _plan('2026-12-10', 'D').alarms.single;

Friend _friend(int id, String name) =>
    Friend(id: id, name: name, visibleFrom: dutyDate('2026-12-01'));

/// What somebody shows of the 9th and the 10th.
SharedRoster _shown(String ids, {List<DutyType> types = const []}) =>
    SharedRoster.of(
      dutyRoster('2026-12-09', ids, types: types),
      from: dutyDate('2026-12-09'),
      to: dutyDate('2026-12-10'),
    );

Ward _ward(List<WardMember> others, [String name = '72병동']) => Ward(
  hospital: '가나대학교병원',
  name: name,
  me: const WardMe(id: 1, name: '김가나'),
  members: [
    const WardMember(id: 1, name: '김가나'),
    ...others,
  ],
);

WardPerson _person(int? id, String name, String ids) =>
    WardPerson(memberId: id, name: name, isInRoster: true, roster: _shown(ids));

List<String> _said(List<WakeCandidate> all) => [
  for (final it in all) '${it.name}: ${it.note}',
];

void main() {
  test('puts those first who are up when the alarm rings', () {
    final all = WakeCandidate.among(
      today: _today,
      alarm: _alarm,
      friends: [
        _friend(1, '모르는친구'),
        _friend(2, '쉬는친구'),
        _friend(3, '밤근무친구'),
        _friend(4, '데이친구'),
        _friend(5, '이브닝친구'),
      ],
      rosters: {
        2: _shown('E O'),
        3: _shown('N O'),
        4: _shown('O D'),
        5: _shown('O E'),
      },
      wards: [
        (
          _ward(const [
            WardMember(id: 2, name: '이다라'),
            WardMember(id: 3, name: '최나라'),
          ]),
          [_person(2, '이다라', 'O D'), _person(3, '최나라', 'N em')],
        ),
      ],
    );
    expect(_said(all), [
      '이다라: 72병동 · 10일 같은 데이, 비슷한 기상 시각',
      '데이친구: 10일 같은 데이, 비슷한 기상 시각',
      '밤근무친구: 10일 07:00까지 나이트 근무',
      '최나라: 72병동 · 10일 07:00까지 나이트 근무',
      '쉬는친구: 10일 쉬는 날',
      '모르는친구: null',
      '이브닝친구: null',
    ]);
    expect(all.map((it) => it.fit).toSet(), WakeFit.values.toSet());
    expect(all.first.person, const WakePerson(memberId: 2));
    expect(all[1].person, const WakePerson(friendId: 4));
  });

  test(
    'a friend in the ward is one person, whichever roster tells of them',
    () {
      final all = WakeCandidate.among(
        today: _today,
        alarm: _alarm,
        // This one shows friends nothing.
        friends: [_friend(7, '가람')],
        wards: [
          (
            _ward(const [WardMember(id: 2, name: '이가람', friendId: 7)]),
            [_person(2, '이가람', 'O D')],
          ),
        ],
      );
      expect(_said(all), ['가람: 10일 같은 데이, 비슷한 기상 시각']);
      expect(all.single.person, const WakePerson(friendId: 7, memberId: 2));
    },
  );

  test('says nothing of a morning it knows nothing about', () {
    const late = DutyType(
      id: 'L',
      letter: 'L',
      name: '늦은 데이',
      kind: DutyKind.day,
      startMinute: 9 * 60,
      endMinute: 17 * 60,
    );
    const evening = DutyType(
      id: 'M',
      letter: 'M',
      name: '짧은 나이트',
      kind: DutyKind.night,
      startMinute: 21 * 60,
      endMinute: 5 * 60,
    );
    const half = DutyType(
      id: 'H',
      letter: 'H',
      name: '반차',
      kind: DutyKind.leave,
      leaveQuarters: 2,
    );
    final all = WakeCandidate.among(
      today: _today,
      alarm: _alarm,
      friends: [_friend(1, '가'), _friend(2, '나'), _friend(3, '다')],
      rosters: {
        // Two hours later than me.
        1: _shown('O L', types: const [late]),
        // Home before I get up, and most likely asleep.
        2: _shown('M -', types: const [evening]),
        3: _shown('O H', types: const [half]),
      },
      // Whoever did not come in is nobody to ask, nor a stand-in for a friend
      // whose duties are not known.
      wards: [
        (_ward(const []), [_person(null, '박○라', 'O D')]),
      ],
    );
    expect(_said(all), ['가: null', '나: null', '다: null']);
  });

  test('goes by where they are known from without an alarm', () {
    final all = WakeCandidate.among(
      today: _today,
      friends: [_friend(1, '가'), _friend(2, '나')],
      rosters: {1: _shown('O D')},
      groups: const [
        FriendGroup(id: 1, name: '입사 동기', friendIds: [2]),
      ],
      wards: [
        (_ward(const [WardMember(id: 2, name: '이다라')]), const []),
        (_ward(const [WardMember(id: 9, name: '박마바')], '중환자실'), const []),
      ],
    );
    expect(_said(all), ['가: null', '나: 입사 동기', '이다라: 72병동', '박마바: 중환자실']);
  });

  test('names the month where it is another one', () {
    final all = WakeCandidate.among(
      today: dutyDate('2026-11-30'),
      alarm: _alarm,
      friends: [_friend(1, '가')],
      rosters: {1: _shown('O D')},
    );
    expect(all.single.note, '12월 10일 같은 데이, 비슷한 기상 시각');
  });

  test('is about the next hard morning, or else the next early one', () {
    // The day duty of the 12th comes right after an evening one.
    final plan = _plan('2026-12-08', 'D D E O E D O D');
    final now = dutyTime('2026-12-08 12:00');
    expect(plan.nextMorning(now)?.day, dutyDate('2026-12-13'));
    expect(
      plan.nextMorning(dutyTime('2026-12-13 12:00'))?.day,
      dutyDate('2026-12-15'),
    );
    expect(plan.nextMorning(dutyTime('2026-12-15 12:00')), null);
    expect(_plan('2026-12-08', 'D D').nextMorning(now)?.key, '2026-12-09:WAKE');
  });
}
