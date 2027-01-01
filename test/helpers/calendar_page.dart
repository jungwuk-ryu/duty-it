import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fake_app_settings.dart';
import 'fake_firebase_auth.dart';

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

/// A calendar whose months all hold the same [data].
class CalendarOfOneKind extends CalendarViewController {
  CalendarOfOneKind(DateTime date)
    : super(auth: FakeFirebaseAuth(), initialDate: date);

  @override
  // The fixture keeps no storage and follows no account.
  // ignore: must_call_super
  void onInit() {}

  CalendarMonthData data = const CalendarMonthData(settled: true);

  @override
  Stream<CalendarMonthData> loadMonth(DateTime month) => Stream.value(data);
}

/// What the calendar's page needs before anybody has said what they do, with
/// [date] chosen. Gone after the test with [Get.reset].
CalendarOfOneKind openCalendarPage(DateTime date) {
  Get.testMode = true;
  addTearDown(Get.reset);
  Get.put<AppSettingsService>(FakeAppSettings());
  Get.put<CalendarService>(_DeviceCalendar());
  Get.put<AuthService>(_Auth());
  Get.put<HomeViewController>(_Home());
  Get.put<MainViewController>(_Main());
  final calendar = CalendarOfOneKind(date);
  Get.put<CalendarViewController>(calendar);
  return calendar;
}
