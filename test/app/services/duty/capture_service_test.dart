import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart'
    show CaptureDay;
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/drawn_calendar.dart';
import '../../../helpers/fake_captures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(DrawnCalendar.loadFont);

  final service = CaptureService(fonts: [FontFamily.pretendard]);
  final now = DateTime.utc(2026, 12, 28);

  Future<CaptureReading?> read(
    DrawnCalendar calendar, {
    List<CaptureMeaning>? meanings,
  }) async => service.read(
    await calendar.toPng(),
    meanings: meanings ?? CaptureMeaning.usual,
    now: now,
  );

  // 31 days from a Tuesday: December 2026.
  const december = 'DDENNOODDEEOONNNOODDDOEEVOONNOO';

  /// The letter the mark of each day was given most often, a dot for none.
  String asRead(CaptureReading reading, String duties) {
    final letters = [
      for (final mark in reading.marks)
        () {
          final counts = <String, int>{};
          for (final day in mark.days) {
            counts.update(duties[day - 1], (n) => n + 1, ifAbsent: () => 1);
          }
          return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
        }(),
    ];
    return [
      for (final day in reading.days)
        day.mark == null ? '.' : letters[day.mark!],
    ].join();
  }

  String? typeOf(CaptureReading reading, int day) =>
      reading.guesses[reading.days[day - 1].mark!]?.meaning.typeId;

  for (final look in MarkLook.values) {
    for (final isDark in [false, true]) {
      test(
        'reads ${look.name} marks on ${isDark ? 'black' : 'white'}',
        () async {
          final reading = await read(
            DrawnCalendar(
              2026,
              12,
              december,
              look: look,
              isDark: isDark,
              title: '2026년 12월',
            ),
          );
          expect(reading, isNotNull);
          expect(reading!.months.first, DateTime.utc(2026, 12));
          expect(reading.isMonthWritten, isTrue);
          expect(reading.length, 31);
          expect(asRead(reading, december), december);
          expect(reading.days.where((day) => day.isUnsure), isEmpty);
          if (look == MarkLook.color) {
            // A colour says nothing about what it stands for.
            expect(reading.guesses, everyElement(isNull));
            return;
          }
          expect(reading.marks, hasLength(5));
          expect(
            reading.guesses.map((guess) => guess!.isSure),
            everyElement(isTrue),
          );
          for (final (day, id) in [
            (1, 'D'),
            (3, 'E'),
            (4, 'N'),
            (6, 'O'),
            (25, 'V'),
          ]) {
            expect(typeOf(reading, day), id, reason: 'day $day');
          }
        },
      );
    }
  }

  test('reads the Korean words for the duties', () async {
    final reading = await read(
      const DrawnCalendar(
        2026,
        12,
        december,
        words: DrawnCalendar.syllables,
        title: '2026. 12',
        hasNotes: true,
      ),
    );
    expect(asRead(reading!, december), december);
    expect(
      {for (final guess in reading.guesses) guess!.word},
      {'데이', '이브', '나이트', '오프', '연차'},
    );
  });

  test('reads dates in a font it does not know', () async {
    for (final isDark in [false, true]) {
      final reading = await read(
        DrawnCalendar(
          2026,
          12,
          december,
          look: MarkLook.tile,
          isDark: isDark,
          isByHand: true,
        ),
      );
      expect(reading, isNotNull);
      expect(reading!.length, 31);
      expect(reading.months, contains(DateTime.utc(2026, 12)));
      expect(asRead(reading, december), december);
      expect(
        [
          for (final day in [1, 3, 4, 6]) typeOf(reading, day),
        ],
        ['D', 'E', 'N', 'O'],
      );
    }
  });

  group('has the phone read what it is not sure of', () {
    // As some write the nights, and a word nobody explained.
    const words = {'D': 'D', 'E': 'E', 'N': 'Nuit', 'O': 'Off', 'V': 'XY'};
    const duties = 'DDENNOODDEEOONNNOODDDOEEVVONNOO';
    const calendar = DrawnCalendar(2026, 12, duties, words: words);

    /// What is on each day that [says] something, in the pixels of the picture.
    Future<FakeTexts> texts(String? Function(int day) says) async {
      final picture = await calendar.toPng();
      final reading = await service.read(
        picture,
        meanings: CaptureMeaning.usual,
        now: now,
      );
      final scale = calendar.width / CaptureImage.captureWidth;
      int at(int place) => (place * scale).round();
      return FakeTexts([
        for (final CaptureDay(:cell, :box) in reading!.days)
          if ((box, says(cell.day)) case (final box?, final said?))
            FoundText(
              said,
              CaptureBox(
                at(box.left),
                at(box.top),
                at(box.right),
                at(box.bottom),
              ),
            ),
      ]);
    }

    Future<CaptureReading> readWith(FakeTexts texts) async =>
        (await CaptureService(
          fonts: [FontFamily.pretendard],
          texts: texts,
        ).read(
          await calendar.toPng(),
          meanings: CaptureMeaning.usual,
          now: now,
        ))!;

    bool isSure(CaptureReading reading, int day) =>
        reading.guesses[reading.days[day - 1].mark!]!.isSure;

    test('and takes its word for a duty', () async {
      final reading = await readWith(
        await texts(
          (day) => switch (duties[day - 1]) {
            // Not every day is read as well as the others.
            'N' => day == 14 ? 'Mig' : 'nig',
            final letter => words[letter],
          },
        ),
      );
      expect(typeOf(reading, 4), 'N');
      expect(isSure(reading, 4), isTrue);
      // Read as well, but no duty.
      expect(isSure(reading, 25), isFalse);
      expect(asRead(reading, duties), duties);
    });

    test('but not where it says this and that', () async {
      final reading = await readWith(
        await texts((day) => day.isEven ? 'Nig' : 'Day'),
      );
      expect(isSure(reading, 4), isFalse);
      // What was sure stays so.
      expect(typeOf(reading, 1), 'D');
    });

    test('and does without where it cannot', () async {
      final reading = await readWith(FakeTexts());
      expect(isSure(reading, 4), isFalse);
      expect(asRead(reading, duties), duties);
    });
  });

  test('opens a picture as large as it is needed', () async {
    for (final (width, shown) in [(1170.0, 900), (360.0, 360)]) {
      final calendar = DrawnCalendar(2026, 12, december, width: width);
      final image = await service.open(await calendar.toPng());
      expect(image.width, shown);
      image.dispose();
    }
    await expectLater(service.open(Uint8List(8)), throwsException);
  });

  test('tells D from O when both have the same color', () async {
    for (final look in [MarkLook.writing, MarkLook.soft]) {
      final reading = await read(
        DrawnCalendar(2026, 12, december, look: look, inOneColor: true),
      );
      expect(asRead(reading!, december), december, reason: look.name);
      expect(typeOf(reading, 1), 'D');
      expect(typeOf(reading, 6), 'O');
    }
  });

  test('takes the month from the title and otherwise from the days', () async {
    const november = 'DDEEOONNOODDDOEEEOONNNOOVDDEOO';
    for (final (title, isWritten) in [
      ('2026년 11월', true),
      ('2026.11', true),
      ('November 2026', true),
      ('Nov 2026', true),
      (null, false),
    ]) {
      final reading = await read(
        DrawnCalendar(2026, 11, november, title: title),
      );
      expect(reading!.months.first, DateTime.utc(2026, 11), reason: '$title');
      expect(reading.isMonthWritten, isWritten, reason: '$title');
      // Any other month offered has the same days in the same places.
      for (final month in reading.months) {
        expect(DateTime.utc(month.year, month.month + 1, 0).day, 30);
      }
    }
  });

  test('knows weeks that start on Monday', () async {
    final reading = await read(
      const DrawnCalendar(
        2026,
        12,
        december,
        startsOnMonday: true,
        title: '2026년 12월',
      ),
    );
    expect(reading!.months.first, DateTime.utc(2026, 12));
    // The 1st, a Tuesday, stands in the second column.
    final column = reading.area.width / 7;
    final first = reading.days.first.cell.box;
    expect((first.left - reading.area.left) / column, closeTo(1, .05));
    expect(asRead(reading, december), december);

    // Without a title the names of the days tell it.
    final untitled = await read(
      const DrawnCalendar(2026, 12, december, startsOnMonday: true),
    );
    expect(untitled!.months.first, DateTime.utc(2026, 12));
  });

  test(
    'leaves empty days empty and asks where something is in the way',
    () async {
      const duties = 'DDE..OODDEEOONNNOODDDOEEVOONNO.';
      final reading = await read(
        const DrawnCalendar(2026, 12, duties, coveredDay: 18),
      );
      final days = reading!.days;
      expect(days[3].mark, isNull);
      expect(days[3].isUnsure, isFalse);
      expect(days[30].mark, isNull);
      expect(days[17].mark, isNull);
      expect(days[17].isUnsure, isTrue);
      expect(asRead(reading, duties), duties.replaceRange(17, 18, '.'));
    },
  );

  test("knows the letters of the ward's own duties", () async {
    const duties = 'DDENNOOMMEEOONNNOODDDOEEXOOMMOO';
    final reading = await read(
      const DrawnCalendar(2026, 12, duties),
      meanings: [
        for (final meaning in CaptureMeaning.usual)
          if (meaning.duty == CaptureDuty.mid)
            CaptureMeaning(
              meaning.words,
              duty: CaptureDuty.mid,
              typeId: 'mid12345',
            )
          else
            meaning,
        const CaptureMeaning({'X', '수혈실'}, typeId: 'ward0001'),
      ],
    );
    expect(typeOf(reading!, 8), 'mid12345');
    expect(typeOf(reading, 25), 'ward0001');
  });

  test('reads a picture made smaller on its way', () async {
    final reading = await read(
      const DrawnCalendar(2026, 12, december, width: 640, title: '2026년 12월'),
    );
    expect(asRead(reading!, december), december);
  });

  test('finds no calendar where there is none', () async {
    final reading = await service.read(
      await drawSomethingElse(),
      meanings: CaptureMeaning.usual,
      now: now,
    );
    expect(reading, isNull);
  });

  test('throws where it is given no picture', () {
    expect(
      service.read(
        Uint8List.fromList([1, 2, 3, 4]),
        meanings: CaptureMeaning.usual,
        now: now,
      ),
      throwsA(isA<Exception>()),
    );
  });
}
