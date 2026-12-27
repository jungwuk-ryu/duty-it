import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'duty_rosters.dart';
import 'fake_app_settings.dart';
import 'fake_firebase_auth.dart';

/// The phone's own calendar, and whether the system lets us read it.
class FakePhoneCalendar extends GetxService implements CalendarService {
  bool isAllowed = true;
  int checks = 0;

  @override
  final revision = 0.obs;

  @override
  Future<bool> checkPermission() async {
    checks++;
    return isAllowed;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The tabs, remembering which were asked for.
class FakeTabs extends GetxController implements MainViewController {
  final opened = <int>[];

  @override
  void changeTab(int index) => opened.add(index);

  @override
  void closeEndDrawer() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The calendar tab's months, each with the same [data].
class FakeMonths extends CalendarViewController {
  FakeMonths(DateTime day) : super(auth: FakeFirebaseAuth(), initialDate: day);

  CalendarMonthData data = const CalendarMonthData(settled: true);

  @override
  // Keeps no storage and follows no account.
  // ignore: must_call_super
  void onInit() {}

  @override
  Stream<CalendarMonthData> loadMonth(DateTime month) => Stream.value(data);
}

class _Guest extends GetxService implements AuthService {
  @override
  bool isLoggined() => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Home extends GetxController implements HomeViewController {
  final _notification = false.obs;
  @override
  HomeTab selectedTab = HomeTab.event;
  @override
  bool get hasNewNotification => _notification.value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The duty space with a roster in memory alone, at a time that stands still.
class DutySpaceFixture {
  DutySpaceFixture._(this.now);

  /// Korea's wall clock.
  DateTime now;

  late final DutyStore store;
  late final DutySpaceController space;
  late final FakeMonths calendar;
  final phoneCalendar = FakePhoneCalendar();
  final tabs = FakeTabs();
  final settings = FakeAppSettings();

  /// Opens the space at [now] for the roster [ids] stand for from [first] on.
  static Future<DutySpaceFixture> open({
    String now = '2026-12-08 12:00',
    String first = '2026-12-01',
    String ids = '',
    List<DutyType> types = const [],
  }) async {
    Get.testMode = true;
    final box = LocalBox.open(LocalBox.storageFactory('dutySpace'));
    await box.initStorage;
    final fixture = DutySpaceFixture._(dutyTime(now));
    DateTime clock() => fixture.now.subtract(const Duration(hours: 9));

    Get
      ..put<AppSettingsService>(fixture.settings)
      ..put<CalendarService>(fixture.phoneCalendar)
      ..put<AuthService>(_Guest())
      ..put<HomeViewController>(_Home())
      ..put<MainViewController>(fixture.tabs);
    fixture.calendar = FakeMonths(fixture.now);
    Get.put<CalendarViewController>(fixture.calendar);
    fixture.store = Get.put(DutyStore(box: box, now: clock));
    types.forEach(fixture.store.saveType);
    fixture.fill(first, ids);
    fixture.space = Get.put(DutySpaceController(clock: clock));
    return fixture;
  }

  /// Puts duties in from [first] on, `-` where there is none.
  void fill(String first, String ids) {
    if (ids.trim().isEmpty) return;
    store.setDuties({
      for (final MapEntry(key: day, value: entry) in dutyRoster(
        first,
        ids,
      ).days.entries)
        day: entry.typeId,
    });
  }

  String? dutyOn(String day) => store.roster.value.dayOf(dutyDate(day)).typeId;

  DateTime get today => AppUtils.calendarDay(now);
}

/// Puts everything of a [DutySpaceFixture] away.
void closeDutySpace() {
  Get
    ..deleteAll(force: true)
    ..reset();
}

/// Taps what may be further down the page.
Future<void> tapDown(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Shows [page] on a phone's screen, with no motion to wait for.
Future<void> pumpDutyPage(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool isDark = false,
  bool settles = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: page),
      // As in main.dart: the snack bars sit on an overlay above the navigator.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Overlay(initialEntries: [OverlayEntry(builder: (_) => child!)]),
      ),
    ),
  );
  if (settles) await tester.pumpAndSettle();
}
