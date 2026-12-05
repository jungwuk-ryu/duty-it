// ignore_for_file: depend_on_referenced_packages

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_event.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_event_card.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _Auth extends AuthService {
  @override
  // The fixture supplies a guest without production storage or providers.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => false;
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  @override
  Future<void> increaseViewCount(int eventId) async {}

  @override
  Future<RequestResult<EventDetail>> getEventDetail(int eventId) async =>
      RequestSuccess(
        EventDetail(event: _event, status: 'RECRUITING', viewCount: 0),
      );
}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final calls = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    calls.add(url);
    return true;
  }
}

const _event = Event(
  id: 7,
  title: '성탄 봉사자 모집',
  uri: 'https://organizer.example/events/7',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const analytics = MethodChannel('plugins.flutter.io/firebase_analytics');
  late UrlLauncherPlatform previousLauncher;
  late _Launcher launcher;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(analytics, (_) async => null);
  });
  setUp(() {
    Get.reset();
    Get.testMode = true;
    previousLauncher = UrlLauncherPlatform.instance;
    launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    Get.put<AuthService>(_Auth());
    Get.put<ApiClient>(_Api());
  });
  tearDown(() {
    UrlLauncherPlatform.instance = previousLauncher;
    Get.reset();
  });

  testWidgets('a Duit event opens its page rather than its link', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CustomCalendarEventCard(
            CalendarEvent(
              title: _event.title,
              startDate: DateTime(2026, 12, 12, 15),
              endDate: DateTime(2026, 12, 12, 17),
              color: AppColors.cal2,
              url: _event.uri,
              event: _event,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(CustomCalendarEventCard));
    await tester.pumpAndSettle();

    expect(find.byType(EventDetailView), findsOneWidget);
    expect(Get.currentRoute, '/events/7');
    expect(launcher.calls, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
