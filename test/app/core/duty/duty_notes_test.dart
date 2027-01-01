import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';

void main() {
  final types = DutyRoster.empty.usable;
  final december = DateTime.utc(2026, 12);

  /// What each day of December is in [found], a dot for none and a question
  /// mark where it is not clear.
  String december2026(DutyNotes found) => [
    for (final day in DutyRoster.daysOf(december))
      if (found.unclear.contains(day))
        '?'
      else if (found.duties[day] case final duty?)
        duty.meaning?.typeId ?? '*'
      else
        '.',
  ].join();

  DutyNotes find(
    Iterable<CalendarNote> notes, {
    KnownSigns known = const KnownSigns(),
    Iterable<DutyType>? types,
  }) => DutyNotes.find(
    notes,
    types: types ?? DutyRoster.empty.usable,
    known: known,
  );

  const full = 'DDENNOODDEEOONNNOODDDOEEVOONNOO';

  test('finds a roster among everything else', () {
    final found = find([
      ...notesOf(december, full, {'D': '데이', 'E': 'Eve', 'N': 'N'}),
      note('이브 디너', 24),
      note('치과', 9),
      note('엄마 생신', 12),
      note('월급', 25),
      for (var day = 2; day < 30; day += 3) note('요가', day, isLong: false),
    ]);
    expect(december2026(found), full);
    expect(found.titlesOn(DateTime.utc(2026, 12, 24)), ['Eve']);
  });

  test('knows a duty by the many ways it is written', () {
    for (final title in [
      'D', 'd', 'Day', 'DAY', '데이', '데이 근무', '데이근무', '[근무] D', '근무: D', //
      'D 07:00~15:00', 'D(07-15)', '07:00 - 15:00 D', 'D 7시~15시', 'D ☀️',
      '☀️데이', 'D (데이)', '듀티 D', 'D!',
    ]) {
      final found = find([for (var day = 1; day <= 5; day++) note(title, day)]);
      expect(found.duties.length, 5, reason: title);
      expect(found.duties.values.first.meaning?.typeId, 'D', reason: title);
    }
    for (final title in ['D-7', 'D-day', 'D/E', '데이트', '데이터 정리', 'N빵']) {
      final found = find([
        ...notesOf(december, 'EEEE...........................'),
        note(title, 20),
      ]);
      expect(found.duties.length, 4, reason: title);
    }
  });

  group('days off', () {
    test('are no roster on their own', () {
      expect(
        find([
          note('연차', 4), note('연차', 11), note('휴가', 21, to: 24), //
          note('교육', 14), note('휴무', 28),
        ]).duties,
        isEmpty,
      );
    });

    test('and trainings count beside a roster, on days that are free', () {
      final found = find([
        ...notesOf(december, 'DDENN..DDEE..NNN..DDD.EE...NN..'),
        note('휴가', 25, to: 27),
        note('교육', 6),
        // At work that day as well.
        note('교육', 8),
      ]);
      expect(december2026(found), 'DDENNT.DDEE..NNN..DDD.EEVVVNN..');
      expect(found.unclear, isEmpty);
    });

    test('of a month without a roster stay out', () {
      final found = find([
        ...notesOf(december, full),
        for (var day = 1; day < 5; day++) note('O', day, month: 11),
      ]);
      expect(found.firstDay, DateTime.utc(2026, 12));
    });
  });

  group('a word for something to do as well', () {
    test('is no duty when it is there now and then', () {
      final found = find([
        ...notesOf(december, 'DDENN..DDEE..NNN..DDD.EE...NN..'),
        note('저녁', 6),
        note('이브', 25),
        for (var day = 2; day < 30; day += 5) note('밤', day, isLong: false),
      ]);
      expect(december2026(found), 'DDENN..DDEE..NNN..DDD.EE...NN..');
    });

    test('is one when it is there again and again all day', () {
      final found = find(
        notesOf(december, full, {'D': '낮', 'E': '저녁', 'N': '밤', 'O': '쉼'}),
      );
      expect(december2026(found), full.replaceAll('O', '*'));
    });
  });

  group('a title nobody knows', () {
    test('is a duty if it is short and often there', () {
      final found = find(notesOf(december, full, {'N': 'NC'}));
      expect(december2026(found), full.replaceAll('N', '*'));
    });

    test('is none if it is on days that have a duty', () {
      final found = find([
        ...notesOf(december, full),
        for (var day = 1; day < 30; day += 2) note('운동', day),
      ]);
      expect(december2026(found), full);
      expect(found.unclear, isEmpty);
    });

    test('is none if it takes an hour, or says a lot', () {
      final found = find([
        ...notesOf(december, 'DDDDDEEEEE.....................'),
        for (var day = 12; day < 30; day += 2) note('헬스', day, isLong: false),
        for (var day = 13; day < 30; day += 2) note('스터디 카페 가기', day),
      ]);
      expect(found.duties.length, 10);
    });

    test('is one of a roster only together with others', () {
      const own = {'D': '1', 'E': '2', 'N': '3', 'O': '쉼', 'V': '쉼'};
      expect(find(notesOf(december, full, own)).duties.length, 31);
      expect(
        find([for (var day = 1; day < 31; day++) note('물 마시기', day)]).duties,
        isEmpty,
      );
      expect(
        find([
          for (var day = 1; day < 31; day += 2) note('운동', day),
          for (var day = 1; day < 31; day += 3) note('독서', day),
        ]).duties,
        isEmpty,
      );
    });
  });

  test('two duties on one day leave it open', () {
    final found = find([
      ...notesOf(december, full),
      note('E', 1),
      // The same said twice.
      note('나이트', 4),
    ]);
    expect(december2026(found), '?${full.substring(1)}');
    expect(found.titlesOn(DateTime.utc(2026, 12)), ['D', 'E']);
  });

  test('several days in a row are written once', () {
    final found = find([
      note('D', 1, to: 3), note('N', 6, to: 8), note('E', 10, to: 12), //
      note('휴가', 14, to: 20),
    ]);
    expect(december2026(found), 'DDD..NNN.EEE.VVVVVVV...........');
  });

  test('remembers what a title stood for', () {
    final known = const KnownSigns().learn([
      (const WrittenSign('NC'), const SignAnswer.duty('N')),
      (const WrittenSign('쉼'), const SignAnswer.duty('O')),
      (const WrittenSign('운동'), const SignAnswer.none()),
    ]);
    final found = find([
      ...notesOf(december, full, {'N': 'nc', 'O': '쉼'}),
      for (var day = 6; day < 31; day += 5) note('운동', day),
      // Says the same as the one from before.
      note('나이트', 4),
    ], known: known);
    expect(december2026(found), full);
  });

  test('goes by the duties the ward has itself', () {
    final mid = DutyType(
      id: 'abcd1234',
      kind: DutyKind.day,
      letter: 'M',
      name: '중간 근무',
      startMinute: 660,
      endMinute: 1140,
    );
    final found = find(
      notesOf(december, full, {'E': '중간 근무'}),
      types: [...types, mid],
    );
    expect(found.duties[DateTime.utc(2026, 12, 3)]!.meaning!.typeId, mid.id);
  });

  group('calendars of several people', () {
    List<List<String>> people(List<CalendarNote> notes) => [
      for (final (:calendars, notes: _) in DutyNotes.byPerson(
        notes,
        types: types,
      ))
        calendars,
    ];

    test('are kept apart where they say different things', () {
      final found = DutyNotes.byPerson([
        ...notesOf(december, full, const {}, 'mine'),
        ...notesOf(december, 'EEDDDOONNNOODDDOOEEEOONNNOODDDO', const {
          'D': '주간',
          'N': '야간',
          'O': '비번',
        }, 'theirs'),
        note('치과', 9, calendar: 'other'),
      ], types: types);
      expect(
        [for (final person in found) person.calendars],
        [
          ['mine'],
          ['theirs'],
        ],
      );
      expect(december2026(found.first.notes), full);
      expect(found.last.notes.unclear, isEmpty);
    });

    test('are one where each has a duty of its own', () {
      final notes = [
        for (final letter in ['D', 'E', 'N', 'O', 'V'])
          ...notesOf(
            december,
            full.replaceAll(RegExp('[^$letter]'), '.'),
            const {},
            letter,
          ),
      ];
      final person = DutyNotes.byPerson(notes, types: types).single;
      expect(person.calendars.toSet(), {'D', 'E', 'N', 'O', 'V'});
      expect(december2026(person.notes), full);
    });

    test('are one where the same is written twice', () {
      expect(
        people([
          ...notesOf(december, full, const {}, 'a'),
          ...notesOf(december, full, const {'D': '데이'}, 'b'),
        ]),
        [
          ['a', 'b'],
        ],
      );
    });

    test('are found where only one of them has common names', () {
      final found = people([
        ...notesOf(december, full, const {
          'D': '1',
          'E': '2',
          'N': '3',
          'O': '쉼',
          'V': '쉼',
        }, 'mine'),
        ...notesOf(
          december,
          'NNOODDDOOEEEOONNNOODDDOOEEEOONN',
          const {},
          'theirs',
        ),
      ]);
      expect(found, [
        ['mine'],
        ['theirs'],
      ]);
    });

    test('without any duty lead nowhere', () {
      expect(people([note('치과', 9), note('연차', 11)]), isEmpty);
    });
  });

  group('on the way into the roster', () {
    DutyImport import(
      List<CalendarNote> notes, {
      KnownSigns known = const KnownSigns(),
    }) => DutyImport.ofNotes(
      find(notes, known: known),
      known: known,
      types: types,
    );
    String duties(DutyImport import, ImportMonth month) => [
      for (var day = 1; day <= month.length; day++)
        import.dutyOn(month, day) ?? '.',
    ].join();

    test('known titles ask nothing', () {
      final read = import([
        ...notesOf(DateTime.utc(2026, 11), 'DDEEOONNOODDDOEEEOONNNOOVDDEOO'),
        ...notesOf(december, full, {'D': '데이'}),
      ]);
      expect(read.months.map((month) => month.month.month), [11, 12]);
      expect(duties(read, read.months.last), full);
      expect(read.questions, isEmpty);
      expect(read.months.every((month) => month.isMonthSure), isTrue);
      expect(read.choicesFor(read.months.first), [DateTime.utc(2026, 11)]);
      expect(read.openDays(read.months.last), isEmpty);
      expect(read.signs.map((sign) => sign.word), contains('데이'));
    });

    test('an unknown one is asked once and remembered', () {
      final read = import(notesOf(december, full, {'N': 'NC'}));
      final question = read.questions.single;
      expect(question.word, 'NC');
      expect(question.count, 7);
      question.settle(const SignAnswer.duty('N'));
      expect(duties(read, read.months.single), full);

      final next = import(
        notesOf(DateTime.utc(2027), 'NNOODDDOOEEEOONNNOODDDOOEEEOONN', {
          'N': 'NC',
        }),
        known: const KnownSigns().learn(read.lessons),
      );
      expect(next.questions, isEmpty);
      expect(next.signs.any((sign) => sign.isRemembered), isTrue);
      expect(next.dutyOn(next.months.single, 1), 'N');
    });

    test('days that say two things are left to the person', () {
      final read = import([...notesOf(december, full), note('E', 1)]);
      final month = read.months.single;
      expect(read.openDays(month), [1]);
      expect(read.dutyOn(month, 1), isNull);
      expect(month.titlesOn(1), ['D', 'E']);
      read.correct(month, 1, 'E');
      expect(read.openDays(month), isEmpty);
    });

    test('days left empty are days off, but not those past the end', () {
      final read = import(notesOf(december, 'DDENN..DDEE..NNN..DDD..........'));
      final month = read.months.single;
      expect(read.fillsRest(month), isTrue);
      expect(duties(read, month), 'DDENNOODDEEOONNNOODDD..........');
      expect(read.openDays(month), isEmpty);
      read.fillRest(month, fills: false);
      expect(duties(read, month), 'DDENN..DDEE..NNN..DDD..........');
    });

    test('the last days of a month that is nearly full belong to it', () {
      final read = import(notesOf(december, '..DDENN..DDEE..NNN..DDD..EENN..'));
      expect(
        duties(read, read.months.single),
        'OODDENNOODDEEOONNNOODDDOOEENNOO',
      );
    });

    test('a month with next to nothing is left out', () {
      final read = import([
        ...notesOf(december, full),
        note('D', 1, month: 1, year: 2027),
      ]);
      expect(read.months.single.month, december);
    });

    test('nothing at all brings no month', () {
      expect(import([note('치과', 9)]).months, isEmpty);
    });
  });

  group('what the roster says anyway', () {
    final roster = dutyRoster('2026-12-01', full.split('').join(' '));

    List<CalendarNote> repeating(
      List<CalendarNote> notes, {
      KnownSigns known = const KnownSigns(),
    }) => DutyNotes.dutiesAmong(notes, roster: roster, known: known).own;

    test('is what somebody keeps in the phone as well', () {
      final own = notesOf(december, full, {'D': '데이', 'E': '이브'});
      expect(repeating([...own, note('치과', 9), note('저녁', 5)]), own);
    });

    test('is not a day on which the two differ', () {
      final own = notesOf(december, full);
      final changed = note('E', 1);
      expect(repeating([changed, ...own.skip(1)]), own.skip(1));
    });

    test('is nothing of somebody else, whatever they are on', () {
      final own = notesOf(december, full, {}, 'mine');
      final theirs = notesOf(
        december,
        'EEDDDOONNNOODDDOOEEEOONNNOODDDO',
        {},
        'theirs',
      );
      expect(repeating([...own, ...theirs]), own);
      expect(repeating(theirs), isEmpty);
      // They are duties all the same.
      final walk = note('산책', 9);
      expect(
        DutyNotes.dutiesAmong([...own, ...theirs, walk], roster: roster).all,
        unorderedEquals([...own, ...theirs]),
      );
    });

    test('goes by what a title was said to stand for', () {
      final own = notesOf(december, full, {'N': 'NC'});
      expect(repeating(own), isNot(own));
      final known = const KnownSigns().learn([
        (const WrittenSign('NC'), const SignAnswer.duty('N')),
      ]);
      expect(repeating(own, known: known), own);
    });

    test('is nothing as long as there is no roster', () {
      final own = notesOf(december, full);
      final found = DutyNotes.dutiesAmong(own, roster: DutyRoster.empty);
      expect(found.own, isEmpty);
      expect(found.all, own);
    });
  });
}
