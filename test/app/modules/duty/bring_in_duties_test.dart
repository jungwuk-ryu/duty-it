import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_import_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_readings.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/shown_text.dart';

final _november = DateTime.utc(2026, 11);
const _full = 'DDEENNOODDEOONNOODDDEEOONNOODD';
const _december =
    'D D E E N N O O D D E O O N N O O D D D E E O O N N O O D D O';

/// The ways to the page that brings a roster in, and what is said after it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  late DutySpaceFixture duty;

  /// Shows [page], and behind its links the import that reads [reading].
  Future<void> open(
    WidgetTester tester,
    Widget page, {
    CaptureReading? reading,
    String ids = '',
    String first = '2026-12-01',
    Size size = const Size(390, 844),
  }) async {
    duty = await DutySpaceFixture.open(ids: ids, first: first);
    await pumpDutyPage(
      tester,
      page,
      size: size,
      routes: [
        GetPage<void>(
          name: Routes.DUTY_IMPORT,
          page: DutyImportView.new,
          binding: BindingsBuilder(() {
            Get.put(
              DutyImportController(
                visit: Get.arguments as ImportVisit,
                picker: FakePicker(),
                captures: FakeCaptures([
                  reading ?? readingOf(_november, _full),
                ]),
                memory: FakeSignMemory(),
              ),
            );
          }),
        ),
      ],
    );
  }

  Future<void> read(WidgetTester tester) async {
    await tester.tap(find.text('캡처 고르기'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('shows the month that came in, and takes it back', (
    tester,
  ) async {
    await open(tester, const DutyCalendarView());
    await tapDown(tester, find.text('쓰던 달력 앱에 있어요'));
    expect(find.byType(DutyImportView), findsOneWidget);
    await read(tester);
    await tester.tap(find.text('30칸 옮기기'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyImportView), findsNothing);
    expect(find.text('30칸을 옮겼어요'), findsOneWidget);
    expect(duty.tabs.opened, [MainViewController.calendar]);
    expect(duty.calendar.currentDate.month, 11);
    expect(duty.dutyOn('2026-11-05'), 'N');

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-05'), isNull);
    expect(find.text('옮기기 전으로 되돌렸어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('says how many days stay open', (tester) async {
    await open(
      tester,
      const DutyCalendarView(),
      reading: readingOf(_november, _full, unsure: {5, 9}),
    );
    await tapDown(tester, find.text('쓰던 달력 앱에 있어요'));
    await read(tester);
    await tester.tap(find.text('28칸 옮기기'));
    await tester.pumpAndSettle();
    expect(find.text('28칸을 옮겼어요 · 빈칸 2개'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
  });

  testWidgets('goes on with what was left behind', (tester) async {
    await open(
      tester,
      const DutyCalendarView(),
      reading: readingOf(_november, _full, unsure: {5}),
    );
    await tapDown(tester, find.text('쓰던 달력 앱에 있어요'));
    await read(tester);
    for (var i = 0; i < 2; i++) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(find.byType(DutyImportView), findsNothing);
    expect(find.text('읽은 근무를 아직 옮기지 않았어요'), findsOneWidget);
    expect(duty.dutyOn('2026-11-01'), isNull);

    await tester.tap(find.text('이어하기'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyImportView), findsOneWidget);
    expect(find.text('11월 5일 (목)'), findsOneWidget);
    await tester.tap(find.text('29칸 옮기기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-11-01'), 'D');
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
  });

  testWidgets('says nothing to somebody who only looked', (tester) async {
    await open(tester, const DutyCalendarView());
    await tapDown(tester, find.text('쓰던 달력 앱에 있어요'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DutyCalendarView), findsOneWidget);
    expect(Get.isSnackbarOpen, isFalse);
  });

  group('is offered', () {
    Future<void> expectOffered(WidgetTester tester, Finder link) async {
      await tapDown(tester, link);
      expect(find.byType(DutyImportView), findsOneWidget);
    }

    testWidgets('for what is in the phone already', (tester) async {
      await open(tester, const DutyCalendarView());
      await expectOffered(tester, find.text('폰 캘린더에 적어 뒀어요'));
      expect(find.text('캘린더에서 찾기'), findsOneWidget);
    });

    testWidgets('for a roster on paper', (tester) async {
      await open(tester, const DutyCalendarView());
      await expectOffered(tester, find.text('종이나 단톡방에 있어요'));
      expect(find.text('사진 고르기'), findsOneWidget);
    });

    testWidgets('for the next month, once it is out', (tester) async {
      await open(tester, const DutyCalendarView(), ids: _december);
      // Days off can still be asked for on the 8th.
      expect(find.text('쉬고 싶은 날 고르기'), findsOneWidget);
      expect(find.text('근무표가 나왔어요'), findsNothing);
      duty.store.setWishDeadline(DateTime.utc(2027), DateTime.utc(2026, 12, 7));
      await tester.pumpAndSettle();
      await expectOffered(tester, find.text('근무표가 나왔어요'));
      expect(find.text('사진 고르기'), findsOneWidget);
    });

    testWidgets('for a month that has not begun', (tester) async {
      await open(tester, const DutyCalendarView(), ids: _december);
      duty.calendar.showMonth(DateTime(2027, 2));
      await tester.pumpAndSettle();
      // No other calendar has it yet.
      expect(find.text('캡처로 옮겨오기'), findsNothing);
      expect(find.text('희망 오프'), findsOneWidget);
      await expectOffered(tester, find.text('사진으로 넣기'));
      expect(find.text('사진 고르기'), findsOneWidget);
    });

    testWidgets('for a month without duties', (tester) async {
      await open(
        tester,
        const DutyCalendarView(),
        ids: 'D D E',
        first: '2026-11-01',
      );
      await expectOffered(tester, find.text('캡처로 옮겨오기'));
    });

    testWidgets('among the things to add', (tester) async {
      await open(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => DutyAddSheet.show(
              context,
              visit: const AssistantVisit(screen: 'CALENDAR'),
            ),
            child: const Text('add'),
          ),
        ),
      );
      await tester.tap(find.text('add'));
      await tester.pumpAndSettle();
      await expectOffered(tester, find.text('쓰던 달력에서 옮겨오기'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('add'));
      await tester.pumpAndSettle();
      await expectOffered(tester, find.text('근무표 사진으로 넣기'));
      expect(find.text('사진 고르기'), findsOneWidget);
    });

    testWidgets('by the records of a month that has barely begun', (
      tester,
    ) async {
      await open(tester, const DutyRecordsView(), ids: 'D D');
      await expectOffered(tester, find.text('캡처로 옮겨오기'));
    });

    testWidgets('by the records of a month with nothing to compare it to', (
      tester,
    ) async {
      await open(
        tester,
        const DutyRecordsView(),
        ids: 'D D E E O O D D D E N N O O E E E O O D D D N N O O E E D O',
        size: const Size(390, 3000),
      );
      await expectOffered(tester, findText('지난달까지 채우면 견줄 수 있어요'));
    });
  });
}
