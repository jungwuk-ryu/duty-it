import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/settings/widgets/calendar_apps_sheet.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/numbered_step.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_device_calendar.dart';
import '../../../helpers/shown_text.dart';

const _icloud = Calendar(
  id: 'home',
  name: '집',
  readOnly: false,
  accountName: 'iCloud',
  accountType: 'calDAV',
);
const _naver = Calendar(
  id: 'naver',
  name: '내 캘린더',
  readOnly: false,
  accountName: 'caldav.calendar.naver.com',
  accountType: 'calDAV',
);
const _gmail = Calendar(
  id: 'gmail',
  name: 'nurse@gmail.com',
  readOnly: false,
  accountName: '내 계정',
  accountType: 'calDAV',
);
const _googleOnAndroid = Calendar(
  id: '3',
  name: '근무',
  readOnly: false,
  accountName: 'nurse@example.com',
  accountType: 'com.google',
);

class _Phone extends CalendarService {
  _Phone(FakeDeviceCalendar plugin) : super(plugin: plugin);

  int opened = 0;
  bool isSamsung = false;

  @override
  Future<bool> isGalaxy() async => isSamsung;

  @override
  Future<void> openAccounts() async => opened++;
}

void main() {
  late FakeDeviceCalendar plugin;
  late _Phone phone;

  setUp(() {
    Get.testMode = true;
    plugin = FakeDeviceCalendar()..calendars = const [_icloud];
    phone = Get.put<CalendarService>(_Phone(plugin)) as _Phone;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    Get.reset();
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    late BuildContext page;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          // As in main.dart: the snack bars sit on an overlay of their own.
          child: Overlay(
            initialEntries: [OverlayEntry(builder: (_) => child!)],
          ),
        ),
        home: Builder(
          builder: (context) {
            page = context;
            return const Scaffold();
          },
        ),
      ),
    );
    unawaited(CalendarAppsSheet.show(page));
    await tester.pumpAndSettle();
  }

  final onIPhone = TargetPlatformVariant.only(TargetPlatform.iOS);
  final onAndroid = TargetPlatformVariant.only(TargetPlatform.android);
  final ready = find.byIcon(Icons.check_circle_rounded);

  testWidgets('an iPhone has its own, and is told how to get the others', (
    tester,
  ) async {
    await open(tester);
    expect(ready, findsOneWidget);
    expect(find.text('삼성 캘린더'), findsNothing);
    expect(find.byType(NumberedStep), findsNothing);

    // One at a time.
    await tester.tap(find.text('네이버 캘린더'));
    await tester.pumpAndSettle();
    expect(find.byType(NumberedStep), findsNWidgets(4));
    expect(find.text(CalendarAppGuide.naverServer), findsOneWidget);
    await tester.tap(find.text('구글 캘린더'));
    await tester.pumpAndSettle();
    expect(find.text(CalendarAppGuide.naverServer), findsNothing);
    expect(find.byType(NumberedStep), findsNWidgets(3));

    await tester.tap(find.byType(AppNormalButton));
    expect(phone.opened, 1);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  }, variant: onIPhone);

  testWidgets('the address does not have to be typed', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await open(tester);
    await tester.tap(find.text('네이버 캘린더'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('복사'));
    await tester.pumpAndSettle();
    expect(copied, 'caldav.calendar.naver.com');
    expect(findText('서버 주소를 복사했어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }, variant: onIPhone);

  testWidgets('sees that one was joined in the settings', (tester) async {
    await open(tester);
    await tester.tap(find.text('네이버 캘린더'));
    await tester.pumpAndSettle();
    final before = phone.revision.value;

    plugin.calendars = const [_icloud, _naver, _gmail];
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(ready, findsNWidgets(3));
    expect(find.byType(NumberedStep), findsNothing);
    expect(phone.revision.value, greaterThan(before));
  }, variant: onIPhone);

  testWidgets('a phone that is no Galaxy is not told of its calendar', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('삼성 캘린더'), findsNothing);
    expect(find.text('구글 캘린더'), findsOneWidget);
    expect(ready, findsNothing);
    await tester.tap(find.text('구글 캘린더'));
    await tester.pumpAndSettle();
    expect(find.byType(NumberedStep), findsNWidgets(2));
  }, variant: onAndroid);

  testWidgets('a Galaxy has those that keep their days on the phone', (
    tester,
  ) async {
    phone.isSamsung = true;
    plugin.calendars = const [_googleOnAndroid];
    await open(tester);
    expect(find.text('애플 캘린더'), findsNothing);
    expect(ready, findsNWidgets(2));
    await tester.tap(find.text('네이버 캘린더'));
    await tester.pumpAndSettle();
    // There is no way yet, and none is made up.
    expect(find.byType(NumberedStep), findsNothing);
    expect(findTextContaining('아직 가져오지 못해요'), findsOneWidget);
  }, variant: onAndroid);

  testWidgets('claims nothing before the phone lets us look', (tester) async {
    plugin.permission = CalendarPermissionStatus.denied;
    await open(tester);
    expect(ready, findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: onIPhone);

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(390, 844), 2.0),
    (Size(1180, 820), 1.0),
  ]) {
    testWidgets('fits a window of $size at $scale', (tester) async {
      await open(tester, size: size, textScale: scale);
      await tester.ensureVisible(find.text('네이버 캘린더'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('네이버 캘린더'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byType(AppNormalButton));
      expect(tester.takeException(), isNull);
    }, variant: onIPhone);
  }

  test('words the way as the system does', () {
    List<String> way(CalendarApp app, String version) => CalendarAppGuide.steps(
      app,
      platform: TargetPlatform.iOS,
      systemVersion: version,
    );
    for (final version in ['Version 27.2 (Build 24B8117)', 'Version 26.0']) {
      final steps = way(CalendarApp.naver, version);
      expect(steps[0], contains('‘앱’ › ‘캘린더’ › ‘캘린더 계정’'));
      expect(steps[1], contains('‘목록에서 선택’'));
      expect(steps[2], contains('‘다른 계정 추가’ › ‘CalDAV 계정’'));
    }
    final before = way(CalendarApp.naver, 'Version 18.2 (Build 22C152)');
    expect(before[0], contains('‘앱’ › ‘캘린더’ › ‘계정’'));
    expect(before[1], isNot(contains('목록')));
    expect(before[2], contains('‘기타’ › ‘CalDAV 계정 추가’'));
    final old = way(CalendarApp.naver, 'Version 17.7 (Build 21H16)');
    expect(old[0], contains('설정에서 ‘캘린더’ › ‘계정’'));
    for (final app in CalendarApp.on(TargetPlatform.iOS)) {
      expect(way(app, '').isEmpty, app == CalendarApp.apple);
    }
  });

  test('knows a calendar by its account', () {
    List<CalendarApp> of(Calendar calendar) => [
      for (final app in CalendarApp.values)
        if (app.holds(calendar)) app,
    ];
    expect(of(_icloud), [CalendarApp.apple]);
    expect(of(_naver), [CalendarApp.naver]);
    expect(of(_gmail), [CalendarApp.google]);
    expect(of(_googleOnAndroid), [CalendarApp.google]);
    expect(
      of(const Calendar(id: '9', name: '내 캘린더', readOnly: false)),
      isEmpty,
    );
  });
}
