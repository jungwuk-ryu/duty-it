import 'package:duty_it/app/modules/account/controllers/account_view_controller.dart';
import 'package:duty_it/app/modules/account/views/account_view.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/modules/settings/views/notification_settings_view.dart';
import 'package:duty_it/app/modules/settings/views/settings_view.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Settings extends SettingsViewController {
  @override
  // The layout fixture must not query device permissions or account APIs.
  // ignore: must_call_super
  void onInit() {}
  final include = false.obs;
  @override
  bool get canManageNotifications => true;
  @override
  bool get includeDeviceEvents => include.value;
}

class _Notifications extends NotificationSettingsController {
  @override
  // The layout fixture supplies settings without starting production requests.
  // ignore: must_call_super
  void onInit() {}
  @override
  AlarmSettings? get settings => const AlarmSettings();
}

class _Account extends GetxController implements AccountViewController {
  final name = '듀잇'.obs;
  final email = 'review@example.test'.obs;
  @override
  String get providerName => 'Google';
  @override
  String getUserName() => name.value;
  @override
  String getAccountId() => email.value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<SettingsViewController>(_Settings());
    Get.put<NotificationSettingsController>(_Notifications());
    Get.put<AccountViewController>(_Account());
  });
  tearDown(Get.reset);

  for (final (title, page) in <(String, Widget)>[
    ('앱 설정', const SettingsView()),
    ('계정 설정', const AccountView()),
    ('알림 설정', const NotificationSettingsView()),
  ]) {
    for (final (size, edge, dark) in <(Size, String?, bool)>[
      (const Size(390, 844), null, false),
      (const Size(466, 678), 'left', true),
      (const Size(466, 678), 'right', false),
      (const Size(1280, 800), null, true),
      (const Size(568, 320), null, false),
    ]) {
      testWidgets(
        '$title has one glass back control, pinned title and safe content at $size / $edge',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            GetMaterialApp(
              theme: dark ? AppTheme.dark : AppTheme.light,
              builder: (_, child) => DuoLayoutScope(
                data: DuoLayoutData(isDuo: edge != null, verticalBarEdge: edge),
                child: child!,
              ),
              home: Scaffold(
                body: TextButton(
                  onPressed: () => Get.to(() => page),
                  child: const Text('열기'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('열기'));
          await tester.pumpAndSettle();
          // A settings page has no trailing action: no empty glass pill/rail.
          expect(find.byType(DuitAppBarActions), findsOneWidget);
          final header = find.descendant(
            of: find.byType(AppBar),
            matching: find.text(title),
          );
          expect(header, findsOneWidget);
          final top = tester.getTopLeft(header).dy;
          final body = tester.getRect(find.byType(AdaptiveContent));
          expect(body.left, greaterThanOrEqualTo(edge == 'left' ? 72 : 0));
          expect(
            body.right,
            lessThanOrEqualTo(size.width - (edge == 'right' ? 72 : 0)),
          );
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -240),
          );
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(header).dy, top);
          expect(find.byTooltip('뒤로 가기').hitTestable(), findsOneWidget);
          await tester.tap(find.byTooltip('뒤로 가기'));
          await tester.pumpAndSettle();
          expect(find.text('열기'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
