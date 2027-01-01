import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/modules/start/views/welcome_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:get/get.dart';

/// Starts the app over after a sign-out, and where it asks its first question.
/// Otherwise it starts on its main page: see main.dart.
class SplashViewController extends GetxController {
  static final List<String> storageBoxNames = List.unmodifiable([
    AppSettingsService.storageBoxName,
    AuthService.storageBoxName,
    SearchFilterService.storageBoxName,
    JobFilterService.storageBoxName,
    VolunteerFilterService.storageBoxName,
    HomeViewCache.boxName,
    CalendarService.registeredEventsBoxName,
    EventTypeCatalogService.storageBoxName,
  ]);

  @override
  void onReady() async {
    super.onReady();
    final arguments = Get.arguments;

    await Future.wait(storageBoxNames.map(LocalBox.init));
    // The app may have been started out of sight long ago. What was changed on
    // another device since came in without it: see DuitWakeCourier.swift.
    if (WakeKeeper.isBuiltIn) await LocalBox(DutyRecords.boxName).refresh();
    final first = FirstStart.current;
    await first?.look(storageBoxNames);
    if (isClosed) return;

    Get.offAllNamed(Routes.MAIN, arguments: arguments);
    // Nobody has a session that ended on their very first page, but if they
    // did, the main page would tell of it.
    if (arguments == null && (first?.isAsking.value ?? false)) {
      WelcomeView.open();
    }
  }
}
