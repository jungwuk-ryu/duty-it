import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_lines.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';

/// December 2026 has a week from Sunday the 6th.
CalendarChip _chip(
  String label,
  int first, [
  int? last,
  CalendarEntryType type = CalendarEntryType.eventDays,
  int count = 1,
]) => CalendarChip(
  type: type,
  label: label,
  firstDay: DateTime.utc(2026, 12, first),
  lastDay: DateTime.utc(2026, 12, last ?? first),
  time: DateTime.utc(2026, 12, first, 9),
  count: count,
);

DutyWeekMarks _marks(
  List<CalendarChip> chips, {
  int rows = 1,
  int first = 0,
  int last = 6,
}) => DutyWeekMarks.of(
  chips,
  weekStart: DateTime.utc(2026, 12, 6),
  rows: rows,
  firstColumn: first,
  lastColumn: last,
);

void main() {
  test('writes a name over its days and says where it goes on', () {
    final mark = _marks([_chip('학회', 11, 14)]).rows.single.single;
    expect((mark.first, mark.last), (5, 6));
    expect((mark.fromBefore, mark.goesOn), (false, true));
    final next = DutyWeekMarks.of(
      [_chip('학회', 11, 14)],
      weekStart: DateTime.utc(2026, 12, 13),
      rows: 1,
    ).rows.single.single;
    expect((next.first, next.last), (0, 1));
    expect((next.fromBefore, next.goesOn), (true, false));
  });

  test('counts what finds no room on its own day', () {
    final marks = _marks([
      _chip('긴 행사', 7, 9),
      _chip('특강', 8),
      _chip('공고', 8, 8, CalendarEntryType.jobDeadline, 12),
      _chip('모임', 10),
    ]);
    expect(
      [for (final mark in marks.rows.single) mark.chip.label],
      ['긴 행사', '모임'],
    );
    expect(marks.hidden, [0, 0, 13, 0, 0, 0, 0]);
  });

  test('puts the person’s own first', () {
    final marks = _marks([
      _chip('긴 행사', 7, 9),
      _chip('엄마 생신', 8, 8, CalendarEntryType.device),
      _chip('특강', 10),
      _chip('제주 여행', 10, 11, CalendarEntryType.device),
    ]);
    expect(
      [for (final mark in marks.rows.single) mark.chip.label],
      ['엄마 생신', '제주 여행'],
    );
    expect(marks.hidden, [0, 1, 1, 1, 1, 0, 0]);
  });

  test('uses the lines it has', () {
    final marks = _marks([
      _chip('긴 행사', 7, 9),
      _chip('특강', 8),
      _chip('회의', 8),
    ], rows: 2);
    expect(marks.rows.first.single.chip.label, '긴 행사');
    expect(marks.rows.last.single.chip.label, '특강');
    expect(marks.hidden[2], 1);
  });

  test('leaves out the days of other months', () {
    final marks = _marks(
      [_chip('앞 달 끝', 6, 8), _chip('뒤', 11)],
      first: 2,
      last: 4,
    );
    final mark = marks.rows.single.single;
    expect((mark.first, mark.last, mark.fromBefore), (2, 2, true));
  });

  group('a name too long for its place', () {
    String shorten(String text, int letters) =>
        shortenToFit(text, (text) => text.runes.length <= letters);

    test('keeps the word that says what it is', () {
      expect(shorten('대학 동기 송년회', 20), '대학 동기 송년회');
      expect(shorten('대학 동기 송년회', 6), '동기 송년회');
      expect(shorten('대학 동기 송년회', 3), '송년회');
    });

    test('drops what says nothing first', () {
      expect(shorten('3기 신입회원 모집', 5), '신입회원');
      expect(shorten('[서울] 중환자 간호 특강 - 참가 신청 안내', 9), '중환자 간호 특강');
    });

    test('goes back to the front when the end is too long', () {
      expect(shorten('간호 컨퍼런스워크숍', 3), '간호');
    });

    test('loses its end when it is one word', () {
      expect(shorten('국제간호학술대회', 4), '국제간호');
      expect(shorten('가', 0), '가');
    });
  });

  testWidgets('writes out how many a busy day leaves out', (tester) async {
    final month = DateTime.utc(2026, 12);
    await pumpDutyPage(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => DutyMonthGrid(
            month: month,
            metrics: DutyGridMetrics.of(context, lines: 1, month: month),
            roster: DutyRoster.empty,
            today: month,
            chips: [
              _chip('긴 행사', 7, 9),
              _chip('공고', 8, 8, CalendarEntryType.jobDeadline, 144),
              _chip('특강', 9),
            ],
            entriesOn: (_) => const [],
            onDay: (_) {},
          ),
        ),
      ),
    );
    for (final count in ['+144', '+1']) {
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(count), matching: find.byType(RichText)),
      );
      expect(
        text.size.width,
        greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
        reason: count,
      );
    }
  });

  testWidgets('a day whose line is free still says what it leaves out', (
    tester,
  ) async {
    // The seminar finds no line over all of its days: the 7th has one, but
    // the 8th is taken.
    final marks = _marks([
      _chip('제주 여행', 8, 10, CalendarEntryType.device),
      _chip('학회', 7, 8),
      _chip('치과', 12, 12, CalendarEntryType.device),
      _chip('특강', 12),
    ]);
    expect(marks.hidden, [0, 1, 1, 0, 0, 0, 1]);
    for (final hidesNames in [false, true]) {
      await pumpDutyPage(
        tester,
        Stack(
          children: [
            ...nameLines(
              marks,
              width: 54,
              top: 0,
              step: 16,
              height: 15,
              today: DateTime.utc(2026, 12, 6),
              hidesNames: hidesNames,
            ),
          ],
        ),
      );
      // The bands of the other two days say no more where names are hidden.
      expect(
        [
          for (final count in find.text('+1').evaluate())
            tester.getCenter(find.byElementPredicate((it) => it == count)).dx ~/
                54,
        ]..sort(),
        hidesNames ? [1] : [1, 2, 6],
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a name of several days keeps clear of the counts on it', (
    tester,
  ) async {
    Future<Rect> nameOf(List<CalendarChip> chips) async {
      await tester.pumpWidget(const SizedBox());
      await pumpDutyPage(
        tester,
        Stack(
          children: [
            ...nameLines(
              _marks(chips),
              width: 54,
              top: 0,
              step: 16,
              height: 15,
              today: DateTime.utc(2026, 12, 6),
            ),
          ],
        ),
      );
      final text = find.descendant(
        of: find.byType(DutyNameBand).first,
        matching: find.byType(RichText),
      );
      final paragraph = tester.renderObject<RenderParagraph>(text.first);
      return tester.getTopLeft(text.first) &
          Size(paragraph.getMaxIntrinsicWidth(double.infinity), 15);
    }

    final trip = _chip('제주 여행 사흘', 8, 10, CalendarEntryType.device);
    await nameOf([trip]);
    expect(find.text('제주 여행 사흘'), findsOneWidget);
    // On the last day there is room for all of it before that.
    for (final (day, name) in [(10, '제주 여행 사흘'), (8, '사흘')]) {
      final rect = await nameOf([trip, _chip('특강', day)]);
      expect(find.text(name), findsOneWidget, reason: '$day');
      expect(
        rect.right,
        lessThanOrEqualTo(tester.getRect(find.text('+1')).left),
      );
    }
  });
}
