// Whole photos are drawn and read, which takes a slow machine a while.
@Timeout.factor(4)
library;

import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/ward_draft.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/drawn_calendar.dart';
import '../../../helpers/drawn_roster.dart';
import '../../../helpers/read_names.dart';

const _names = [
  '강예린', '박서윤', '서은수', '정하람', '윤서아', '문지호', //
  '배나은', '신유진', '오채원', '임도연', '한소율', '조은비',
];
final _today = DateTime.utc(2026, 12, 28);
final _january = DateTime.utc(2027);

/// Everybody's month, in letters that need no telling.
final _rows = ward(31, cycle: 'DDEENNOODDEOONNOODDDEEOOVO');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(DrawnCalendar.loadFont);

  final service = CaptureService(fonts: [FontFamily.pretendard]);
  final types = [...DutyType.builtIn];
  final byId = {for (final type in types) type.id: type};

  Future<WardTable> read(DrawnRoster roster) async => (await service.readTable(
    await roster.toPng(),
    meanings: CaptureMeaning.usual,
    now: _today,
  ))!;

  WardDraft draftOf(
    WardTable table, {
    List<String?> names = _names,
    Set<String> blurred = const {},
    KnownSigns known = const KnownSigns(),
    DateTime? asked,
    DateTime? today,
  }) => WardDraft(
    table,
    read: namesOf(table, names, blurred: blurred),
    known: known,
    types: types,
    asked: asked ?? _january,
    today: today ?? _today,
  );

  late final WardTable titled;
  setUpAll(() async {
    titled = await read(DrawnRoster(2027, 1, _rows, title: '2027년 1월 근무표'));
  });

  /// The duties of [row] as letters, a dot for none.
  String dutiesOf(WardDraft draft, int row) => [
    for (var day = 1; day <= draft.length; day++)
      draft.dutyAt((row: row, day: day)) ?? '.',
  ].join();

  test('is the month of everybody', () {
    final draft = draftOf(titled);
    expect(draft.month, _january);
    expect(draft.people, hasLength(12));
    expect(draft.questions, isEmpty);
    expect(draft.open, isEmpty);
    expect(draft.hiddenDays, isEmpty);
    for (final (row, duties) in _rows.indexed) {
      expect(dutiesOf(draft, row), duties, reason: _names[row]);
    }

    final sheet = draft.toSheet(byId);
    expect(sheet.month, _january);
    expect([for (final row in sheet.rows) row.name], _names);
    expect(sheet.rows[3].duties, _rows[3].split(''));
    expect(
      {for (final type in sheet.types) type.id},
      {'D', 'E', 'N', 'O', 'V'},
    );
  });

  test('knows where a name is written', () {
    final draft = draftOf(titled);
    expect(draft.wereNamesRead, isTrue);
    final box = draft.nameBoxOf(3);
    final row = titled.rows[3].box;
    expect((box.top, box.bottom), (row.top, row.bottom));
    expect(box.left, greaterThanOrEqualTo(0));
    expect(box.right, lessThanOrEqualTo(titled.namesWidth));

    // All that is beside the days, where nothing could be read.
    final blind = WardDraft(
      titled,
      read: TableNames.none,
      known: const KnownSigns(),
      types: types,
      asked: _january,
      today: _today,
    );
    expect(blind.wereNamesRead, isFalse);
    expect(blind.people, isEmpty);
    expect(blind.signs, isEmpty);
    expect(blind.nameBoxOf(3).left, 0);
    expect(blind.nameBoxOf(3).right, titled.namesWidth);
  });

  test('leaves a row out that is nobody\'s', () {
    final draft = draftOf(titled, names: [..._names.take(11), null]);
    final all = draftOf(titled).signs.fold(0, (sum, sign) => sum + sign.count);
    expect(draft.people, hasLength(11));
    expect(draft.toSheet(byId).rows, hasLength(11));
    int counted() => draft.signs.fold(0, (sum, sign) => sum + sign.count);
    expect(counted(), all - 31);

    // Somebody writes the name in.
    draft.rename(11, ' 조은비 ');
    expect(draft.nameOf(11), '조은비');
    expect(counted(), all);
    draft.rename(0, '');
    expect(counted(), all - 31);
    expect(draft.toSheet(byId).rows.first.name, '박서윤');
  });

  test('says which names two people have, and which are hard to read', () {
    final draft = draftOf(titled, blurred: {'서은수'});
    expect(draft.areNamesClear, isTrue);
    expect(draft.isDoubtful(2), isTrue);
    draft.confirm(2);
    expect(draft.isDoubtful(2), isFalse);

    draft.rename(5, '강 예린');
    expect(draft.areNamesClear, isFalse);
    expect([draft.isDouble(0), draft.isDouble(5)], [true, true]);
    expect(draft.isDouble(1), isFalse);
    draft
      ..rename(0, '강예린A')
      ..rename(5, '강예린B');
    expect(draft.areNamesClear, isTrue);
    expect(draft.has('강예린a'), isTrue);
    expect(draft.has('강예린'), isFalse);

    // Rows without a name are not the same person.
    draft
      ..rename(6, '')
      ..rename(7, '');
    expect(draft.areNamesClear, isTrue);
  });

  test('asks about signs nobody knows, once for all who have them', () async {
    final table = await read(
      DrawnRoster(
        2027,
        1,
        _rows,
        title: '2027년 1월',
        words: {...DrawnCalendar.letters, 'E': '중'},
      ),
    );
    final draft = draftOf(table);
    final question = draft.questions.single;
    expect(draft.isAnswered, isFalse);
    expect(question.answer, isNull);
    final cell = question.sample;
    expect(_rows[cell.row][cell.day - 1], 'E');
    expect(draft.doubtAt(cell), CellDoubt.unknown);
    expect(draft.dutyAt(cell), isNull);

    question.settle(const SignAnswer.duty('E'));
    expect(draft.isAnswered, isTrue);
    expect(draft.open, isEmpty);
    expect(dutiesOf(draft, 4), _rows[4]);

    // The next month asks nothing.
    final known = const KnownSigns().learn(draft.lessons);
    expect(draftOf(table, known: known).questions, isEmpty);
  });

  test('opens a cell with a sign that is nowhere else', () async {
    final rows = [..._rows];
    rows[2] = rows[2].replaceRange(9, 10, 'S');
    final table = await read(
      DrawnRoster(
        2027,
        1,
        rows,
        title: '2027년 1월',
        words: {...DrawnCalendar.letters, 'S': '당'},
      ),
    );
    final draft = draftOf(table);
    expect(draft.questions, isEmpty);
    expect(draft.open, [(row: 2, day: 10)]);
    expect(draft.toSheet(byId).rows[2].duties[9], isNull);

    draft.correct((row: 2, day: 10), 'N');
    expect(draft.open, isEmpty);
    expect(draft.toSheet(byId).rows[2].duties[9], 'N');
    expect([
      for (final (_, answer) in draft.lessons) answer.typeId,
    ], contains('N'));
  });

  test('opens the few empty cells of a full row', () async {
    final rows = [..._rows];
    rows[1] = rows[1].replaceRange(4, 6, '..');
    final table = await read(DrawnRoster(2027, 1, rows, title: '2027년 1월'));
    final draft = draftOf(table);
    expect(draft.canFillRest, isFalse);
    expect(draft.open, [(row: 1, day: 5), (row: 1, day: 6)]);
    expect(draft.doubtAt((row: 1, day: 5)), CellDoubt.bare);

    // One may stay empty, which is an answer as well.
    draft.correct((row: 1, day: 5), null);
    expect(draft.open, [(row: 1, day: 6)]);
    expect(draft.isCorrected((row: 1, day: 5)), isTrue);
  });

  test('fills days off a ward does not write', () async {
    final table = await read(
      DrawnRoster(2027, 1, [
        for (final row in _rows) row.replaceAll('O', '.'),
      ], title: '2027년 1월'),
    );
    final draft = draftOf(table);
    expect(draft.fillsRest, isTrue);
    expect(draft.open, isEmpty);
    expect(dutiesOf(draft, 7), _rows[7]);

    final before = draft.bareCells;
    draft.fillRest(fills: false);
    expect(draft.bareCells, before);
    expect(dutiesOf(draft, 7), _rows[7].replaceAll('O', '.'));
    // So many are no oversight.
    expect(draft.open, isEmpty);
  });

  test(
    'does not take empty days for days off where those are written',
    () async {
      final rows = [..._rows];
      // Somebody new begins in the middle of the month.
      rows[3] = '${'.' * 14}${rows[3].substring(14)}';
      final table = await read(DrawnRoster(2027, 1, rows, title: '2027년 1월'));
      final draft = draftOf(table);
      expect(draft.canFillRest, isTrue);
      expect(draft.fillsRest, isFalse);
      expect(draft.open, isEmpty);
      expect(dutiesOf(draft, 3), rows[3]);
    },
  );

  test('opens a cell that is struck out', () async {
    final table = await read(
      DrawnRoster(2027, 1, _rows, title: '2027년 1월', struck: const {(2, 9)}),
    );
    final draft = draftOf(table);
    expect(draft.open, contains((row: 2, day: 9)));
    expect(draft.doubtAt((row: 2, day: 9)), CellDoubt.unclear);
    expect(draft.dutyAt((row: 2, day: 9)), isNull);
  });

  test('keeps what is on a photo where it belongs in the month', () async {
    final table = await read(
      DrawnRoster(
        2027,
        1,
        _rows,
        look: RosterLook.capture,
        seen: (from: 7.0, to: 22.0),
      ),
    );
    final draft = draftOf(table, names: const []);
    expect(draft.month, _january);
    expect(draft.hiddenDays, [
      for (var day = 1; day <= 31; day++)
        if (day < 7 || day > 21) day,
    ]);
    for (final (row, duties) in _rows.indexed) {
      // Nobody's name is on it, so they are known by their first duties.
      expect(draft.nameBoxOf(row).width, greaterThan(table.dayWidth * 3));
      draft.rename(row, _names[row]);
      expect(
        dutiesOf(draft, row),
        '${'.' * 6}${duties.substring(6, 21)}${'.' * 10}',
        reason: _names[row],
      );
    }
    expect(draft.open, isEmpty);
  });

  test('opens no cell that is beyond the edge in some rows alone', () async {
    final table = await read(
      DrawnRoster(2027, 1, _rows, seen: (from: 4.2, to: 24.0)),
    );
    final draft = draftOf(table);
    final cells = [
      for (final row in draft.people)
        for (final day in table.days)
          if (!draft.isShown((row: row, day: day))) (row: row, day: day),
    ];
    expect(cells, isNotEmpty);
    expect(draft.cutCells, cells.length);
    for (final cell in cells) {
      expect(draft.dutyAt(cell), isNull);
      expect(draft.doubtAt(cell), isNull);
    }
  });

  group('the month', () {
    test('is the one that is written, whatever was asked for', () {
      final draft = draftOf(titled, asked: DateTime.utc(2026, 12));
      expect(draft.month, _january);
    });

    test('is the one asked for where that may be', () async {
      final table = await read(DrawnRoster(2027, 1, _rows));
      expect(draftOf(table).month, _january);
      // May 2026 has 31 days from a Friday on as well.
      final may = DateTime.utc(2026, 5);
      expect(draftOf(table, asked: may).month, may);
      // December 2026 does not begin on one.
      final draft = draftOf(table, asked: DateTime.utc(2026, 12));
      expect(draft.month, isNull);
      expect(draft.months.first, _january);
      expect(draft.months.length, greaterThan(1));
    });

    test('is no other that begins on the same day', () {
      // January 2027 is too far from there, and May 2026 is not: but the one
      // is written on the photo.
      final today = DateTime.utc(2025, 8, 3);
      expect(titled.months, contains(DateTime.utc(2026, 5)));
      expect(WardDraft.isInReach(DateTime.utc(2026, 5), today), isTrue);
      final draft = draftOf(titled, today: today);
      expect(draft.isTooFar, isTrue);
      expect(draft.month, isNull);
    });

    test('is none a year from now', () {
      final draft = draftOf(titled, today: DateTime.utc(2028, 2, 3));
      expect(draft.isTooFar, isTrue);
      expect(draft.months, isEmpty);
      expect(draftOf(titled).isTooFar, isFalse);
      expect(WardDraft.isInReach(_january, DateTime.utc(2028, 1, 31)), isTrue);
      expect(
        WardDraft.isInReach(_january, DateTime.utc(2025, 12, 31)),
        isFalse,
      );
    });
  });
}
