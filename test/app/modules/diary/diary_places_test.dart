import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_door.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_shelf.dart';
import 'package:duty_it/app/modules/diary/widgets/page_photo.dart';
import 'package:duty_it/app/modules/diary/widgets/small_page.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DiaryDay nurse(String iso) => (role: DiaryRole.nurse, day: dutyDate(iso));
  DiaryDay student(String iso) => (role: DiaryRole.student, day: dutyDate(iso));

  /// A roster of December: a day off, two days, two evenings, a day off, three
  /// nights, two days off and then days.
  Future<void> open(
    WidgetTester tester,
    Widget view, {
    DutyRole role = DutyRole.nurse,
    String now = '2026-12-10 12:00',
    String ids =
        'O D D E E O N N N O O D D D O O D D D O O D D D O O D D D O O',
    Map<DiaryDay, Map<String, Object?>> pages = const {},
    double textScale = 1,
    Size size = const Size(390, 1400),
  }) async {
    duty = await DutySpaceFixture.open(
      now: now,
      ids: role == DutyRole.nurse ? ids : '',
      diary: MemoryPictures(),
    );
    duty.store
      ..saveSettings(DutySpaceSettings(role: role))
      ..saveCardFolded(false);
    pages.forEach(duty.diary.edit);
    await pumpDutyPage(
      tester,
      Scaffold(body: view),
      size: size,
      textScale: textScale,
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder onShelf(Finder finder) =>
      find.descendant(of: find.byType(DiaryShelf), matching: finder);

  group('among the records', () {
    const page = Size(390, 3400);

    testWidgets('lie the pages of the month, the last day first', (
      tester,
    ) async {
      await open(
        tester,
        const DutyRecordsView(),
        size: page,
        pages: {
          nurse('2026-12-02'): {'text': '첫 데이', 'learned': '라벨부터 보기'},
          nurse('2026-12-09'): {'mood': 'tired'},
          nurse('2026-11-30'): {'text': '지난달'},
        },
      );
      expect(onShelf(find.text('12월 근무 일지')), findsOneWidget);
      expect(
        onShelf(find.textContaining('쓴 날 2일 · 이달의 배움 1개', findRichText: true)),
        findsOneWidget,
      );
      final small = tester
          .widgetList<SmallPage>(find.byType(SmallPage))
          .map((it) => it.page.day.day);
      expect(small, [9, 2]);
      expect(onShelf(findText('기분만 남긴 날')), findsOneWidget);

      // The page after the last duty is there, and so is what comes next.
      expect(findText('12월 9일 수 · 나이트'), findsOneWidget);
      expect(findText('다음 일지 · 12월 12일 데이'), findsOneWidget);
      await tap(tester, find.text('펼쳐 보기'));
      expect(find.byType(DiaryPageSheet), findsOneWidget);
      expect(
        tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
        dutyDate('2026-12-09'),
      );
    });

    testWidgets('lies the first one still to be written', (tester) async {
      await open(tester, const DutyRecordsView(), size: page);
      expect(
        onShelf(find.textContaining('아직 쓴 날이 없어요', findRichText: true)),
        findsOneWidget,
      );
      expect(findText('아직 쓴 글 없음'), findsOneWidget);
      await tap(tester, find.text('쓰기'));
      await tap(tester, find.text('뿌듯해'));
      await tap(tester, find.text('다 썼어요'));
      expect(find.byType(SmallPage), findsOneWidget);
      expect(find.text('쓰기'), findsNothing);
    });

    testWidgets('are only those of months somebody wrote in', (tester) async {
      await open(
        tester,
        const DutyRecordsView(),
        size: page,
        pages: {
          nurse('2026-11-20'): {'text': '지난달'},
        },
      );
      duty.calendar.showMonth(DateTime(2026, 11));
      await tester.pumpAndSettle();
      // A month without a roster has its pages all the same.
      expect(onShelf(find.text('11월 근무 일지')), findsOneWidget);
      expect(find.text('쓰기'), findsNothing);

      duty.calendar.showMonth(DateTime(2026, 10));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryShelf), findsNothing);
      duty.calendar.showMonth(DateTime(2027, 1));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryShelf), findsNothing);
    });

    testWidgets('have that of today before the first duty is over', (
      tester,
    ) async {
      await open(
        tester,
        const DutyRecordsView(),
        size: page,
        now: '2026-12-02 09:00',
      );
      expect(find.byType(DiaryShelf), findsOneWidget);
      await tap(tester, find.text('쓰기'));
      expect(
        tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
        dutyDate('2026-12-02'),
      );
    });
  });

  group('under a student’s calendar', () {
    const calendar = CalendarView();

    testWidgets('lie all of their pages', (tester) async {
      await open(
        tester,
        calendar,
        role: DutyRole.student,
        pages: {
          student('2026-11-25'): {'text': '활력징후 재기', 'learned': '팔은 심장 높이'},
          student('2026-12-02'): {'text': '인계 듣기'},
        },
      );
      expect(onShelf(find.text('11–12월 실습 일지')), findsOneWidget);
      expect(
        onShelf(find.textContaining('쓴 날 2일 · 배운 것 1개', findRichText: true)),
        findsOneWidget,
      );
      expect(onShelf(find.text('12월 수')), findsOneWidget);
      expect(findText('오늘 일지'), findsOneWidget);
    });

    testWidgets('is the page of the day that is chosen', (tester) async {
      await open(
        tester,
        calendar,
        role: DutyRole.student,
        pages: {
          student('2026-12-02'): {'text': '인계 듣기'},
        },
      );
      duty.calendar.selectDay(dutyDate('2026-12-02'));
      await tester.pumpAndSettle();
      expect(findText('12월 2일 (수)'), findsOneWidget);
      await tap(tester, find.text('펼쳐 보기'));
      expect(
        tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
        dutyDate('2026-12-02'),
      );
      await tap(tester, find.text('다 썼어요'));

      // Of tomorrow there is nothing to tell yet.
      duty.calendar.selectDay(dutyDate('2026-12-11'));
      await tester.pumpAndSettle();
      expect(findText('오늘 일지'), findsOneWidget);
      await tap(tester, find.text('쓰기'));
      expect(
        tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
        dutyDate('2026-12-10'),
      );
    });

    testWidgets('is nothing for anybody else', (tester) async {
      await open(tester, calendar);
      expect(find.byType(DiaryShelf), findsNothing);
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.waiting));
      await tester.pumpAndSettle();
      expect(find.byType(DiaryShelf), findsNothing);
    });
  });

  testWidgets('each day so far has its page', (tester) async {
    await open(
      tester,
      const DutyCalendarView(),
      pages: {
        nurse('2026-12-08'): {'text': '둘째 밤', 'mood': 'ok'},
      },
    );
    void show(String iso) => unawaited(
      DutyDaySheet.show(
        tester.element(find.byType(DutyCalendarView)),
        dutyDate(iso),
      ),
    );
    show('2026-12-08');
    await tester.pumpAndSettle();
    Finder onSheet(Finder finder) =>
        find.descendant(of: find.byType(DutyDaySheet), matching: finder);
    expect(onSheet(find.text('근무 일지')), findsOneWidget);
    expect(findText('둘째 밤'), findsOneWidget);
    await tap(tester, find.byTooltip('다음 날'));
    expect(findText('아직 쓴 글 없음'), findsOneWidget);
    // A day off as well, but none to come.
    await tap(tester, find.byTooltip('다음 날'));
    expect(onSheet(find.text('근무 일지')), findsOneWidget);
    await tap(tester, find.byTooltip('다음 날'));
    expect(onSheet(find.text('근무 일지')), findsNothing);
  });

  testWidgets('the card asks for a line after a duty', (tester) async {
    await open(tester, const DutyCalendarView(), now: '2026-12-10 07:20');
    await tester.ensureVisible(find.text('일지 한 줄'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('일지 한 줄'));
    expect(
      tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
      dutyDate('2026-12-09'),
    );
    await tap(tester, find.text('지쳤어'));
    await tap(tester, find.text('다 썼어요'));
    expect(find.text('일지 이어 쓰기'), findsOneWidget);
  });

  testWidgets('it is among what there is to put in', (tester) async {
    await open(tester, const DutyCalendarView());
    void show() => unawaited(
      DutyAddSheet.show(
        tester.element(find.byType(DutyCalendarView)),
        visit: const AssistantVisit(screen: 'CALENDAR'),
      ),
    );
    show();
    await tester.pumpAndSettle();
    await tap(tester, findText('근무 일지 쓰기'));
    expect(
      tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
      dutyDate('2026-12-09'),
    );
  });

  testWidgets('without any duty yet it is that of today', (tester) async {
    await open(tester, const DutyCalendarView(), ids: '');
    unawaited(
      DutyAddSheet.show(
        tester.element(find.byType(DutyCalendarView)),
        visit: const AssistantVisit(screen: 'CALENDAR'),
      ),
    );
    await tester.pumpAndSettle();
    expect(findText('손가락으로 칠하기'), findsOneWidget);
    await tap(tester, findText('근무 일지 쓰기'));
    expect(
      tester.widget<DiaryPaper>(find.byType(DiaryPaper)).page.day,
      dutyDate('2026-12-10'),
    );
  });

  testWidgets('a nurse’s calendar leads to the page at hand', (tester) async {
    await open(tester, const DutyCalendarView(), size: const Size(390, 3000));
    Finder onDoor(Finder finder) =>
        find.descendant(of: find.byType(DiaryDoor), matching: finder);
    expect(onDoor(findText('12월 9일 수 · 나이트')), findsOneWidget);
    await tap(tester, onDoor(find.text('쓰기')));
    await tap(tester, find.text('뿌듯해'));
    await tap(tester, find.text('다 썼어요'));
    expect(onDoor(findText('12월 9일 수 · 나이트 · 기분만 남긴 날')), findsOneWidget);
    expect(onDoor(find.text('펼쳐 보기')), findsOneWidget);
  });

  testWidgets('a page with only a photo shows that', (tester) async {
    await open(
      tester,
      const CalendarView(),
      role: DutyRole.student,
      pages: {
        student('2026-12-09'): {'text': '인계 듣기'},
      },
    );
    final hash = (await tester.runAsync(
      () => duty.diary.photos.keep(ownPicture(0x336699)),
    ))!;
    duty.diary
      ..edit(student('2026-12-10'), {'photo': hash})
      ..edit(student('2026-12-09'), {'photo': hash});
    await tester.pumpAndSettle();
    final pages = find.byType(SmallPage);
    Rect photoOn(int index) => tester.getRect(
      find.descendant(of: pages.at(index), matching: find.byType(PagePhoto)),
    );
    final whole = tester.getSize(pages.first);
    expect(photoOn(0).height, whole.height - SmallPage.over);
    expect(onShelf(findText('사진만 남긴 날')), findsNothing);
    // Under what was written it takes the foot.
    expect(photoOn(1).height, lessThan(whole.height / 2));
    expect(onShelf(findText('인계 듣기')), findsOneWidget);
    // The line under them shows it, too.
    expect(find.byType(PagePhoto), findsNWidgets(3));
  });

  testWidgets('has room for large text', (tester) async {
    await open(
      tester,
      const DutyRecordsView(),
      textScale: 2,
      size: const Size(320, 6000),
      pages: {
        nurse('2026-12-09'): {'text': '셋째 밤. ' * 40, 'mood': 'tired'},
      },
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(SmallPage), findsOneWidget);
  });
}
