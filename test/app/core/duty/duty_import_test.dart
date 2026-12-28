import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_readings.dart';
import '../../../helpers/duty_rosters.dart';

void main() {
  final december = DateTime.utc(2026, 12);
  final november = DateTime.utc(2026, 11);
  final roster = DutyRoster.empty;

  DutyImport import(
    List<CaptureReading?> readings, {
    KnownSigns known = const KnownSigns(),
    Iterable<DutyType>? types,
  }) => DutyImport.ofCaptures(
    readings,
    known: known,
    types: types ?? roster.usable,
  );

  /// Each day's duty of [month], a dot for none.
  String duties(DutyImport import, ImportMonth month) => [
    for (var day = 1; day <= month.length; day++)
      import.dutyOn(month, day) ?? '.',
  ].join();

  const full = 'DDENNOODDEEOONNNOODDDOEEVOONNOO';

  test('takes the duties the marks stand for', () {
    final read = import([readingOf(december, full)]);
    final month = read.months.single;
    expect(duties(read, month), full);
    expect(read.questions, isEmpty);
    expect(read.recognized.first.typeId, 'O');
    expect(read.recognized.first.count, 11);
    expect(read.openDays(month), isEmpty);
    expect(read.dutiesFor(roster), hasLength(31));
    expect(read.dutiesFor(roster)[DateTime.utc(2026, 12, 4)], 'N');
  });

  group('a mark nobody knows', () {
    test('is asked once for all months and then stands for the answer', () {
      final read = import([
        readingOf(december, full.replaceAll('N', 'x')),
        readingOf(
          november,
          'DDEEOOxxOODDDOEEEOOxxxOOVDDEOO',
          hinted: {'x': 'N'},
        ),
      ]);
      final question = read.questions.single;
      expect(question.count, 12);
      expect(question.hint, 'N');
      expect(read.isAnswered, isFalse);
      expect(read.dutyOn(read.months.last, 4), isNull);

      read.answer(question, const SignAnswer.duty('N'));
      expect(read.isAnswered, isTrue);
      expect(duties(read, read.months.last), full);
      expect(read.questions, [question], reason: 'it can still be changed');
    });

    test('on a single day is looked at with that day', () {
      final read = import([readingOf(december, full.replaceAll('V', 'x'))]);
      final month = read.months.single;
      expect(read.questions, isEmpty);
      expect(read.openDays(month), [25]);
      read.correct(month, 25, 'V');
      expect(read.openDays(month), isEmpty);
      expect(read.dutyOn(month, 25), 'V');
      // Whoever said what that day is has explained the mark.
      final known = const KnownSigns().learn(read.lessons);
      final next = import([
        readingOf(november, 'DDEEOONNOODDDOEEEOONNNOOxxxEOO'),
      ], known: known);
      expect(next.questions, isEmpty);
      expect(next.dutyOn(next.months.single, 25), 'V');
    });

    test('may stand for no duty', () {
      final read = import([
        readingOf(december, full.replaceAll('V', 'x').replaceRange(0, 1, 'x')),
      ]);
      final month = read.months.single;
      read.answer(read.questions.single, const SignAnswer.none());
      expect(read.dutyOn(month, 1), isNull);
      expect(read.openDays(month), [
        1,
        25,
      ], reason: 'the month is full otherwise');
      expect(read.dutiesFor(roster), hasLength(29));
    });
  });

  test('a mark explained before is not asked again', () {
    final known = const KnownSigns().learn([
      (DrawnSign(lookOf('x')), const SignAnswer.duty('N')),
      (DrawnSign(lookOf('y')), const SignAnswer.duty('gone1234')),
      (DrawnSign(lookOf('D')), const SignAnswer.duty('E')),
    ]);
    final read = import([
      readingOf(december, full.replaceAll('N', 'x').replaceAll('E', 'y')),
    ], known: known);
    // One whose duty was deleted since has to be.
    expect(read.questions.single.count, 5);
    expect(read.dutyOn(read.months.single, 4), 'N');
    // What somebody said goes before what it looks like.
    expect(read.dutyOn(read.months.single, 1), 'E');
    final night = read.recognized.firstWhere((sign) => sign.typeId == 'N');
    expect(night.isRemembered, isTrue);
    read.answer(night, const SignAnswer.duty('O'));
    expect(night.isRemembered, isFalse);
    expect(read.dutyOn(read.months.single, 4), 'O');
  });

  group('two pictures of a month', () {
    test('that both name it: the one that shows more is taken', () {
      final read = import([
        readingOf(december, 'DDENNOO........................'),
        readingOf(december, full),
        null,
      ]);
      expect(read.months, hasLength(1));
      expect(read.months.single.picture, 1);
      expect(read.doubles, 1);
      expect(read.unreadable, 1);
    });

    test('where one does not name it: that is another month', () {
      final earlier = DateTime.utc(2020, 12);
      for (final isFirst in [true, false]) {
        final guessed = readingOf(
          december,
          full,
          isNamed: false,
          others: [earlier],
        );
        final named = readingOf(december, full);
        final read = import(isFirst ? [guessed, named] : [named, guessed]);
        expect(read.doubles, 0);
        expect(read.months.map((month) => month.month), [earlier, december]);
        expect(read.months.last.reading, named);
      }
    });

    test('where none else looks the same: the one that names it stays', () {
      final guessed = readingOf(december, full, isNamed: false);
      final named = readingOf(december, full);
      for (final readings in [
        [guessed, named],
        [named, guessed],
      ]) {
        final read = import(readings);
        expect(read.doubles, 1);
        expect(read.months.single.reading, named);
      }
    });
  });

  group('which month it is', () {
    final earlier = DateTime.utc(2020, 12);
    CaptureReading guess(String letters) =>
        readingOf(december, letters, isNamed: false, others: [earlier]);

    test('is sure where the picture says so, or where it can be no other', () {
      final read = import([
        readingOf(december, full, others: [earlier]),
        readingOf(november, 'DDEEOONNOODDDOEEEOONNNOOVDDEOO', isNamed: false),
      ]);
      expect(read.months.every((month) => month.isMonthSure), isTrue);
    });

    test('has to be chosen otherwise', () {
      final read = import([guess(full)]);
      final month = read.months.single;
      expect(month.month, december, reason: 'the likeliest');
      expect(month.isMonthSure, isFalse);
      expect(read.choicesFor(month), [december, earlier]);
      read.move(month, december);
      expect(month.isMonthSure, isTrue);
    });

    test('trades places with another that was only guessed', () {
      final read = import([guess(full), guess(full.replaceAll('D', 'E'))]);
      final month = read.months.last;
      expect(month.month, december);
      expect(read.choicesFor(month), [december, earlier]);
      read.move(month, earlier);
      expect(read.months.first, month);
      expect(read.months.last.month, december);
      expect(read.months.last.isMonthSure, isFalse);
      expect(read.choicesFor(month), [earlier, december]);
      expect(read.dutiesFor(roster)[DateTime.utc(2020, 12, 1)], 'D');
      expect(read.dutiesFor(roster)[DateTime.utc(2026, 12, 1)], 'E');
    });

    test('is none that another picture is sure to show', () {
      final read = import([readingOf(december, full), guess(full)]);
      final month = read.months.first;
      expect(month.month, earlier);
      expect(read.choicesFor(month), [earlier]);
    });
  });

  test('leaves out pictures without any mark, and says how many', () {
    final read = import([
      readingOf(november, '..............................'),
      readingOf(december, full),
    ]);
    expect(read.months.single.month, december);
    expect(read.blanks, 1);
    expect(read.unreadable, 0);
  });

  group('days without a mark', () {
    const bare = 'DDENN..DDEE..NNN..DDD.EE...NN..';

    test('are days off where many are and nothing stands for one', () {
      final read = import([readingOf(december, bare)]);
      final month = read.months.single;
      expect(read.bareDays(month), hasLength(12));
      expect(read.canFillRest(month), isTrue);
      expect(read.fillsRest(month), isTrue);
      expect(duties(read, month), bare.replaceAll('.', 'O'));
      expect(read.openDays(month), isEmpty);

      read.fillRest(month, fills: false);
      expect(duties(read, month), bare);
      expect(
        read.openDays(month),
        isEmpty,
        reason: 'they are meant to be empty',
      );
    });

    test('stay empty where something stands for a day off', () {
      final read = import([readingOf(december, bare.replaceRange(5, 7, 'OO'))]);
      final month = read.months.single;
      expect(read.fillsRest(month), isFalse);
      expect(read.canFillRest(month), isTrue);
      read.fillRest(month, fills: true);
      expect(read.dutyOn(month, 12), 'O');
    });

    test('stay empty where hardly anything was read', () {
      final read = import([
        readingOf(december, 'DDENN..........................'),
      ]);
      expect(read.fillsRest(read.months.single), isFalse);
      expect(read.openDays(read.months.single), isEmpty);
    });

    test('are looked at where only a few are left', () {
      final read = import([readingOf(december, full.replaceRange(5, 7, '..'))]);
      final month = read.months.single;
      expect(read.canFillRest(month), isFalse);
      expect(read.openDays(month), [6, 7]);
      read
        ..correct(month, 6, 'O')
        ..correct(month, 7, null);
      expect(read.openDays(month), isEmpty);
      expect(read.dutyOn(month, 7), isNull);
    });

    test('count as such with a mark that is no duty on them', () {
      final read = import([readingOf(december, bare.replaceRange(5, 7, 'xx'))]);
      final month = read.months.single;
      // As long as it may stand for a day off, nothing is filled.
      expect(read.fillsRest(month), isFalse);
      read.answer(read.questions.single, const SignAnswer.none());
      expect(read.fillsRest(month), isTrue);
      expect(read.dutyOn(month, 6), 'O');
    });

    test('have nothing to become where no duty is a day off', () {
      final read = import([
        readingOf(december, bare),
      ], types: roster.usable.where((type) => type.kind != DutyKind.off));
      expect(read.canFillRest(read.months.single), isFalse);
      expect(read.fillsRest(read.months.single), isFalse);
    });
  });

  test('asks to look at what was hard to read', () {
    final read = import([
      readingOf(december, full, unsure: {3, 18}),
    ]);
    final month = read.months.single;
    expect(read.openDays(month), [3, 18]);
    expect(read.guessOn(month, 3), 'E');
    expect(read.dutyOn(month, 3), isNull, reason: 'nobody looked at it');
    expect(read.dutiesFor(roster), hasLength(29));
    read.correct(month, 3, 'E');
    expect(read.openDays(month), [18]);
    expect(read.dutiesFor(roster), hasLength(30));
  });

  test('does not ask for days the roster knows already', () {
    final read = import([
      // Hard to read on 1, 2 and 3, and nothing on 6 and 7.
      readingOf(december, full.replaceRange(5, 7, '..'), unsure: {1, 2, 3}),
    ]);
    final month = read.months.single;
    expect(read.openDays(month), [1, 2, 3, 6, 7]);
    final own = dutyRoster('2026-12-01', 'D E - - - O -');
    // The same on 1, another on 2, and what 6 is it knows better.
    expect(read.openDays(month, roster: own), [2, 3, 7]);
    month.keepsRoster = true;
    expect(read.openDays(month, roster: own), [3, 7]);
  });

  test('asks for days it cannot read where the roster is out of date', () {
    // Nothing known on 1, a mark of its own on 25, and nothing on 6.
    final read = import([
      readingOf(
        december,
        full
            .replaceRange(0, 1, '?')
            .replaceRange(5, 6, '.')
            .replaceAll('V', 'x'),
        unsure: {1},
      ),
    ]);
    final month = read.months.single;
    final same = dutyRoster('2026-12-01', full.split('').join(' '));
    expect(read.openDays(month, roster: same), isEmpty);

    // Another duty on the 2nd: who knows what else is no longer so.
    final other = dutyRoster(
      '2026-12-01',
      full.replaceRange(1, 2, 'E').split('').join(' '),
    );
    expect(read.openDays(month, roster: other), [1, 6, 25]);
    month.keepsRoster = true;
    expect(read.openDays(month, roster: other), isEmpty);
  });

  group('next to the roster', () {
    final own = dutyRoster('2026-12-01', 'D D E O O O O');

    test('tells what would change and what would be new', () {
      final read = import([readingOf(december, full)]);
      final month = read.months.single;
      final difference = read.differenceFrom(own, month);
      expect(difference.known, 7);
      expect(difference.changed, [4, 5]);
      expect(difference.added, hasLength(24));
      expect(read.dutiesFor(own), hasLength(26));

      month.keepsRoster = true;
      final kept = read.dutiesFor(own);
      expect(kept, hasLength(24));
      expect(kept.containsKey(DateTime.utc(2026, 12, 4)), isFalse);
    });

    test('never takes away what is there', () {
      final read = import([
        readingOf(december, '...NNOODDEEOONNNOODDDOEEVOONNOO'),
      ]);
      expect(
        read.dutiesFor(own).keys,
        isNot(contains(DateTime.utc(2026, 12, 1))),
      );
    });

    test('leaves out a month that is the same already', () {
      final read = import([
        readingOf(december, full),
        readingOf(november, 'DDEEOONNOODDDOEEEOONNNOOVDDEOO'),
      ]);
      final same = dutyRoster('2026-12-01', full.split('').join(' '));
      expect(read.monthsFor(same).single.month, november);
      expect(read.dutiesFor(same), hasLength(30));
    });
  });

  test("the ward's own duties go before the ones everybody has", () {
    const mid = DutyType(
      id: 'abcd1234',
      name: '미드',
      letter: 'M',
      kind: DutyKind.day,
    );
    const day = DutyType(
      id: 'efgh5678',
      name: '데이',
      letter: 'D7',
      kind: DutyKind.day,
    );
    const charge = DutyType(
      id: 'ijkl9012',
      name: '차지',
      letter: 'C',
      kind: DutyKind.day,
    );
    final meanings = meaningsOf([...roster.usable, mid, day, charge]);
    String? idOf(CaptureDuty duty) =>
        meanings.firstWhere((meaning) => meaning.duty == duty).typeId;
    expect(idOf(CaptureDuty.mid), 'abcd1234');
    expect(idOf(CaptureDuty.day), 'efgh5678');
    expect(idOf(CaptureDuty.evening), 'E');
    expect(idOf(CaptureDuty.onDuty), isNull);
    final own = meanings.firstWhere((meaning) => meaning.typeId == 'ijkl9012');
    expect(own.words, {'C', '차지'});
    expect(own.duty, isNull);
  });
}
