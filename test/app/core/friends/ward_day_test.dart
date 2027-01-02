import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_day.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

const _me = 1;
final _day = dutyDate('2026-12-08');

DutyType _type(String id) => DutyType.builtInById[id]!;

/// 데이 from half past six, as some wards have it.
const _early = DutyType(
  id: 'early',
  letter: 'D1',
  name: '이른 데이',
  kind: DutyKind.day,
  startMinute: 6 * 60 + 30,
  endMinute: 15 * 60,
);

WardPerson _person(
  int? id,
  String name,
  DutyType? type, {
  bool isElsewhere = false,
}) => WardPerson(
  memberId: id,
  name: name,
  isInRoster: true,
  roster: SharedRoster(days: {if (type != null) _day: SharedDay(type)}),
  elsewhere: {if (isElsewhere) _day},
);

List<String> _names(Iterable<WardPerson> people) => [
  for (final person in people) person.name,
];

void main() {
  test('tells who works when, in the order they begin', () {
    final day = WardDay.of(_day, [
      _person(_me, '김하린', _type('N')),
      _person(2, '강예린', _type('E')),
      _person(3, '박지수', _type('D')),
      _person(4, '임은아', _type('O')),
      _person(5, '최서진', _type('V')),
      _person(null, '윤○원', _type('N')),
      _person(null, '오○안', null),
    ], me: _me);
    expect(
      [for (final shift in day.shifts) shift.type.letter],
      ['D', 'E', 'N'],
    );
    expect(_names(day.shifts.last.people), ['김하린', '윤○원']);
    expect(_names(day.withMe), ['윤○원']);
    // Why somebody is off is their own business.
    expect(_names(day.off), ['임은아', '최서진']);
    expect(_names(day.unknown), ['오○안']);
    expect(day.mine!.letter, 'N');
    expect(day.isEmpty, isFalse);
  });

  test('puts those of the same hours together, whatever they call it', () {
    const other = DutyType(
      id: 'other',
      letter: '데',
      name: '데이근무',
      kind: DutyKind.day,
      startMinute: 7 * 60,
      endMinute: 15 * 60,
    );
    final people = [
      _person(2, '강예린', other),
      _person(3, '박지수', _type('D')),
      _person(4, '임은아', _type('D')),
      _person(5, '최서진', _early),
    ];
    final day = WardDay.of(_day, people, me: _me);
    expect(
      [
        for (final shift in day.shifts)
          (shift.type.letter, shift.people.length),
      ],
      // As most of them have it, and the earlier one first.
      [('D1', 1), ('D', 3)],
    );
    // Mine is called as I call it.
    final mine = WardDay.of(_day, [
      ...people,
      _person(_me, '김하린', other),
    ], me: _me);
    expect(mine.shifts.last.type.letter, '데');
  });

  test('whoever works on another ward is not at work here', () {
    final day = WardDay.of(_day, [
      _person(_me, '김하린', _type('D'), isElsewhere: true),
      _person(2, '강예린', _type('D')),
      _person(3, '박지수', _type('N'), isElsewhere: true),
    ], me: _me);
    expect(_names(day.shifts.single.people), ['강예린']);
    expect(_names(day.elsewhere), ['김하린', '박지수']);
    expect((day.mine!.letter, day.isMineElsewhere), ('D', true));
    expect(day.withMe, isEmpty);
  });

  test('education comes after the shifts', () {
    final day = WardDay.of(_day, [
      _person(2, '강예린', _type('T')),
      _person(3, '박지수', _type('N')),
    ], me: _me);
    expect([for (final shift in day.shifts) shift.type.letter], ['N', '교']);
  });

  test('knows of nothing on an empty day', () {
    final day = WardDay.of(_day, [_person(2, '강예린', null)], me: _me);
    expect(day.isEmpty, isTrue);
    expect(day.mine, isNull);
    expect(day.withMe, isEmpty);
  });

  test('says who is at work right now', () {
    final day = WardDay.of(_day, [
      _person(2, '강예린', _type('D')),
      _person(3, '박지수', _type('N')),
    ], me: _me);
    List<String> on(String time) => [
      for (final shift in day.shifts)
        if (shift.isOnAt(dutyTime(time), day: _day)) shift.type.letter,
    ];
    expect(on('2026-12-08 06:59'), isEmpty);
    expect(on('2026-12-08 07:00'), ['D']);
    expect(on('2026-12-08 15:00'), isEmpty);
    expect(on('2026-12-08 23:30'), ['N']);
    // Until the morning after.
    expect(on('2026-12-09 06:59'), ['N']);
    expect(on('2026-12-09 07:00'), isEmpty);
  });

  test('before seven it is still the day before', () {
    expect(WardDay.at(dutyTime('2026-12-08 06:59')), dutyDate('2026-12-07'));
    expect(WardDay.at(dutyTime('2026-12-08 07:00')), _day);
    expect(WardDay.at(dutyTime('2027-01-01 03:00')), dutyDate('2026-12-31'));
  });

  test('finds the code in whatever was pasted', () {
    expect(WardInvite.codeIn(''), '');
    expect(WardInvite.codeIn('724'), '724');
    expect(WardInvite.codeIn('724 k9p'), '724K9P');
    expect(WardInvite.codeIn('724-K9P'), '724K9P');
    expect(WardInvite.codeIn('724K9PX'), '724K9P');
    expect(
      WardInvite.codeIn(
        '가나대학교병원 72병동 근무표를 같이 봐요\n'
        '듀잇 앱 ‘함께’에서 초대 코드 724 K9P 를 넣어 주세요',
      ),
      '724K9P',
    );
    expect(
      WardInvite.codeIn(
        '가나대학교병원 72병동 근무표를 같이 봐요\n'
        'https://www.dutyit.net/w/Ab3dEf9hIjK2mN5p\n초대 코드 ZZ2 34A',
      ),
      'ZZ234A',
    );
    // The number of the ward is none.
    expect(WardInvite.codeIn('72병동 초대 코드 724K9P'), '724K9P');
  });
}
