import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/friends/ward_day.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  final day = dutyDate('2026-12-08');

  WardPerson person(int? id, String name, String? typeId) => WardPerson(
    memberId: id,
    name: name,
    isInRoster: true,
    roster: SharedRoster(
      days: {if (typeId != null) day: SharedDay(DutyType.builtInById[typeId]!)},
    ),
  );

  String mine(
    String? typeId, {
    Map<String, String?> others = const {},
    bool isWhole = true,
    String now = '2026-12-08 12:00',
  }) => WardWords.myDay(
    WardDay.of(day, [
      person(1, '김하린', typeId),
      for (final MapEntry(key: name, value: typeId) in others.entries)
        person(name.hashCode, name, typeId),
    ], me: 1),
    isWhole: isWhole,
    now: dutyTime(now),
  );

  test('says what a day of the ward is to me', () {
    expect(mine(null), '이날 내 근무는 아직 없어요');
    expect(mine('O'), '나는 쉬는 날이에요');
    expect(mine('N', others: {'박서윤': 'N'}), '박서윤님과 함께 나이트예요');
    expect(
      mine('D', others: {'박서윤': 'D', '강예린': 'D', '임은아': 'E'}),
      '박서윤 · 강예린님과 함께 데이예요',
    );
    expect(mine('E'), '이브닝은 나 혼자예요');
  });

  test('says that I am alone only where that is known', () {
    expect(mine('E', isWhole: false), '나는 이브닝이에요');
    expect(mine('E', others: {'박서윤': null}), '나는 이브닝이에요');
    // Nobody has company in a course.
    expect(mine('T'), '나는 교육이에요');
  });

  test('speaks of a shift that is over as of one', () {
    String at(String now, String? typeId, {String? other}) =>
        mine(typeId, others: {'박서윤': ?other}, now: now);
    expect(at('2026-12-08 22:59', 'E'), '이브닝은 나 혼자예요');
    expect(at('2026-12-08 23:00', 'E'), '이브닝은 나 혼자였어요');
    expect(at('2026-12-09 03:20', 'E', other: 'E'), '박서윤님과 함께 이브닝이었어요');
    // Those of the night are still there.
    expect(at('2026-12-09 03:20', 'N', other: 'N'), '박서윤님과 함께 나이트예요');
    expect(at('2026-12-09 07:00', 'N', other: 'N'), '박서윤님과 함께 나이트였어요');
    expect(at('2026-12-08 23:59', 'O'), '나는 쉬는 날이에요');
    expect(at('2026-12-09 00:00', 'O'), '나는 쉬는 날이었어요');
    expect(at('2026-12-09 00:00', null), '이날 내 근무는 없어요');
  });

  Ward ward({
    int members = 1,
    List<String> waiting = const [],
    bool hasRoster = false,
  }) => Ward(
    hospital: '가나대학교병원',
    name: '72병동',
    me: const WardMe(id: 1, name: '김하린'),
    members: [
      for (var id = 1; id <= members; id++) WardMember(id: id, name: '김$id'),
    ],
    waitingNames: waiting,
    months: [if (hasRoster) dutyDate('2026-12-01')],
  );

  test('says who is in and who is missing', () {
    expect(WardWords.whoIsIn(ward()), ('아직 나 혼자예요', '같이 일하는 사람을 불러 보세요'));
    expect(WardWords.whoIsIn(ward(waiting: ['강○린'], hasRoster: true)), (
      '아직 나 혼자예요',
      '1명은 아직이에요',
    ));
    expect(WardWords.whoIsIn(ward(members: 3, hasRoster: true)), (
      '3명이 들어왔어요',
      '모두 모였어요',
    ));
    // Nobody knows how many there should be without a roster.
    expect(WardWords.whoIsIn(ward(members: 3)), (
      '3명이 들어왔어요',
      '같이 일하는 사람을 불러 보세요',
    ));
  });

  test('names a month by its year only where that is needed', () {
    final today = dutyDate('2026-12-28');
    String month(String iso) => WardWords.month(dutyDate(iso), today);
    expect(month('2026-12-01'), '12월');
    expect(month('2027-01-01'), '1월');
    expect(month('2026-06-01'), '6월');
    expect(month('2026-05-01'), '2026년 5월');
    expect(month('2025-12-01'), '2025년 12월');
  });

  test('writes a code in two parts, and the hours in short', () {
    expect(WardWords.code('724K9P'), '724 K9P');
    expect(WardWords.code('724'), '724');
    expect(WardWords.hours(DutyType.builtInById['D']!), '07–15시');
    expect(
      WardWords.hours(
        const DutyType(
          id: 'early',
          letter: 'D1',
          name: '이른 데이',
          kind: DutyKind.day,
          startMinute: 390,
          endMinute: 900,
        ),
      ),
      '06:30–15:00',
    );
    expect(WardWords.hours(DutyType.builtInById['O']!), isNull);
  });
}
