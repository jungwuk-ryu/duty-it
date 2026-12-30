import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  const middle = DutyType(
    id: 'M',
    letter: 'M',
    name: '중간',
    kind: DutyKind.day,
    startMinute: 11 * 60,
    endMinute: 19 * 60,
  );
  const long = DutyType(
    id: 'L',
    letter: 'L',
    name: '열두 시간',
    kind: DutyKind.day,
    startMinute: 7 * 60,
    endMinute: 19 * 60,
  );
  const call = DutyType(
    id: 'C',
    letter: '콜',
    name: '콜 대기',
    kind: DutyKind.call,
    startMinute: 18 * 60,
    endMinute: 8 * 60,
  );
  const timeless = DutyType(
    id: 'S',
    letter: 'S',
    name: '상근',
    kind: DutyKind.day,
  );
  const odd = DutyType(
    id: 'Q',
    letter: 'Q',
    name: '모르는 근무',
    kind: DutyKind.unknown,
  );
  const types = [middle, long, call, timeless, odd];

  /// The roster [ids] stand for from the 10th on, as friends see it.
  SharedRoster shown(String ids) => SharedRoster.of(
    dutyRoster('2026-12-10', ids, types: types),
    from: dutyDate('2026-12-10'),
    to: dutyDate('2027-01-31'),
  );

  /// The time on the 11th of a roster that starts on the 10th.
  Freedom on11(String ids) => shown(ids).freedomOn(dutyDate('2026-12-11'));

  int at(int hour, [int minute = 0]) => hour * 60 + minute;

  group('time for others', () {
    test('a day off is free from the morning on, all day', () {
      expect(on11('O O O'), Freedom(FreeTime(at(9), at(23), isWholeDay: true)));
      expect(on11('O V O'), Freedom(FreeTime(at(9), at(23), isWholeDay: true)));
    });

    test('and ends sooner the evening before an early start', () {
      expect(on11('O O D').time!.until, at(21));
      expect(on11('O O T').time!.until, at(21));
      expect(on11('O O E').time!.until, at(23));
      expect(on11('O O M').time!.until, at(23));
      expect(on11('O O').time!.until, at(23));
    });

    test('after a night it starts when that is slept off, and is no '
        'whole day', () {
      expect(on11('N O O'), Freedom(FreeTime(at(14), at(23))));
      expect(on11('N O D'), Freedom(FreeTime(at(14), at(21))));
    });

    test('before or after work, whichever is longer', () {
      expect(on11('O D O'), Freedom(FreeTime(at(15, 40), at(23))));
      expect(on11('O D D'), Freedom(FreeTime(at(15, 40), at(21))));
      expect(on11('O E O'), Freedom(FreeTime(at(9), at(13, 40))));
      expect(on11('O T O'), Freedom(FreeTime(at(17, 40), at(23))));
      expect(on11('O M O'), Freedom(FreeTime(at(19, 40), at(23))));
      expect(on11('O L D'), Freedom(FreeTime(at(19, 40), at(21))));
    });

    test('an evening after a night leaves none', () {
      expect(on11('N E O'), Freedom.none);
    });

    test('before the first night there is the middle of the day, and between '
        'two nothing', () {
      expect(on11('O N N'), Freedom(FreeTime(at(11), at(16, 30))));
      expect(on11('N N O'), Freedom.none);
    });

    test('nobody on standby is promised', () {
      expect(on11('O C O'), Freedom.none);
    });

    test('what is not known stays unknown', () {
      expect(on11('O - O'), Freedom.unknown);
      expect(on11('O Q O'), Freedom.unknown);
      expect(on11('O S O'), Freedom.unknown);
      // Which half of the day it takes is not said.
      expect(on11('O hf O'), Freedom.unknown);
    });
  });

  group('time together', () {
    final whole = Freedom(FreeTime(at(9), at(23), isWholeDay: true));
    final afterDay = Freedom(FreeTime(at(15, 40), at(23)));
    final beforeEvening = Freedom(FreeTime(at(9), at(13, 40)));

    test('is what everybody has', () {
      expect(Freedom.ofAll([whole, whole]), whole);
      expect(Freedom.ofAll([whole, afterDay]), afterDay);
      expect(Freedom.ofAll([afterDay, beforeEvening]), Freedom.none);
    });

    test('is not worth a mention under two and a half hours', () {
      final until1810 = Freedom(FreeTime(at(9), at(18, 10)));
      final until1809 = Freedom(FreeTime(at(9), at(18, 9)));
      expect(Freedom.ofAll([afterDay, until1810]).time!.length, 150);
      expect(Freedom.ofAll([afterDay, until1809]), Freedom.none);
    });

    test('one who has none settles it, whatever is unknown of others', () {
      expect(Freedom.ofAll([Freedom.unknown, Freedom.none]), Freedom.none);
      expect(Freedom.ofAll([Freedom.none, Freedom.unknown]), Freedom.none);
      expect(Freedom.ofAll([whole, Freedom.unknown]), Freedom.unknown);
      expect(Freedom.ofAll([]), Freedom.unknown);
    });

    test('today only what is left of the day counts', () {
      expect(
        Freedom.ofAll([whole, whole], fromNow: at(19)),
        Freedom(FreeTime(at(19), at(23), isWholeDay: true)),
      );
      expect(Freedom.ofAll([whole], fromNow: at(21)).time!.length, 120);
      expect(Freedom.ofAll([whole], fromNow: at(21, 1)), Freedom.none);
      expect(Freedom.ofAll([beforeEvening], fromNow: at(15)), Freedom.none);
      // In the morning it is as on any other day, but for less.
      expect(Freedom.ofAll([whole], fromNow: at(7)), whole);
    });
  });

  test('days off with somebody are those nothing takes any of', () {
    final days = [
      for (var i = 0; i < 7; i++)
        DutyRoster.dayAfter(dutyDate('2026-12-11'), i),
    ];
    List<int> with_(String mine, String theirs) => [
      for (final day in shown(
        theirs,
      ).offWith(dutyRoster('2026-12-10', mine, types: types), days))
        day.day,
    ];
    expect(with_('D O O D O V D O', 'D O D O O O O O'), [11, 14, 15, 17]);
    // The night before is slept off, on the first of the days as well.
    expect(with_('N O O N O O D D', 'O O O O O O O O'), [12, 15]);
    expect(with_('O O O O O O O O', 'N O O N O O D D'), [12, 15]);
    // Nobody knows of the others.
    expect(with_('O - O', 'O O -'), isEmpty);
    expect(shown('O O').offWith(DutyRoster.empty, const []), isEmpty);
  });

  group('what the server says', () {
    // The shape of its answer to `GET /api/v1/friends/duties`.
    final answer = jsonDecode(
      '''
      {"friendId": 31,
       "duties": [
         {"kind": "NIGHT", "letter": "N", "name": "나이트",
          "startMinute": 1380, "endMinute": 420, "partial": false,
          "freeFromMinute": null, "dates": ["2026-12-10", "2026-12-14"]},
         {"kind": "OFF", "letter": null, "name": null, "startMinute": null,
          "endMinute": null, "partial": false, "freeFromMinute": 840,
          "dates": ["2026-12-11"]},
         {"kind": "LEAVE", "letter": null, "name": null, "startMinute": null,
          "endMinute": null, "partial": true, "freeFromMinute": null,
          "dates": ["2026-12-12"]}],
       "sleeps": [
         {"startMinute": 420, "endMinute": 840, "dates": ["2026-12-11"]}]}''',
    ) as Map<String, dynamic>;

    test('is read day by day', () {
      final roster = SharedRoster.fromValue(answer);
      expect(roster.typeOn(dutyDate('2026-12-14'))!.letter, 'N');
      expect(roster.typeOn(dutyDate('2026-12-10'))!.isNight, isTrue);
      final off = roster.on(dutyDate('2026-12-11'))!;
      expect((off.type.kind, off.freeFrom), (DutyKind.off, 840));
      final half = roster.on(dutyDate('2026-12-12'))!;
      expect((half.type.name, half.isPartial), ('휴가', true));
      expect(roster.sleeps, {dutyDate('2026-12-11'): (start: 420, end: 840)});
      expect(roster.on(dutyDate('2026-12-13')), isNull);
    });

    test('and comes back the same from the phone', () {
      final roster = SharedRoster.fromValue(answer);
      final again = SharedRoster.fromValue(
        jsonDecode(jsonEncode(roster.toValue())) as Map<String, dynamic>,
      );
      expect(again.days, roster.days);
      expect(again.sleeps, roster.sleeps);
    });

    test('of a leave no more than that it is one', () {
      final mine = SharedRoster.of(
        dutyRoster('2026-12-10', 'N O sk hf D'),
        from: dutyDate('2026-12-10'),
        to: dutyDate('2026-12-14'),
      );
      final seen = mine.asSeen;
      expect(mine.typeOn(dutyDate('2026-12-12'))!.name, '병가');
      expect(
        [for (final shown in seen.days.values) shown.type.name],
        ['나이트', '쉬는 날', '휴가', '휴가', '데이'],
      );
      expect(
        [for (final shown in seen.days.values) shown.isPartial],
        [false, false, false, true, false],
      );
      // The time there is for others stays the same.
      expect(seen.on(dutyDate('2026-12-11'))!.freeFrom, 14 * 60);
      expect(seen.sleeps, mine.sleeps);
    });

    test('a later answer replaces the days it was asked for', () {
      final roster = SharedRoster.fromValue(answer).updatedWith(
        SharedRoster(days: {dutyDate('2026-12-12'): SharedDay(middle)}),
        from: dutyDate('2026-12-11'),
        to: dutyDate('2026-12-13'),
      );
      expect(roster.days.keys, {
        dutyDate('2026-12-10'),
        dutyDate('2026-12-12'),
        dutyDate('2026-12-14'),
      });
      expect(roster.typeOn(dutyDate('2026-12-12')), middle);
      expect(roster.sleeps, isEmpty);
    });

    test('gives two friends the same time as their own rosters do', () {
      final own = dutyRoster(
        '2026-12-01',
        'D D D O E E O N N N O O V D O E E E O O N N O O T O D D O O O',
      );
      final mine = SharedRoster.of(
        own,
        from: dutyDate('2026-12-01'),
        to: dutyDate('2026-12-31'),
      );
      final theirs = SharedRoster.fromValue(mine.toValue());
      for (final day in DutyRoster.daysOf(dutyDate('2026-12-01'))) {
        expect(theirs.freedomOn(day), mine.freedomOn(day), reason: '$day');
      }
    });
  });

  group('now', () {
    (PersonState, String, String) now(
      String time,
      String ids, {
      bool showsSleep = true,
    }) {
      final roster = shown(ids);
      final person = PersonNow.at(
        dutyTime('2026-12-$time'),
        showsSleep ? roster : SharedRoster(days: roster.days),
      );
      return (person.state, person.title, person.note);
    }

    test('around a day shift', () {
      expect(now('11 06:30', 'O D O'), (
        PersonState.beforeWork,
        '데이 전',
        '07:00 출근',
      ));
      expect(now('11 07:00', 'O D O'), (
        PersonState.working,
        '근무 중',
        '데이 · 15:00 퇴근',
      ));
      expect(now('11 15:00', 'O D O'), (
        PersonState.free,
        '퇴근했어요',
        '15:00에 끝났어요',
      ));
    });

    test('a night goes on past midnight', () {
      expect(now('11 03:00', 'N O O'), (
        PersonState.working,
        '근무 중',
        '나이트 · 07:00 퇴근',
      ));
      expect(now('10 23:00', 'N O O'), (
        PersonState.working,
        '근무 중',
        '나이트 · 07:00 퇴근',
      ));
    });

    test('and is slept off, which is said only of who shows it', () {
      expect(now('11 09:00', 'N O O'), (
        PersonState.sleeping,
        '자는 중',
        '14:00까지',
      ));
      expect(now('11 09:00', 'N O O', showsSleep: false), (
        PersonState.sleeping,
        '쉬는 날',
        '14:00부터 비어요',
      ));
      expect(now('11 09:00', 'N N O', showsSleep: false), (
        PersonState.sleeping,
        '나이트 전',
        '23:00 출근',
      ));
      expect(now('11 14:00', 'N O O'), (PersonState.free, '쉬는 날', '나이트 회복일'));
      expect(now('11 14:00', 'N N O'), (
        PersonState.beforeWork,
        '나이트 전',
        '23:00 출근',
      ));
    });

    test('on days off and leaves', () {
      expect(now('11 09:00', 'O O'), (PersonState.free, '쉬는 날', '오늘 종일'));
      expect(now('11 09:00', 'O V'), (PersonState.free, '휴가', '오늘 종일'));
      expect(now('11 09:00', 'O hf'), (PersonState.free, '휴가', '하루 중 일부만'));
    });

    test('on standby', () {
      expect(now('11 10:00', 'O C O'), (
        PersonState.beforeWork,
        '콜 대기 전',
        '18:00부터 대기',
      ));
      expect(now('12 02:00', 'O C O'), (
        PersonState.working,
        '대기 중',
        '콜 대기 · 08:00까지',
      ));
    });

    test('of what is not known nothing is made up', () {
      expect(now('11 10:00', 'O - O'), (
        PersonState.unknown,
        '아직 몰라요',
        '근무표가 아직 없어요',
      ));
      expect(now('11 10:00', 'O S O'), (PersonState.unknown, '상근', '시간은 몰라요'));
    });

    test('the server may tell the state alone', () {
      final person = PersonNow.at(
        dutyTime('2026-12-11 10:00'),
        SharedRoster.empty,
        status: 'WORKING',
      );
      expect((person.state, person.title), (PersonState.working, '근무 중'));
      expect(person.note, isEmpty);
      expect(
        PersonNow.at(
          dutyTime('2026-12-11 10:00'),
          SharedRoster.empty,
          status: 'UNKNOWN',
        ),
        PersonNow.unknown,
      );
      // Where the duty is known the phone's clock says more.
      expect(
        PersonNow.at(
          dutyTime('2026-12-11 16:00'),
          shown('O D O'),
          status: 'WORKING',
        ).title,
        '퇴근했어요',
      );
    });
  });
}
