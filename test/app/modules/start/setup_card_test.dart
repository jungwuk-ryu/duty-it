import 'dart:async';

import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/start/widgets/setup_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_offer_card.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

const _widgets = MethodChannel('test/setup_widgets');
const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');

/// Four nights and eleven days off.
const _november =
    'D D E O O N N O O D D E E O O D D N N O O E E D O O D D E O ';
const _december =
    'D D E O O N N O O D D E E O O D D N N O O E E D O O D D E O N';

/// What is worth setting up once a roster is in, on the page of the roster at
/// noon of the 8th of December 2026.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late DutySpaceFixture duty;
  late FakeWakePhone phone;
  late List<Object?> installed;
  late int openedSettings;

  setUp(() {
    installed = [];
    openedSettings = 0;
    messenger
      ..setMockMethodCallHandler(
        _widgets,
        (call) async => call.method == 'installed' ? installed : null,
      )
      ..setMockMethodCallHandler(_permissions, (call) async {
        if (call.method == 'openAppSettings') openedSettings++;
        return true;
      });
  });

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(_widgets, null)
      ..setMockMethodCallHandler(_permissions, null);
  });

  Future<HomeWidgetService> putWidgets() async {
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    final service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _widgets,
          platform: TargetPlatform.iOS,
        ),
        auth: FakeFirebaseAuth(),
        box: box,
        loadSchedule: (_) async => null,
        canPresent: () => false,
        logEvent: (_, _) {},
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ),
      permanent: true,
    );
    service.markNavigationReady();
    return service;
  }

  /// [ids] are the duties from [first] on. A phone that is not [isAble] has
  /// no alarms and no widgets of ours, and nothing is known of friends.
  Future<void> open(
    WidgetTester tester, {
    String first = '2026-11-01',
    String ids = '$_november$_december',
    bool isAble = true,
    bool readsCalendar = false,
    bool offersCalendar = false,
    List<String> friends = const [],
    bool isSignedIn = true,
    DutySetup setup = const DutySetup(),
  }) async {
    phone = FakeWakePhone();
    if (isAble) {
      final space = await FriendSpace.open(
        names: friends,
        ids: '',
        wake: phone,
        isSignedIn: isSignedIn,
      );
      duty = space.duty;
    } else {
      duty = await DutySpaceFixture.open(ids: '');
    }
    duty.phoneCalendar.isAllowed = readsCalendar;
    if (!offersCalendar) duty.store.hidePhoneOffer();
    duty.store
      ..saveSettings(const DutySpaceSettings(role: DutyRole.nurse))
      ..saveTiming(commuteMinutes: 40, prepareMinutes: 60, earlyMinutes: 0)
      ..saveSetup(setup);
    if (ids.isNotEmpty) duty.fill(first, ids);
    await duty.space.deviceCalendar.checkAccess();
    if (isAble) {
      phone.watch.start();
      await putWidgets();
    }
    await tester.pump(const Duration(seconds: 1));
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(700, 2400),
      routes: [GetPage(name: '/home-widgets', page: () => const Text('위젯 화면'))],
    );
  }

  void setting(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await body(tester);
          expect(tester.takeException(), isNull);
        } finally {
          // A snack bar takes its time to leave.
          for (var second = 0; second < 10; second++) {
            await tester.pump(const Duration(seconds: 1));
          }
          await tester.pumpWidget(const SizedBox());
          closeDutySpace();
          phone.watch.stop();
          debugDefaultTargetPlatformOverride = null;
        }
      });

  Finder onCard(String text) =>
      find.descendant(of: find.byType(SetupCard), matching: findText(text));

  /// The step on the card, and how many are said to be done.
  void expectStep(String title, {required int done, int of = 6}) {
    expect(onCard(title), findsOneWidget);
    expect(find.bySemanticsLabel('$of개 가운데 $done개 했어요'), findsOneWidget);
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(onCard(label));
    await tester.pumpAndSettle();
  }

  DutySetup kept() => DutySetup.fromValue(
    duty.store.box.read<Map<String, dynamic>>('local/setup')!,
  );

  void expectGone() => expect(onCard('나중에'), findsNothing);

  setting('waits until more than a try is in', (tester) async {
    await open(tester, ids: '');
    expect(find.byType(FirstRosterCard), findsOneWidget);
    expect(find.byType(SetupCard), findsNothing);
    duty.fill('2026-12-01', _december);
    await tester.pumpAndSettle();
    expect(find.byType(FirstRosterCard), findsNothing);
    expectStep('출근 알람 맞추기', done: 1, of: 5);
  });

  setting('offers one thing after the other, and then no more', (tester) async {
    await open(tester);
    expectStep('11월 돌아보기', done: 1);
    expect(onCard('나이트 4번, 쉰 날 11일을 벌써 세어 뒀어요'), findsOneWidget);
    for (final title in ['출근 알람 맞추기', '홈·잠금 화면에 놓기', '약속도 같이 보기', '친구 부르기']) {
      await press(tester, '나중에');
      expectStep(title, done: 1);
    }
    expect(findTextContaining('언제든'), findsNothing);
    await press(tester, '나중에');
    expectGone();
    expect(findText('앱 설정에서 언제든 할 수 있어요'), findsOneWidget);
    expect(kept().isOver, isTrue);
    // Nor are the alarms offered once more.
    expect(find.byType(WakeOfferCard), findsNothing);
  });

  setting('leads back to the month gone by', (tester) async {
    await open(tester);
    await press(tester, '보기');
    expect(duty.tabs.opened, [MainViewController.dutyRecords]);
    expect(duty.calendar.currentDate, DateTime(2026, 11));
    expect(duty.space.isYearly.value, isFalse);
    expectStep('출근 알람 맞추기', done: 2);
  });

  setting('has nothing to look back on in a month with gaps', (tester) async {
    await open(tester, first: '2026-11-02', ids: '$_november$_december');
    expectStep('출근 알람 맞추기', done: 1, of: 5);
  });

  setting('goes on once the alarms ring here', (tester) async {
    await open(tester, setup: const DutySetup(done: {SetupStep.records}));
    await press(tester, '맞추기');
    expect(find.byType(WakeSheet), findsOneWidget);
    // Asked for once is enough.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(duty.wake.isOn.value, isTrue);
    Navigator.of(tester.element(find.byType(WakeSheet))).pop();
    await tester.pumpAndSettle();
    expectStep('홈·잠금 화면에 놓기', done: 3);

    // Turned off again they are no reason to start over.
    unawaited(duty.wake.turnOff());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expectStep('홈·잠금 화면에 놓기', done: 3);
  });

  setting('looks whether a widget was put on the home screen', (tester) async {
    await open(
      tester,
      setup: const DutySetup(putOff: {SetupStep.records, SetupStep.alarm}),
    );
    expectStep('홈·잠금 화면에 놓기', done: 1);
    await press(tester, '고르기');
    expect(find.text('위젯 화면'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    // Looking at them is not having one.
    expectStep('홈·잠금 화면에 놓기', done: 1);

    installed = [
      {'kind': 'duty', 'size': 'medium'},
    ];
    await HomeWidgetService.current!.refreshInstalled();
    await tester.pumpAndSettle();
    expectStep('약속도 같이 보기', done: 2);
  });

  group("the phone's calendar", () {
    const before = DutySetup(
      putOff: {SetupStep.records, SetupStep.alarm, SetupStep.widget},
    );

    setting('comes in with a yes', (tester) async {
      await open(tester, setup: before);
      expectStep('약속도 같이 보기', done: 1);
      await press(tester, '잇기');
      expect(duty.phoneCalendar.asked, 1);
      expect(findText('폰 캘린더를 이었어요. 약속이 근무 옆에 나와요'), findsOneWidget);
      expectStep('친구 부르기', done: 2);
    });

    setting('stays offered after a no', (tester) async {
      await open(tester, setup: before);
      duty.phoneCalendar.willAllow = false;
      await press(tester, '잇기');
      expect(openedSettings, 0);
      expectStep('약속도 같이 보기', done: 1);
      // The system does not ask a second time.
      await press(tester, '잇기');
      expect(openedSettings, 1);
    });

    setting('is not offered twice on one page', (tester) async {
      await open(tester, setup: before, offersCalendar: true);
      expect(find.byType(CalendarLine), findsOneWidget);
      expect(findText('약속도 같이 보기'), findsNothing);
      await tester.tap(find.byTooltip('다시 보지 않기'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarLine), findsNothing);
      expectStep('약속도 같이 보기', done: 1);
    });

    setting('was there before', (tester) async {
      await open(tester, setup: before, readsCalendar: true);
      expectStep('친구 부르기', done: 2);
    });
  });

  group('friends', () {
    const before = DutySetup(
      putOff: {
        SetupStep.records,
        SetupStep.alarm,
        SetupStep.widget,
        SetupStep.appointments,
      },
    );

    setting('are called from here with an account', (tester) async {
      await open(tester, setup: before);
      await press(tester, '부르기');
      expect(find.byType(AddFriendSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(AddFriendSheet))).pop();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    });

    setting('have a page that tells a guest what for', (tester) async {
      await open(tester, setup: before, isSignedIn: false);
      await press(tester, '부르기');
      expect(find.byType(AddFriendSheet), findsNothing);
      expect(duty.tabs.opened, [MainViewController.dutyFriends]);
    });

    setting('are there already', (tester) async {
      await open(tester, setup: before, friends: ['김서연']);
      expectGone();
      expect(kept().done, contains(SetupStep.friends));
    });

    setting('put off last are found on their page', (tester) async {
      await open(
        tester,
        setup: const DutySetup(
          done: {
            SetupStep.records,
            SetupStep.alarm,
            SetupStep.widget,
            SetupStep.appointments,
          },
        ),
      );
      expectStep('친구 부르기', done: 5);
      await press(tester, '나중에');
      expect(findText('‘함께’ 탭에서 언제든 부를 수 있어요'), findsOneWidget);
    });
  });

  setting('is sent away at once, and called back', (tester) async {
    await open(tester);
    await press(tester, '나중에');
    await tester.tap(find.bySemanticsLabel('시작 준비 닫기'));
    await tester.pumpAndSettle();
    expectGone();
    expect(kept().isOver, isTrue);
    expect(duty.wake.isSettled.value, isTrue);
    expect(find.byType(WakeOfferCard), findsNothing);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expectStep('출근 알람 맞추기', done: 1);
    expect(kept().isOver, isFalse);
    expect(duty.wake.isSettled.value, isFalse);
  });

  setting('offers only what the phone can do', (tester) async {
    await open(tester, isAble: false, ids: '', first: '2026-12-01');
    duty.fill('2026-12-01', _december);
    await tester.pumpAndSettle();
    expectStep('약속도 같이 보기', done: 1, of: 2);
    await press(tester, '나중에');
    expectGone();
    expect(kept().isOver, isTrue);
  });

  setting('stays out of the way with nothing to offer', (tester) async {
    await open(
      tester,
      isAble: false,
      readsCalendar: true,
      ids: _december,
      first: '2026-12-01',
    );
    expectGone();
    // It has not been asked anything yet, so what comes later is offered.
    expect(kept().isOver, isFalse);
    expect(kept().done, {SetupStep.appointments});
  });

  setting('makes room for the brush', (tester) async {
    await open(tester);
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(find.byType(SetupCard), findsNothing);
    duty.space.stopPainting();
    await tester.pumpAndSettle();
    expectStep('11월 돌아보기', done: 1);
  });

  test('is kept as it was', () {
    const setup = DutySetup(
      done: {SetupStep.records},
      putOff: {SetupStep.widget, SetupStep.friends},
      isOver: true,
    );
    final read = DutySetup.fromValue(setup.toValue());
    expect(read.done, setup.done);
    expect(read.putOff, setup.putOff);
    expect(read.isOver, isTrue);

    // From another version, or not from us at all.
    final odd = DutySetup.fromValue(const {
      'done': ['later', 3, 'alarm'],
      'putOff': 'widget',
    });
    expect(odd.done, {SetupStep.alarm});
    expect(odd.putOff, isEmpty);
    expect(odd.isOver, isFalse);
  });
}
