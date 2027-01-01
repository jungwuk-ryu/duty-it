import 'dart:async';

import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/views/notification_settings_view.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Notifications extends NotificationSettingsController {
  @override
  // The view fixture must not query device permissions or account APIs.
  // ignore: must_call_super
  void onInit() {}

  final calendar = false.obs;
  final opened = <NotificationFilterMode>[];
  final pending = <Completer<void>>[];

  @override
  AlarmSettings? get settings => AlarmSettings(calendar: calendar.value);

  @override
  Future<void> refreshSettings() async {}

  @override
  Future<void> toggleCalendarNoti() async {
    final saved = Completer<void>();
    pending.add(saved);
    await saved.future;
    calendar.toggle();
  }

  @override
  Future<void> openCustomFilter(NotificationFilterMode mode) async {
    opened.add(mode);
  }
}

void main() {
  late _Notifications controller;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    controller = Get.put<NotificationSettingsController>(
      _Notifications(),
    ) as _Notifications;
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const NotificationSettingsView(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a custom alert\'s conditions open once it has one', (
    tester,
  ) async {
    controller.subscriptions.assignAll(const [
      NotificationSubscription(
        id: 1,
        type: NotificationSubscriptionType.eventKeyword,
        keyword: '간호',
      ),
      NotificationSubscription(
        id: 2,
        type: NotificationSubscriptionType.eventKeyword,
        keyword: '학회',
      ),
    ]);
    await open(tester);

    await tester.tap(findText('조건 2개'));
    await tester.pump();
    expect(controller.opened, [NotificationFilterMode.event]);

    // The job alert has no condition yet, so its row is greyed out.
    final jobConditions = find.text('맞춤 알림 조건').last;
    await tester.ensureVisible(jobConditions);
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(jobConditions),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantics.dispose();
    await tester.tap(jobConditions);
    await tester.pump();
    expect(controller.opened, [NotificationFilterMode.event]);
  });

  testWidgets('a switch row shows its pending change and takes one tap', (
    tester,
  ) async {
    await open(tester);

    await tester.tap(find.text('캘린더 알림'));
    await tester.pump();
    expect(find.byType(CupertinoActivityIndicator), findsOneWidget);

    await tester.tap(find.text('캘린더 알림'));
    await tester.pump();
    expect(controller.pending, hasLength(1));

    controller.pending.single.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActivityIndicator), findsNothing);
    expect(controller.calendarNoti, isTrue);
  });

  testWidgets('volunteering has alerts of its own beside one bookmark switch', (
    tester,
  ) async {
    controller.subscriptions.assignAll(const [
      NotificationSubscription(
        id: 1,
        type: NotificationSubscriptionType.volunteerOrganization,
      ),
    ]);
    await open(tester);

    // Bookmarked events and programs are alarmed under one switch.
    expect(find.text('북마크 알림'), findsOneWidget);
    expect(find.text('북마크한 행사공고 알림'), findsNothing);

    final volunteer = find.text('봉사 맞춤 알림');
    await tester.ensureVisible(volunteer);
    await tester.pumpAndSettle();
    expect(volunteer, findsOneWidget);
    await tester.tap(findText('조건 1개'));
    await tester.pump();
    expect(controller.opened, [NotificationFilterMode.volunteer]);
  });
}
