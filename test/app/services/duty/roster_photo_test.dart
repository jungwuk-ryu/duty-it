// Whole photos are drawn and read, which takes a slow machine a while.
@Timeout.factor(4)
library;

import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/drawn_calendar.dart';
import '../../../helpers/drawn_roster.dart';
import '../../../helpers/drawn_tiles.dart';

Matcher _beginsOn(int weekday) =>
    predicate<DateTime>((first) => first.weekday == weekday);

Uint8List _pixels(List<int> values) => Uint8List.fromList([
  for (final value in values) ...[value, 0, 0, 255],
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(DrawnCalendar.loadFont);

  final service = CaptureService(fonts: [FontFamily.pretendard]);
  final now = DateTime.utc(2026, 12, 28);

  Future<WardTable?> read(DrawnRoster roster) async => service.readTable(
    await roster.toPng(),
    meanings: CaptureMeaning.usual,
    now: now,
  );

  /// The duty each day of a reading stands for, a dot for none.
  String asRead(CaptureReading reading) => [
    for (final day in reading.days)
      day.mark == null
          ? '.'
          : reading.guesses[day.mark!]?.meaning.typeId ?? '?',
  ].join();

  /// The days of a reading somebody has to look at.
  List<int> unsureIn(CaptureReading reading) => [
    for (final day in reading.days)
      if (day.isUnsure) day.cell.day,
  ];

  for (final look in RosterLook.values) {
    test('reads the row of everyone on a ${look.name}', () async {
      final rows = ward(31);
      final table = await read(
        DrawnRoster(2027, 1, rows, look: look, title: '2027년 1월 근무표'),
      );
      expect(table, isNotNull);
      expect(table!.rows, hasLength(12));
      expect(table.months.first, DateTime.utc(2027));
      expect(table.isMonthWritten, isTrue);
      expect((table.length, table.shown), (31, 31));
      for (final (index, row) in table.rows.indexed) {
        final (:reading, picture: _) = table.monthOf(row);
        expect(asRead(reading), rows[index], reason: 'row $index');
        expect(unsureIn(reading), isEmpty, reason: 'row $index');
        expect(
          table.previewOf(row).map((day) => day.meaning?.typeId).join(),
          rows[index],
        );
      }
    });
  }

  test('reads a roster that has its duties on tiles', () async {
    // 31 days from a Wednesday: July 2026.
    final rows = ward(31, cycle: 'DDEENNXXDDEOONNXXDDDEEOOEO');
    // The last one was sent through a chat, which makes pictures smaller.
    for (final width in [2000.0, 1500.0, 1080.0]) {
      final table = await service.readTable(
        await DrawnTiles(2026, 7, rows, width: width).toPng(),
        meanings: CaptureMeaning.usual,
        now: now,
      );
      expect(table, isNotNull, reason: '$width wide');
      expect((table!.length, table.shown), (31, 31));
      expect(table.months, contains(DateTime.utc(2026, 7)));
      // The sums under the dates are nobody's row.
      expect(table.rows, hasLength(rows.length));
      expect(table.namesWidth, greaterThan(table.dayWidth * 1.5));
      for (final (index, row) in table.rows.indexed) {
        final (:reading, picture: _) = table.monthOf(row);
        expect(
          asRead(reading),
          rows[index].replaceAll('X', 'O'),
          reason: '$width wide, row $index',
        );
        expect(unsureIn(reading), isEmpty, reason: '$width wide, row $index');
      }
    }
  });

  test('reads the Korean words for the duties', () async {
    final rows = ward(30);
    final table = await read(
      DrawnRoster(
        2026,
        11,
        rows,
        words: DrawnCalendar.syllables,
        title: '11월 근무표',
      ),
    );
    expect(table!.months.first, DateTime.utc(2026, 11));
    for (final (index, row) in table.rows.indexed) {
      expect(asRead(table.monthOf(row).reading), rows[index]);
    }
  });

  test('takes a photo from any side', () async {
    final rows = ward(31);
    for (final quarters in [1, 2, 3]) {
      final table = await read(DrawnRoster(2027, 1, rows, quarters: quarters));
      expect(table, isNotNull, reason: '$quarters quarters');
      expect(
        [for (final row in table!.rows) asRead(table.monthOf(row).reading)],
        rows,
        reason: '$quarters quarters',
      );
    }
  });

  test('asks which month it is unless the photo says so', () async {
    final untitled = await read(DrawnRoster(2027, 1, ward(31)));
    // The 1st is a Friday, so the days of the week tell which it may be.
    expect(untitled!.months.first, DateTime.utc(2027));
    expect(untitled.isMonthWritten, isFalse);
    expect(untitled.months, everyElement(_beginsOn(DateTime.friday)));

    // Those cannot be right both.
    final wrong = await read(
      DrawnRoster(2027, 1, ward(31), title: '2026년 3월 근무표'),
    );
    expect(wrong!.isMonthWritten, isFalse);
  });

  test('reads a roster with nothing but numbers over the days', () async {
    final rows = ward(30);
    final table = await read(
      DrawnRoster(2026, 11, rows, hasWeekdays: false, title: '2026년 11월'),
    );
    expect(table!.length, 30);
    expect(asRead(table.monthOf(table.rows.first).reading), rows.first);
  });

  test('asks about a day that is struck out', () async {
    final rows = ward(31);
    final table = await read(
      DrawnRoster(2027, 1, rows, title: '2027년 1월', struck: const {(2, 9)}),
    );
    final (:reading, picture: _) = table!.monthOf(table.rows[2]);
    expect(unsureIn(reading), contains(9));
    expect(unsureIn(reading).length, lessThan(3));
    // It is not called empty, but not taken for anything either.
    expect(table.previewOf(table.rows[2])[8], (isWritten: true, meaning: null));
    expect(unsureIn(table.monthOf(table.rows[3]).reading), isEmpty);
  });

  test('leaves empty days empty, and a row without anybody out', () async {
    final rows = [
      for (final (index, duties) in ward(31).indexed)
        index == 5 ? '.' * 31 : duties.replaceAll('O', '.'),
    ];
    final table = await read(DrawnRoster(2027, 1, rows, title: '2027년 1월'));
    expect(table!.rows, hasLength(11));
    expect(asRead(table.monthOf(table.rows[5]).reading), rows[6]);
  });

  test('cuts one row out, laid out in weeks', () async {
    final table = await read(DrawnRoster(2027, 1, ward(31)));
    final (:reading, :picture) = table!.monthOf(table.rows[4]);
    expect(picture.width, CaptureImage.captureWidth);
    // From a Friday on, 31 days take six weeks.
    final area = reading.area;
    expect(area.height, picture.height);
    final [first, second, third, ...] = reading.days;
    expect(first.cell.box.left / area.width, closeTo(5 / 7, .01));
    expect(second.cell.box.top, first.cell.box.top);
    expect(third.cell.box.left, 0);
    expect(reading.days.last.cell.box.bottom, picture.height);
    for (final day in reading.days) {
      expect(day.box!.left, greaterThanOrEqualTo(day.cell.box.left));
      expect(day.box!.bottom, lessThanOrEqualTo(day.cell.box.bottom));
    }

    final image = await service.show(picture);
    expect((image.width, image.height), (picture.width, picture.height));
    image.dispose();
  });

  test('hands out what everybody has, and where', () async {
    final rows = ward(31);
    final table = (await read(DrawnRoster(2027, 1, rows)))!;
    for (final (index, row) in table.rows.indexed) {
      final entries = table.entriesOf(row);
      expect(
        [
          for (final entry in entries)
            table.signs[entry!.sign].guess?.meaning.typeId,
        ].join(),
        rows[index],
      );
      expect(entries.where((entry) => entry!.isUnsure), isEmpty);
    }

    final cell = table.cellOf(table.rows[3], 31);
    expect(cell.right, table.picture.width);
    expect(cell.width, closeTo(table.dayWidth, 1));
    expect(
      (cell.top, cell.bottom),
      (table.rows[3].box.top, table.rows[3].box.bottom),
    );
    expect(table.names!.width, table.namesWidth);
    expect(table.names!.height, table.picture.height);
  });

  test('keeps what is left of names the edge of the photo cuts off', () async {
    final table = (await read(
      DrawnRoster(
        2027,
        1,
        ward(31),
        look: RosterLook.capture,
        hasNumbers: true,
        beyond: 1.4,
      ),
    ))!;
    // Three days wide are the numbers, and before them the rest of the names.
    expect(table.namesWidth / table.dayWidth, closeTo(4.6, .7));
    expect(table.rows, hasLength(12));
  });

  group('on a photo that cuts off some of the month', () {
    /// What [table] read in each row, a cross for a day it does not show.
    List<String> rowsOf(WardTable table) => [
      for (final row in table.rows)
        [
          for (final (index, entry) in table.entriesOf(row).indexed)
            if (!table.shows(row, table.firstDay + index))
              'x'
            else if (entry == null)
              '.'
            else if (entry.isUnsure)
              '?'
            else
              table.signs[entry.sign].guess?.meaning.typeId ?? '?',
        ].join(),
    ];

    for (final look in RosterLook.values) {
      test('reads the days that are left on a ${look.name}', () async {
        final rows = ward(31);
        for (final seen in [(from: 7.3, to: 22.0), (from: 4.1, to: 31.8)]) {
          final table = (await read(
            DrawnRoster(2027, 1, rows, look: look, seen: seen),
          ))!;
          expect(table.firstDay, closeTo(seen.from, 1), reason: '$seen');
          expect(table.days.last, closeTo(seen.to - 1, 1), reason: '$seen');
          // Neither the names are there nor the end of the month.
          expect(table.names, isNull);
          expect(table.months, contains(DateTime.utc(2027)));
          expect(table.months, everyElement(_beginsOn(DateTime.friday)));
          for (final (index, read) in rowsOf(table).indexed) {
            final all = rows[index].substring(
              table.firstDay - 1,
              table.days.last,
            );
            for (var i = 0; i < all.length; i++) {
              expect(
                read[i],
                anyOf(all[i], 'x'),
                reason: '$seen, row $index, day ${table.firstDay + i}',
              );
            }
            expect(
              'x'.allMatches(read).length,
              lessThan(3),
              reason: '$seen, row $index',
            );
          }
        }
      });
    }

    test('keeps the names where it is the end that is missing', () async {
      final rows = ward(31);
      final table = (await read(
        DrawnRoster(
          2027,
          1,
          rows,
          look: RosterLook.capture,
          title: '2027년 1월 근무표',
          seen: (from: -3.0, to: 21.0),
        ),
      ))!;
      expect((table.firstDay, table.days.last), (1, 20));
      expect(table.names, isNotNull);
      expect(table.length, 31);
      expect(rowsOf(table), [for (final row in rows) row.substring(0, 20)]);
    });

    test('lays the row out where its days belong', () async {
      final rows = ward(31);
      final table = (await read(
        DrawnRoster(
          2027,
          1,
          rows,
          look: RosterLook.capture,
          seen: (from: 7.0, to: 22.0),
        ),
      ))!;
      final (:reading, picture: _) = table.monthOf(table.rows[3]);
      expect(
        [
          for (final day in reading.days)
            if (day.isHidden) day.cell.day,
        ],
        [
          for (var day = 1; day <= 31; day++)
            if (day < 7 || day > 21) day,
        ],
      );
      expect(asRead(reading).substring(6, 21), rows[3].substring(6, 21));
      expect(unsureIn(reading), isEmpty);
      for (final mark in reading.marks) {
        expect(mark.days, everyElement(inInclusiveRange(7, 21)));
      }
      final box = table.cellOf(table.rows[3], 7);
      expect(box.left, table.namesWidth);
    });

    test('leaves the month open, whatever its length', () async {
      // The 1st of February 2026 was a Sunday, and so was that of March.
      final table = (await read(
        DrawnRoster(
          2026,
          2,
          ward(28),
          look: RosterLook.capture,
          seen: (from: 7.0, to: 22.0),
        ),
      ))!;
      expect(table.isMonthWritten, isFalse);
      expect(
        table.months,
        containsAll([DateTime.utc(2026, 2), DateTime.utc(2026, 3)]),
      );
      expect(table.length, 31);
    });
  });

  test('reads the rows of a second team under its own dates', () async {
    final rows = ward(31);
    final table = (await read(
      DrawnRoster(2027, 1, rows, title: '2027년 1월', teams: 2),
    ))!;
    expect([
      for (final row in table.rows) asRead(table.monthOf(row).reading),
    ], rows);
  });

  test('knows days off in small letters, a slash or another colour', () async {
    final rows = ward(31);
    for (final off in ['off', '/']) {
      final reds = {
        for (var row = 0; row < rows.length; row += 3)
          (row, rows[row].indexOf('O') + 1),
      };
      final table = (await read(
        DrawnRoster(
          2027,
          1,
          rows,
          words: {...DrawnCalendar.letters, 'O': off},
          title: '2027년 1월',
          reds: reds,
        ),
      ))!;
      for (final (index, row) in table.rows.indexed) {
        final (:reading, picture: _) = table.monthOf(row);
        expect(asRead(reading), rows[index], reason: '$off, row $index');
        expect(unsureIn(reading), isEmpty, reason: '$off, row $index');
      }
    }
  });

  test('takes what a screen looks like on a photo for nothing', () async {
    final rows = [for (final duties in ward(31)) duties.replaceAll('O', '.')];
    final table = (await read(
      DrawnRoster(2027, 1, rows, title: '2027년 1월', hasGrain: true),
    ))!;
    expect([
      for (final row in table.rows) asRead(table.monthOf(row).reading),
    ], rows);
  });

  test('believes the year over a roster, however long ago', () async {
    // It began on the same day of the week as this January.
    final table = (await read(
      DrawnRoster(2021, 1, ward(31), title: '2021년 1월 근무표'),
    ))!;
    expect(table.isMonthWritten, isTrue);
    expect(table.months.first, DateTime.utc(2021));
  });

  test('finds no roster where there is none', () async {
    for (final picture in [
      await drawSomethingElse(),
      await DrawnCalendar(2026, 12, 'D' * 31).toPng(),
    ]) {
      expect(
        await service.readTable(
          picture,
          meanings: CaptureMeaning.usual,
          now: now,
        ),
        isNull,
      );
    }
  });

  test('cuts a piece out of a picture', () {
    final piece = CaptureImage(
      _pixels([1, 2, 3, 4, 5, 6, 7, 8, 9]),
      width: 3,
      height: 3,
    ).cut(const CaptureBox(1, 0, 3, 2));
    expect((piece.width, piece.height), (2, 2));
    expect(
      [for (var at = 0; at < piece.bytes.length; at += 4) piece.bytes[at]],
      [2, 3, 5, 6],
    );
  });

  test('turns a picture by quarters', () {
    final picture = CaptureImage(
      // Two rows of three, each pixel its number.
      _pixels([1, 2, 3, 4, 5, 6]),
      width: 3,
      height: 2,
    );
    List<int> numbers(CaptureImage image) => [
      for (var at = 0; at < image.bytes.length; at += 4) image.bytes[at],
    ];
    expect(numbers(picture.turned(0)), [1, 2, 3, 4, 5, 6]);
    expect(numbers(picture.turned(1)), [4, 1, 5, 2, 6, 3]);
    expect(numbers(picture.turned(2)), [6, 5, 4, 3, 2, 1]);
    expect(numbers(picture.turned(3)), [3, 6, 2, 5, 1, 4]);
    expect((picture.turned(1).width, picture.turned(1).height), (2, 3));
  });
}
