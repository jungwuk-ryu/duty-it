import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/pinned_duty_card.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:duty_it/app/widgets/warning_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

const _channel = MethodChannel('test/widgets');
const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

void main() {
  late DutySpaceFixture duty;
  late HomeWidgetService service;
  late FakeFirebaseAuth auth;
  late Directory directory;

  /// What the phone was asked for, in order.
  late List<String> asked;
  late bool isBlocked;

  setUp(() {
    LocalBox.storageFactory = (_) => MemoryStorage();
    dotenv.testLoad(fileInput: 'server=https://example.test');
    auth = FakeFirebaseAuth()..signInAs('A');
    directory = Directory.systemTemp.createTempSync('duit-widgets-');
    asked = [];
    isBlocked = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method.contains('Notice')) asked.add(call.method);
      return switch (call.method) {
        'isNoticeBlocked' => isBlocked,
        'installed' => <Object?>[],
        _ => null,
      };
    });
    // The plugin numbers its permissions: 17 is the one for notifications.
    messenger.setMockMethodCallHandler(_permissions, (call) async {
      asked.add(call.method);
      return call.method == 'requestPermissions' ? {17: 1} : 1;
    });
  });

  tearDown(() async {
    Get.reset();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, null);
    messenger.setMockMethodCallHandler(_permissions, null);
    await auth.changes.close();
    dotenv.clean();
    directory.deleteSync(recursive: true);
  });

  /// The files are written outside of the test's own time, step by step. A busy
  /// machine takes longer over them than usual, so what they lead to is waited
  /// for with [until].
  Future<void> settle(WidgetTester tester, {bool Function()? until}) async {
    for (var turn = 0; turn < 15; turn++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    for (var turn = 0; turn < 500 && !(until?.call() ?? true); turn++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
  }

  Future<void> open(
    WidgetTester tester, {
    TargetPlatform platform = TargetPlatform.android,
    DutyRole role = DutyRole.nurse,
    String ids = 'D D E E O O N N O',
    double textScale = 1,
  }) async {
    duty = await DutySpaceFixture.open(ids: ids);
    duty.store
      ..saveSettings(DutySpaceSettings(role: role))
      ..saveTiming(commuteMinutes: 40, prepareMinutes: 60, earlyMinutes: 0);
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: platform,
          androidDirectory: () async => directory,
        ),
        auth: auth,
        box: box,
        loadSchedule: (_) async => null,
        canPresent: () => false,
        logEvent: (_, _) {},
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ),
      permanent: true,
    );
    await settle(tester);
    await pumpDutyPage(
      tester,
      const HomeWidgetSettingsView(),
      size: const Size(390, 2600),
      textScale: textScale,
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    // A snack bar goes only while there is something to draw it.
    for (var second = 0; second < 10; second++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpWidget(const SizedBox());
    await Get.delete<HomeWidgetService>(force: true);
    closeDutySpace();
  }

  Finder inCard(Finder finder) =>
      find.descendant(of: find.byType(PinnedDutyCard), matching: finder);
  bool isOn(WidgetTester tester) => tester
      .widget<AppToggleButton>(inCard(find.byType(AppToggleButton)))
      .checked;
  // Null until it is written, which takes longer on a busy machine.
  Object? pins() {
    final file = File('${directory.path}/settings.json');
    if (!file.existsSync()) return null;
    return (jsonDecode(file.readAsStringSync()) as Map)['pinsDuty'];
  }

  testWidgets('the next duty is kept there from the switch on', (tester) async {
    await open(tester);
    expect(isOn(tester), isFalse);
    // The eighth is the second night.
    expect(inCard(find.text('나이트 23:00–07:00')), findsOneWidget);
    expect(inCard(find.text('12.8 화 · 22:20 출발')), findsOneWidget);

    await tester.tap(find.text('알림창에 근무 고정하기'));
    await settle(
      tester,
      until: () => findText('알림창에 근무를 고정했어요').evaluate().isNotEmpty,
    );
    expect(isOn(tester), isTrue);
    expect(pins(), isTrue);
    expect(asked, contains('requestPermissions'));
    expect(findText('알림창에 근무를 고정했어요'), findsOneWidget);
    expect(find.byType(WarningCard), findsNothing);

    asked.clear();
    await tester.tap(find.text('알림창에 근무 고정하기'));
    await settle(tester, until: () => !isOn(tester) && pins() == false);
    expect(isOn(tester), isFalse);
    expect(pins(), isFalse);
    expect(asked, isNot(contains('requestPermissions')));
    // It takes the place of what was said before.
    for (var turn = 0; turn < 4; turn++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(findText('고정을 껐어요'), findsOneWidget);
    expect(findText('알림창에 근무를 고정했어요'), findsNothing);
    await close(tester);
  });

  testWidgets('where the phone keeps it out, it says so until it does not', (
    tester,
  ) async {
    isBlocked = true;
    await open(tester);
    // Nobody asked for it yet.
    expect(find.byType(WarningCard), findsNothing);

    await tester.tap(find.text('알림창에 근무 고정하기'));
    await settle(
      tester,
      until: () => find.byType(WarningCard).evaluate().isNotEmpty,
    );
    expect(isOn(tester), isTrue);
    expect(findText('듀잇 알림이 꺼져 있어요'), findsOneWidget);
    expect(findText('알림창에 근무를 고정했어요'), findsNothing);

    await tester.tap(find.text('설정 열기'));
    await settle(tester, until: () => asked.last == 'openNoticeSettings');
    expect(asked.last, 'openNoticeSettings');

    // The person let it in there, and comes back.
    isBlocked = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(
      tester,
      until: () => find.byType(WarningCard).evaluate().isEmpty,
    );
    expect(find.byType(WarningCard), findsNothing);
    await close(tester);
  });

  testWidgets('the picture opens as the notice does', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    Finder letters() => find.descendant(
      of: find.byType(DutyNoticePreview),
      matching: find.byType(DutyLetterText),
    );
    // The duty itself.
    expect(letters(), findsOneWidget);

    await tester.tap(find.byType(DutyNoticePreview));
    await tester.pumpAndSettle();
    // N O, and five days nothing is entered for.
    expect(letters(), findsNWidgets(3));
    expect(
      inCard(find.textContaining('시작까지 11시간', findRichText: true)),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.byType(DutyNoticePreview)),
      isSemantics(
        label: '알림 미리보기',
        isButton: true,
        hasExpandedState: true,
        isExpanded: true,
        hasTapAction: true,
      ),
    );

    await tester.tap(find.byType(DutyNoticePreview));
    await tester.pumpAndSettle();
    expect(letters(), findsOneWidget);
    semantics.dispose();
    await close(tester);
  });

  testWidgets('without a duty ahead it says what is missing', (tester) async {
    await open(tester, ids: '');
    expect(inCard(find.text('근무표를 넣어 주세요')), findsOneWidget);
    expect(
      inCard(find.byIcon(Icons.keyboard_arrow_down_rounded)),
      findsNothing,
    );
    await close(tester);
  });

  testWidgets('it is for the rosters of Android phones', (tester) async {
    await open(tester, platform: TargetPlatform.iOS);
    expect(find.byType(PinnedDutyCard), findsNothing);
    await close(tester);
  });

  testWidgets('nobody without a roster is offered it, but may end it', (
    tester,
  ) async {
    await open(tester, role: DutyRole.student, ids: '');
    expect(find.byType(PinnedDutyCard), findsNothing);

    unawaited(service.setPinsDuty(true));
    // The switch follows the file, and the page looks at it only once.
    await settle(tester, until: () => service.pinsDuty.value);
    expect(pins(), isTrue);
    await tester.pumpWidget(const SizedBox());
    await pumpDutyPage(
      tester,
      const HomeWidgetSettingsView(),
      size: const Size(390, 2600),
    );
    final offer = find.text('알림창에 근무 고정하기');
    await settle(tester, until: () => offer.evaluate().isNotEmpty);
    await tester.tap(offer);
    await settle(tester, until: () => pins() == false);
    expect(pins(), isFalse);
    await close(tester);
  });

  testWidgets('large letters find room', (tester) async {
    isBlocked = true;
    await open(tester, textScale: 1.6);
    await tester.tap(find.text('알림창에 근무 고정하기'));
    await settle(
      tester,
      until: () => find.byType(WarningCard).evaluate().isNotEmpty,
    );
    expect(find.byType(WarningCard), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
