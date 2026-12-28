import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/controllers/custom_calendar_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_entry_card.dart';
import 'package:duty_it/app/modules/duty/models/duty_week_marks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/job_line.dart';
import '../../../helpers/memory_box.dart';

JobPosting _posting(
  int id, {
  String company = '학교법인 가나대학교병원',
  String title = '2027년 신규 간호사 채용',
  DateTime? expiresAt,
  SelectionSchedule? schedule,
}) => JobPosting(
  id: id,
  companyName: company,
  title: title,
  expiresAt: expiresAt,
  selectionSchedule: schedule,
);

void main() {
  late DutySpaceFixture duty;
  late CustomCalendarController month;

  setUp(() async {
    LocalBox.storageFactory = (_) => MemoryStorage();
    duty = await DutySpaceFixture.open(jobs: JobLine());
    month = CustomCalendarController(DateTime(2026, 12))..init();
    addTearDown(() {
      month.dispose();
      closeDutySpace();
    });
    await Future<void>.delayed(Duration.zero);
  });

  final schedule = scheduleOf(
    documents: daysFrom('2026-12-18'),
    interview: daysFrom('2026-12-28', '2026-12-29'),
    last: daysFrom('2027-01-08'),
  );

  test('the days after applying stand in their month', () {
    duty.book
      ..add(_posting(7, schedule: schedule), hasApplied: true)
      ..saveExamNumber(7, 'A-1023');
    final [document, interview] = month.entries.toList();
    expect(document.title, '가나대학교병원 서류 발표');
    expect(document.startDay, dutyDate('2026-12-18'));
    expect(entryDetailText(document), '수험번호 A-1023 · 2027년 신규 간호사 채용');
    expect(interview.title, '가나대학교병원 면접');
    expect(
      entryDetailText(interview),
      '12월 28일 (월) ~ 12월 29일 (화) · 수험번호 A-1023 · 2027년 신규 간호사 채용',
    );
    expect(month.chips.map((chip) => chip.label), ['발표', '면접 가나대']);
    expect(month.entriesOn(dutyDate('2026-12-29')), [interview]);
  });

  test('whoever still gets ready has the deadline once, as theirs', () {
    final posting = _posting(
      7,
      expiresAt: DateTime(2026, 12, 15, 23, 59),
      schedule: schedule,
    );
    duty.calendar.data = CalendarMonthData(
      jobs: [
        posting,
        _posting(8, expiresAt: DateTime(2026, 12, 15, 23, 59)),
      ],
      settled: true,
    );
    duty.book.add(posting, hasApplied: false);
    month.retry();
    return Future<void>.delayed(Duration.zero, () {
      final onDay = month.entriesOn(dutyDate('2026-12-15'));
      expect(onDay.map((entry) => (entry.type, entry.title)), [
        (CalendarEntryType.application, '가나대학교병원 지원 마감'),
        (CalendarEntryType.jobDeadline, '2027년 신규 간호사 채용'),
      ]);
      expect(onDay.last.job!.id, 8);

      duty.book.setApplied(7, true);
      expect(
        month.entriesOn(dutyDate('2026-12-15')).map((entry) => entry.type),
        [CalendarEntryType.jobDeadline, CalendarEntryType.jobDeadline],
      );
    });
  });

  test('come first among the names under the duties', () {
    duty.book.add(_posting(7, schedule: schedule), hasApplied: true);
    final marks = DutyWeekMarks.of(
      [
        ...month.chips,
        ...CalendarChip.forEntries([
          CalendarEntry(
            type: CalendarEntryType.device,
            title: '제주 여행',
            startDate: DateTime(2026, 12, 14),
            endDate: DateTime(2026, 12, 19),
          ),
        ]),
      ],
      weekStart: dutyDate('2026-12-13'),
      rows: 1,
    );
    expect(marks.rows.single.first.chip.label, '발표');
  });

  test('do not pass for the month having loaded', () {
    duty.book.add(_posting(7, schedule: schedule), hasApplied: true);
    duty.calendar.data = const CalendarMonthData();
    month.retry();
    return Future<void>.delayed(Duration.zero, () {
      expect(month.entries, hasLength(2));
      expect(month.isLoading, isTrue);
    });
  });

  test('a place goes by the name people know in a few letters', () {
    String short(String company) {
      duty.book.add(_posting(9, company: company), hasApplied: false);
      final name = duty.book.shortNameOf(9);
      duty.book.remove(9);
      return name;
    }

    expect(short('학교법인 가나대학교병원'), '가나대');
    expect(short('가나대학교 다라성모병원'), '다라성모');
    expect(short('가나대학교 의과대학 부속병원'), '가나대');
    expect(short('이음종합병원'), '이음');
    expect(short('가람재활요양병원'), '가람재활');
    expect(short('차병원'), '차병원');
    expect(short('가람의료원'), '가람의료원');
    expect(short('가람병원(본원)'), '가람');
    expect(short(''), '');
  });
}
