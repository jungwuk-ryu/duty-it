import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/shown_text.dart';

JobPosting _job(int id, {required int closes}) => JobPosting(
  id: id,
  title: '병동 간호사 $id',
  expiresAt: DateTime(2026, 8, closes, 12),
);

class _DeviceCalendar extends GetxService implements CalendarService {
  @override
  final revision = 0.obs;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends GetxService implements AuthService {
  final _signedIn = false.obs;
  @override
  bool isLoggined() => _signedIn.value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Home extends GetxController implements HomeViewController {
  final _notification = false.obs;
  @override
  bool get hasNewNotification => _notification.value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Main extends GetxController implements MainViewController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Calendar extends CalendarViewController {
  _Calendar()
    : super(auth: FakeFirebaseAuth(), initialDate: DateTime(2026, 8, 15));

  @override
  // The fixture keeps no storage and follows no account.
  // ignore: must_call_super
  void onInit() {}

  CalendarMonthData data = const CalendarMonthData(settled: true);

  @override
  Stream<CalendarMonthData> loadMonth(DateTime month) => Stream.value(data);
}

void main() {
  late _Calendar calendar;
  final onCalendar = true.obs;

  setUp(() {
    Get.testMode = true;
    Get.put<AppSettingsService>(FakeAppSettings());
    Get.put<CalendarService>(_DeviceCalendar());
    Get.put<AuthService>(_Auth());
    Get.put<HomeViewController>(_Home());
    Get.put<MainViewController>(_Main());
    calendar = _Calendar();
    Get.put<CalendarViewController>(calendar);
    onCalendar.value = true;
  });
  tearDown(Get.reset);

  /// The calendar's tab, which is taken down while another one shows.
  Future<void> show(
    WidgetTester tester, {
    double height = 900,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = Size(400, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: theme,
        home: Scaffold(
          body: Obx(
            () => AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              // Without a key, as in the main view, two calendars can show at
              // once while one fades out.
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: onCalendar.value
                  ? const CalendarView(key: ValueKey('calendar'))
                  : const Text('홈', key: ValueKey('home')),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goTo(WidgetTester tester, {required bool calendar}) async {
    onCalendar.value = calendar;
    await tester.pumpAndSettle();
  }

  DateTime monthOnScreen(WidgetTester tester) =>
      tester.widget<CustomCalendar>(find.byType(CustomCalendar)).date;

  testWidgets('coming back to the calendar finds it on the month it was left', (
    tester,
  ) async {
    await show(tester);
    expect(monthOnScreen(tester), DateTime(2026, 8));
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(monthOnScreen(tester), DateTime(2026, 9));

    await goTo(tester, calendar: false);
    await goTo(tester, calendar: true);

    // The month under the title is the one it names.
    expect(calendar.currentDate, DateTime(2026, 9));
    expect(monthOnScreen(tester), DateTime(2026, 9));
  });

  testWidgets('the calendar opens again while it still fades out', (
    tester,
  ) async {
    await show(tester);
    onCalendar.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    onCalendar.value = true;
    await tester.pump();
    expect(find.byType(CalendarView), findsNWidgets(2));

    calendar.showDay(DateTime(2026, 12, 24));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(calendar.currentDate, DateTime(2026, 12));
    expect(monthOnScreen(tester), DateTime(2026, 12));
  });

  testWidgets(
    'a widget opens its day over the month the calendar was left on',
    (tester) async {
      await show(tester);
      calendar.showDay(DateTime(2026, 11, 3), animate: false);
      await tester.pumpAndSettle();
      await goTo(tester, calendar: false);

      calendar.openFor(bookmarksOnly: false, day: DateTime(2026, 8, 20));
      await goTo(tester, calendar: true);

      expect(calendar.currentDate, DateTime(2026, 8));
      expect(calendar.selectedDay, DateTime.utc(2026, 8, 20));
      expect(monthOnScreen(tester), DateTime(2026, 8));
    },
  );

  testWidgets('the way back to today stays on screen in the largest text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('8월'), findsOneWidget);
    expect(tester.getRect(find.text('오늘')).right, lessThan(400));
  });

  for (final (what, button, data) in [
    (
      'a month that did not load',
      '다시 시도',
      const CalendarMonthData(settled: true, failed: true),
    ),
    (
      'a free day',
      '다음 일정 20일 (목)',
      CalendarMonthData(jobs: [_job(1, closes: 20)], settled: true),
    ),
    (
      'a day with many postings',
      '1개 더 보기',
      CalendarMonthData(
        jobs: [for (var id = 1; id <= 4; id++) _job(id, closes: 15)],
        settled: true,
      ),
    ),
  ]) {
    testWidgets("the buttons over $what are in the app's font", (tester) async {
      calendar.data = data;
      // Tall enough for the day's list to show down to its button.
      await show(tester, height: 1800, theme: AppTheme.light);

      for (final label in ['오늘', button]) {
        expect(fontOf(tester, find.text(label)), FontFamily.pretendard);
      }
    });
  }

  testWidgets("the years and months to pick are in the app's font", (
    tester,
  ) async {
    await show(tester, theme: AppTheme.light);
    calendar.showDateSelectionBottomModal();
    await tester.pumpAndSettle();

    for (final label in ['2026년', '9월']) {
      expect(fontOf(tester, find.text(label)), FontFamily.pretendard);
    }
  });

  testWidgets('the years and months to pick stay whole in larger text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester, theme: AppTheme.light);
    calendar.showDateSelectionBottomModal();
    await tester.pumpAndSettle();

    for (final label in ['2026년', '9월']) {
      expect(drawnWhole(tester, find.text(label)), isTrue, reason: label);
    }
    // Nor shrunk to a row for smaller text.
    expect(tester.getRect(find.text('9월')).height, greaterThan(60));
  });

  testWidgets("a month that did not load says so beside the device's events", (
    tester,
  ) async {
    calendar.data = CalendarMonthData(
      deviceEvents: [
        dcp.Event(
          eventId: 'device-1',
          instanceId: 'device-1',
          calendarId: 'personal',
          title: '치과',
          startDate: DateTime(2026, 8, 20, 10),
          endDate: DateTime(2026, 8, 20, 11),
          isAllDay: false,
          availability: dcp.EventAvailability.busy,
          status: dcp.EventStatus.confirmed,
          isRecurring: false,
        ),
      ],
      settled: true,
      failed: true,
    );
    await show(tester);

    expect(calendar.selectedDay, DateTime.utc(2026, 8, 15));
    expect(find.text('일정을 불러오지 못했어요'), findsOneWidget);
    expect(find.text('일정 없음'), findsNothing);

    calendar.selectDay(DateTime(2026, 8, 20));
    await tester.pumpAndSettle();
    expect(find.text('치과'), findsWidgets);
  });
}
