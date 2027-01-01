import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Sunday of the week of December 6, 2026.
final _sunday = DateTime.utc(2026, 12, 6);

DateTime _dec(int day) => DateTime.utc(2026, 12, day);

CalendarEntry _posting(
  CalendarEntryType type,
  int day, {
  String company = '듀잇병원',
  String title = '병동 간호사',
  bool isBookmarked = false,
}) => CalendarEntry(
  type: type,
  title: title,
  startDate: _dec(day),
  endDate: _dec(day),
  job: JobPosting(
    id: day,
    title: title,
    companyName: company,
    isBookmarked: isBookmarked,
  ),
);

CalendarChip _chip(
  CalendarEntryType type,
  String label,
  DateTime first, [
  DateTime? last,
  bool isOwn = false,
]) => CalendarChip(
  type: type,
  label: label,
  firstDay: first,
  lastDay: last ?? first,
  time: first,
  isOwn: isOwn,
);

/// Each row as its runs: `[label first-last]`, with `<` or `>` where a mark
/// goes on beyond the week, and `+n column` for marks a day cannot show.
List<List<String>> _rows(List<List<CalendarSegment>> rows) => [
  for (final row in rows)
    [
      for (final segment in row)
        if (segment.chip case final chip?)
          '${segment.startsHere ? '[' : '<'}${chip.label} '
              '${segment.first}-${segment.last}${segment.endsHere ? ']' : '>'}'
        else
          '+${segment.more} ${segment.first}',
    ],
];

void main() {
  group('marks', () {
    test('count the postings of one kind on one day as one', () {
      final chips = CalendarChip.forEntries([
        for (final company in ['가', '나', '다'])
          _posting(CalendarEntryType.jobDeadline, 10, company: company),
        _posting(CalendarEntryType.jobPosted, 10),
        _posting(CalendarEntryType.jobPosted, 10),
        _posting(CalendarEntryType.jobDeadline, 11),
        _posting(CalendarEntryType.jobDeadline, 12, company: ''),
      ]);
      String label(CalendarEntryType type, int day) => chips
          .singleWhere(
            (chip) => chip.type == type && chip.firstDay == _dec(day),
          )
          .label;

      expect(chips, hasLength(4));
      expect(label(CalendarEntryType.jobDeadline, 10), '마감 3');
      expect(label(CalendarEntryType.jobPosted, 10), '신규 2');
      // One posting goes by its company, or else its title.
      expect(label(CalendarEntryType.jobDeadline, 11), '듀잇병원');
      expect(label(CalendarEntryType.jobDeadline, 12), '병동 간호사');
      expect(chips.firstWhere((chip) => chip.label == '마감 3').count, 3);
    });

    test('count a bookmarked posting apart from the others', () {
      final chips = CalendarChip.forEntries([
        for (final company in ['가', '나'])
          _posting(CalendarEntryType.jobDeadline, 10, company: company),
        _posting(CalendarEntryType.jobDeadline, 10, isBookmarked: true),
      ]);
      expect(
        {for (final chip in chips) chip.label: chip.isOwn},
        {'마감 2': false, '듀잇병원': true},
      );
    });

    test('run over an event, but only the first day of a program', () {
      CalendarChip markFor(DateTime end) => CalendarChip.forEntries([
        CalendarEntry(
          type: CalendarEntryType.eventDays,
          title: '봉사',
          startDate: _dec(8),
          endDate: end,
        ),
      ]).single;

      final event = markFor(_dec(10));
      expect((event.firstDay, event.lastDay), (_dec(8), _dec(10)));
      final program = markFor(_dec(28));
      expect((program.firstDay, program.lastDay), (_dec(8), _dec(8)));
    });
  });

  group('a week', () {
    test('keeps a long mark on one row and counts what does not fit', () {
      final chips = [
        _chip(CalendarEntryType.eventDays, '세미나', _dec(8)),
        _chip(CalendarEntryType.recruitmentEnd, '모집 마감', _dec(8)),
        _chip(CalendarEntryType.eventDays, '학회', _dec(8), _dec(10)),
      ];

      expect(_rows(layOutCalendarWeek(chips, weekStart: _sunday, rows: 3)), [
        ['[학회 2-4]'],
        ['[모집 마감 2-2]'],
        ['[세미나 2-2]'],
      ]);
      // The last row gives its place to the count of the day's other marks.
      expect(_rows(layOutCalendarWeek(chips, weekStart: _sunday, rows: 2)), [
        ['[학회 2-4]'],
        ['+2 2'],
      ]);
    });

    test('has the person’s own before whatever is longer', () {
      final chips = [
        _chip(CalendarEntryType.eventDays, '워크숍', _dec(8), _dec(10)),
        _chip(CalendarEntryType.recruitmentEnd, '모집 마감', _dec(9)),
        _chip(CalendarEntryType.device, '실습', _dec(9), null, true),
      ];
      expect(_rows(layOutCalendarWeek(chips, weekStart: _sunday, rows: 2)), [
        ['[실습 3-3]'],
        ['[워크숍 2-2>', '+2 3', '<워크숍 4-4]'],
      ]);
    });

    test('counts postings counted together as one mark', () {
      final chips = [
        CalendarChip(
          type: CalendarEntryType.jobDeadline,
          label: '마감 52',
          firstDay: _dec(10),
          lastDay: _dec(10),
          time: _dec(10),
          count: 52,
        ),
        _chip(CalendarEntryType.eventDays, '세미나', _dec(10)),
        _chip(CalendarEntryType.recruitmentEnd, '모집 마감', _dec(10)),
      ];

      expect(_rows(layOutCalendarWeek(chips, weekStart: _sunday, rows: 2)), [
        ['[모집 마감 4-4]'],
        ['+2 4'],
      ]);
    });

    test('shows where marks go on from or into the weeks beside it', () {
      final chips = [
        _chip(CalendarEntryType.eventDays, '지난 주부터', _dec(4), _dec(8)),
        _chip(CalendarEntryType.eventDays, '다음 주까지', _dec(11), _dec(14)),
      ];

      expect(_rows(layOutCalendarWeek(chips, weekStart: _sunday, rows: 1)), [
        ['<지난 주부터 0-2]', '[다음 주까지 5-6>'],
      ]);
    });

    test('marks only the days of its month', () {
      // December 2026 starts on the Tuesday of this week.
      final chips = [
        _chip(CalendarEntryType.eventDays, '11월', DateTime.utc(2026, 11, 30)),
        _chip(
          CalendarEntryType.eventDays,
          '걸친 행사',
          DateTime.utc(2026, 11, 30),
          _dec(2),
        ),
      ];

      expect(
        _rows(
          layOutCalendarWeek(
            chips,
            weekStart: DateTime.utc(2026, 11, 29),
            rows: 2,
            firstColumn: 2,
          ),
        ),
        [
          ['<걸친 행사 2-3]'],
          <String>[],
        ],
      );
    });

    test('without rows lays out nothing', () {
      final chips = [_chip(CalendarEntryType.eventDays, '세미나', _dec(8))];

      expect(layOutCalendarWeek(chips, weekStart: _sunday, rows: 0), isEmpty);
    });
  });

  test('a week of two months has marks on the days of one of them', () {
    final chips = [
      _chip(
        CalendarEntryType.eventDays,
        '학술대회',
        DateTime.utc(2026, 11, 29),
        DateTime.utc(2026, 12, 2),
      ),
      _chip(CalendarEntryType.device, '치과', DateTime.utc(2026, 11, 30)),
      _chip(CalendarEntryType.device, '시험', _dec(3)),
    ];
    final first = DateTime.utc(2026, 11, 29);
    List<List<String>> of(DateTime month) =>
        _rows(layOutWeekOf(month, chips, weekStart: first, rows: 2));
    expect(of(DateTime(2026, 12)).expand((row) => row), [
      '<학술대회 2-3]',
      '[시험 4-4]',
    ]);
    expect(of(DateTime(2026, 11)).expand((row) => row), [
      '[학술대회 0-1>',
      '[치과 1-1]',
    ]);
    expect(of(DateTime(2027)), isEmpty);
  });
}
