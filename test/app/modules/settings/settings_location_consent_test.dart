import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/modules/settings/views/settings_view.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_app_settings.dart';
import '../../../helpers/shown_text.dart';

class _Settings extends SettingsViewController {
  @override
  // The fixture must not query device permissions or account APIs.
  // ignore: must_call_super
  void onInit() {}
  // Each Obx on the page needs something to follow.
  final name = RxnString();
  final include = true.obs;
  final theme = ThemeMode.light.obs;
  final signedIn = false.obs;
  @override
  bool get isSignedIn => signedIn.value;
  @override
  String? get accountName => name.value;
  @override
  String? get accountEmail => null;
  @override
  bool get includeDeviceEvents => include.value;
  @override
  ThemeMode get themeMode => theme.value;
}

/// The phone is never asked here: consent comes before the place.
class _Phone implements NearbyLocationSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('The phone was asked for its place.');
}

void main() {
  late FakeSetting<String> consent;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    consent = FakeSetting('');
    Get.put(
      NearbyLocationService(
        source: _Phone(),
        consent: consent,
        now: () => DateTime(2026, 12, 20, 9),
      ),
    );
    Get.put<SettingsViewController>(_Settings());
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        // As in main.dart: the app's snackbars sit on an overlay above the
        // navigator.
        builder: (_, child) => DuoLayoutScope(
          data: const DuoLayoutData(),
          child: Overlay(
            initialEntries: [OverlayEntry(builder: (_) => child!)],
          ),
        ),
        home: const SettingsView(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // The glass app bar keeps a ticker going under a sheet or dialog, so
  // these wait out the transitions rather than for every frame to stop.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// Lets the confirmation snackbar show for its time and slide away.
  Future<void> waitOutSnackbar(WidgetTester tester) async {
    expect(find.byType(GetSnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.byType(GetSnackBar), findsNothing);
  }

  testWidgets('agreeing in settings asks with the terms first', (tester) async {
    await open(tester);
    expect(find.text('위치기반서비스 이용약관'), findsOneWidget);
    expect(findText('내 주변 공고를 보려면 동의가 필요해요'), findsOneWidget);

    await tester.tap(find.text('위치 정보 이용'));
    await settle(tester);
    // From settings agreeing only records it; there is no list to go to.
    expect(find.text('동의하고 내 주변 보기'), findsNothing);
    expect(find.text('[필수]'), findsOneWidget);

    await tester.tap(find.text('다음에 할게요'));
    await settle(tester);
    expect(consent.value, isEmpty);

    await tester.tap(find.text('위치 정보 이용'));
    await settle(tester);
    await tester.tap(find.text('동의하기'));
    await settle(tester);
    expect(
      consent.value,
      startsWith('v${NearbyLocationService.termsVersion} '),
    );
    expect(findText('내 주변 공고의 거리 계산에 써요'), findsOneWidget);
    await waitOutSnackbar(tester);
  });

  testWidgets('withdrawing asks once, then forgets the consent', (
    tester,
  ) async {
    Get.find<NearbyLocationService>().giveConsent();
    await open(tester);
    expect(findText('내 주변 공고의 거리 계산에 써요'), findsOneWidget);

    await tester.tap(find.text('위치 정보 이용'));
    await settle(tester);
    await tester.tap(find.text('취소'));
    await settle(tester);
    expect(Get.find<NearbyLocationService>().hasConsent, isTrue);

    await tester.tap(find.text('위치 정보 이용'));
    await settle(tester);
    await tester.tap(find.text('철회'));
    await settle(tester);
    expect(consent.value, isEmpty);
    expect(findText('내 주변 공고를 보려면 동의가 필요해요'), findsOneWidget);
    await waitOutSnackbar(tester);
  });
}
