import 'dart:async';

import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_alarm_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_mission_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_entry.dart';
import 'package:duty_it/app/services/auth/login_device.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/fake_wake_server.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

/// All a phone was looked over for, and nothing amiss.
const _fine = {
  'LEAVE': true,
  'LIST': true,
  'VOLUME': true,
  'QUIET': true,
  'BATTERY': true,
  'LAST': true,
};

/// The alarms of another phone of the account, on a device that never rings by
/// itself: noon of December 8, 2026, with a day duty on the 9th.
void main() {
  late FriendSpace space;
  late FakeWakePhone here;
  late FakeSleeper there;

  void look(Map<String, bool> items, {int battery = 62}) => there.check = {
    'checkedAt': FakeWakeServer.instantOf('2026-12-08 08:10'),
    'items': [
      for (final MapEntry(:key, :value) in items.entries)
        {
          'name': key,
          'ok': value,
          if (key == 'BATTERY') ...{'value': battery, 'max': 100},
          if (key == 'VOLUME' && there.platform != 'IPHONE') ...{
            'value': 2,
            'max': 7,
          },
        },
    ],
  };

  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) show, {
    FakeWakePhone? on,
    void Function()? before,
    Size size = const Size(800, 2600),
  }) async {
    here = on ?? (FakeWakePhone()..isTablet = true);
    space = await FriendSpace.open(wake: here);
    final duty = space.duty;
    duty.store.saveTiming(
      commuteMinutes: 40,
      prepareMinutes: 60,
      earlyMinutes: 0,
    );
    final wake = space.server.wake!;
    wake.isPhone = !here.isTablet;
    if (here.isTablet || !here.canRing) {
      wake
        ..rings(space.me, '2026-12-10', '2026-12-10 05:20')
        ..rings(space.me, '2026-12-16', '2026-12-16 05:20')
        ..rings(space.me, '2026-12-17', '2026-12-17 05:20');
      there = wake.phones[space.me.id]!;
      look(_fine);
    }
    before?.call();
    Get.put(
      WakeReporter(
        store: duty.store,
        keeper: duty.wake,
        // Nothing is sent here: the account is what the server says it is.
        sync: DutySyncService(
          store: duty.store,
          api: FakeDutyApi(now: () => duty.now),
          isOffered: () => false,
          currentUid: () => null,
          authChanges: const Stream.empty(),
        ),
        api: WakeApi(space.line),
        isOffered: () => true,
        currentUid: () => 'A',
        authChanges: const Stream.empty(),
        readDevice: () async => const LoginDevice(
          key: 'aaaaaaaaaaaaaaaaaaaaaaaa',
          name: 'iPad',
          platform: 'IPAD',
        ),
        now: () => duty.now.subtract(const Duration(hours: 9)),
      ),
    );
    here.watch.start();
    await duty.wake.look();
    await WakeReporter.current!.look();
    await pumpDutyPage(tester, const SizedBox(), size: size);
    unawaited(show(tester.element(find.byType(SizedBox).first)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  void afar(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    TargetPlatform platform = TargetPlatform.iOS,
  }) => testWidgets(name, (tester) async {
    debugDefaultTargetPlatformOverride = platform;
    try {
      await body(tester);
      expect(tester.takeException(), isNull);
    } finally {
      await closeFriends(tester);
      here.watch.stop();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  Finder inCard(String text) => find.descendant(
    of: find.byType(WakeAlarmCard),
    matching: findTextContaining(text),
  );

  group('the alarms by duty', () {
    afar('are those of the phone', (tester) async {
      await open(tester, WakeSheet.show);
      expect(find.text('근무별 알람'), findsOneWidget);
      expect(
        find.text('여기서 바꾸면 알람도 바뀌고, 소리는 iPhone 17e에서만 나요'),
        findsOneWidget,
      );
      expect(inCard('05:20'), findsOneWidget);
      expect(inCard('다음 알람'), findsOneWidget);
      expect(inCard('끄면 이번만 안 울려요'), findsOneWidget);
      expect(findText('iPhone 17e · 울릴 준비가 다 됐어요'), findsOneWidget);
      expect(find.text('이브닝'), findsOneWidget);
      expect(find.text('일어나게 만들기'), findsOneWidget);
      expect(find.text('알람 켜기'), findsNothing);
      expect(find.text('이 폰에서 알람 모두 끄기'), findsNothing);
      // This device has none of them.
      expect(here.alarms, isEmpty);
    });

    afar('say what the phone has not taken in yet', (tester) async {
      await open(tester, WakeSheet.show);
      await tap(tester, inCard('끄면 이번만 안 울려요'));
      expect(space.duty.store.wakeDays, isNotEmpty);
      expect(inCard('폰에서 듀잇을 열면 꺼져요'), findsOneWidget);
      there.isUpToDate = false;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(findText('폰에서 듀잇을 열면 바뀐 알람이 들어가요'), findsOneWidget);

      // Somebody opened the app on the phone.
      there
        ..alarms.remove('2026-12-10:WAKE')
        ..isUpToDate = true;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(inCard('이번만 꺼 뒀어요'), findsOneWidget);
      expect(findText('iPhone 17e · 울릴 준비가 다 됐어요'), findsOneWidget);

      await tap(tester, inCard('이번만 꺼 뒀어요'));
      expect(inCard('폰에서 듀잇을 열면 이 시각에 울려요'), findsOneWidget);
    });

    afar('say so of another time as well', (tester) async {
      await open(tester, WakeSheet.show);
      space.duty.store.saveTiming(
        commuteMinutes: 50,
        prepareMinutes: 60,
        earlyMinutes: 0,
      );
      await tester.pumpAndSettle();
      expect(inCard('05:10'), findsOneWidget);
      expect(inCard('폰에서 듀잇을 열면 이 시각에 울려요'), findsOneWidget);
    });

    afar('are quiet where the phone may not ring', (tester) async {
      await open(
        tester,
        WakeSheet.show,
        before: () => look({..._fine, 'LEAVE': false}),
      );
      expect(inCard('지금은 알람이 울리지 않아요'), findsOneWidget);
      expect(inCard('폰에서 듀잇을 열고 알람 권한을 켜 주세요'), findsOneWidget);
      expect(find.text('설정 열기'), findsNothing);
      expect(find.byType(AppToggleButton), findsNothing);
      expect(findText('iPhone 17e · 1가지만 더 하면 돼요'), findsOneWidget);
      expect(wakeEntry()!.note, '폰에서 알람 권한이 꺼져 있어요');
    });

    afar('are times to know where no phone rings', (tester) async {
      // Turned off on the phone, which then hands in an empty list.
      await open(
        tester,
        WakeSheet.show,
        before: () => there
          ..alarms.clear()
          ..check = null,
      );
      expect(find.text('근무별 기상 시각'), findsOneWidget);
      expect(inCard('알람은 폰에서만 울려요'), findsOneWidget);
      expect(find.text('알람 점검'), findsNothing);
      expect(wakeEntry()!.title, '근무별 기상 시각');
    });

    afar('are changed for every duty of a kind', (tester) async {
      await open(tester, WakeSheet.show);
      expect(space.duty.wake.plan.value.alarms, isNotEmpty);
      await tap(tester, find.text('데이'));
      await tap(tester, find.text('데이 알람'));
      expect(space.duty.store.wake.value.ringsFor(DutyKind.day), isFalse);
    });

    afar('stand in the settings with the phone they ring on', (tester) async {
      await open(tester, WakeSheet.show);
      expect(wakeEntry()!.title, '근무별 알람');
      expect(wakeEntry()!.note, '다음은 모레 05:20 · iPhone 17e');
      there.isUpToDate = false;
      await WakeReporter.current!.look();
      expect(wakeEntry()!.note, '폰에서 듀잇을 열면 바뀐 알람이 들어가요');
    });

    afar('are those of a newer phone on an older one', (tester) async {
      await open(tester, WakeSheet.show, on: FakeWakePhone(canRing: false));
      expect(find.text('근무별 알람'), findsOneWidget);
      expect(inCard('끄면 이번만 안 울려요'), findsOneWidget);
      expect(findTextContaining('iOS 26부터'), findsNothing);
    });
  });

  group('the check', () {
    afar('is what the phone told, with nothing to press', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        before: () => look({..._fine, 'VOLUME': false}, battery: 48),
      );
      expect(find.text('iPhone 17e에서 확인한 그대로예요'), findsOneWidget);
      expect(findText('1가지만 더 하면 돼요'), findsOneWidget);
      expect(findText('오늘 08:10에 확인했어요'), findsOneWidget);
      expect(findText('한 번 울려서 들어 봐야 해요'), findsOneWidget);
      expect(find.text('울려 보기'), findsNothing);
      expect(find.text('잠근 채로 울려 보기'), findsNothing);
      expect(findText('허용돼 있어요'), findsOneWidget);
      expect(findText('근무표와 같아요'), findsOneWidget);
      expect(findText('48%'), findsOneWidget);
      // It cannot tell what became of the last one.
      expect(find.text('지난 알람'), findsNothing);
    });

    afar('names what the phone is going to ring', (tester) async {
      await open(tester, WakeCheckSheet.show);
      expect(find.text('앞으로 울릴 알람'), findsOneWidget);
      expect(
        find.textContaining('모레 (목) 데이 기상', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('예비 '), findsNWidgets(3));

      // By another time than the one that was changed here since.
      space.duty.store.saveTiming(
        commuteMinutes: 60,
        prepareMinutes: 60,
        earlyMinutes: 0,
      );
      there.isUpToDate = false;
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('05:20  모레 (목)', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('예비 '), findsNothing);
      expect(findText('바뀐 알람이 아직 안 들어갔어요'), findsOneWidget);
      expect(findText('근무표와 같아요'), findsNothing);
    });

    afar('does not hide what only a newer app knows of', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        before: () => look({..._fine, 'STANDBY': false, 'FOCUS': true}),
      );
      expect(findText('1가지만 더 하면 돼요'), findsOneWidget);
      expect(findText('나머지 1가지는 폰에서 보여요'), findsOneWidget);
    });

    afar('speaks of the phone as what it is', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        before: () {
          there
            ..name = 'Galaxy S25'
            ..platform = 'ANDROID_PHONE';
          look({
            'EXACT': false,
            'LEFTALONE': false,
            'LIST': true,
            'VOLUME': false,
            'QUIET': true,
            'BATTERY': true,
          });
        },
      );
      expect(findText('3가지만 더 하면 돼요'), findsOneWidget);
      expect(findText('꺼져 있어서 늦게 울릴 수 있어요'), findsOneWidget);
      expect(findText('7칸 가운데 2칸이라 작아요'), findsOneWidget);
      expect(find.text('설정 열기'), findsNothing);
      expect(findText('앱을 강제 종료했을 때'), findsOneWidget);
      // The phone looks itself over in the evening, wherever that is set.
      await tap(tester, find.text('자기 전 한 번 살피기'));
      expect(space.duty.store.wake.value.checksEvening, isFalse);
      expect(find.text('폰 시계에도 하나 더'), findsNothing);
    });
  });

  group('a tablet that rings in place of the phone', () {
    afar('asks for leave as soon as it is to', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        on: FakeWakePhone(isAllowed: null)..isTablet = true,
      );
      expect(findText('이 태블릿은 아직 울릴 수 없어요'), findsNothing);
      await tap(tester, find.text('태블릿이 대신 울리기'));
      expect(space.duty.store.wake.value.ringsOnTablet, isTrue);
      expect(here.names, contains('ask'));
      expect(findText('이 태블릿은 아직 울릴 수 없어요'), findsNothing);
      // From then on the sound may come from here as well.
      Navigator.of(tester.element(find.byType(WakeCheckSheet))).pop();
      await tester.pumpAndSettle();
      unawaited(WakeSheet.show(tester.element(find.byType(SizedBox).first)));
      await tester.pumpAndSettle();
      expect(find.text('여기서 바꾸면 iPhone 17e에서 울리는 알람이 바뀌어요'), findsOneWidget);
    });

    afar('says so where it may not', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        on: FakeWakePhone(isAllowed: false)..isTablet = true,
        before: () =>
            space.duty.store.saveWake(const WakeSettings(ringsOnTablet: true)),
      );
      expect(findText('이 태블릿은 아직 울릴 수 없어요'), findsOneWidget);
      here.calls.clear();
      await tap(tester, find.text('설정 열기'));
      expect(here.calls, contains(('settings', 'exact')));
    });

    afar('only shows a notice before iPadOS 26', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        on: FakeWakePhone(canRing: false)..isTablet = true,
        before: () =>
            space.duty.store.saveWake(const WakeSettings(ringsOnTablet: true)),
      );
      expect(findText('iPadOS 26부터 알람처럼 울려요. 지금은 알림만 떠요'), findsOneWidget);
    });

    SignedInDevice device(String name, {required bool isTablet}) =>
        SignedInDevice(
          id: isTablet ? 2 : 1,
          name: name,
          isTablet: isTablet,
          isCurrent: !isTablet,
          openedAt: DateTime.utc(2026, 12, 8, 9),
        );

    afar('is offered on a phone where there is one', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        on: FakeWakePhone(isAllowed: null),
        before: () => space.line.devices.addAll([
          device('iPhone 17e', isTablet: false),
          device('iPad', isTablet: true),
        ]),
      );
      await tap(tester, find.text('태블릿이 대신 울리기'));
      expect(space.duty.store.wake.value.ringsOnTablet, isTrue);
      // It is not this one that is to ring.
      expect(here.names, isNot(contains('ask')));
      expect(findText('이 태블릿은 아직 울릴 수 없어요'), findsNothing);
    });

    afar('is not where there is none', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        on: FakeWakePhone(),
        before: () =>
            space.line.devices.add(device('iPhone 17e', isTablet: false)),
      );
      expect(space.line.asked, contains('GET /v1/devices'));
      expect(find.text('태블릿이 대신 울리기'), findsNothing);
      expect(find.text('더 든든하게'), findsNothing);

      // One that was signed out since can still be let off.
      space.duty.store.saveWake(const WakeSettings(ringsOnTablet: true));
      await tester.pumpAndSettle();
      expect(findText('지금은 로그인한 태블릿이 없어요'), findsOneWidget);
    });
  });

  group('the missions', () {
    afar('are chosen for the phone', (tester) async {
      await open(tester, WakeMissionSheet.show);
      expect(find.text('물건 찍기'), findsOneWidget);
      await tap(tester, find.text('불 켜기'));
      expect(space.duty.store.wake.value.mission, WakeMission.light);
      // Nobody is asked for the camera of the tablet.
      expect(here.names, isNot(contains('sense')));
      expect(find.widgetWithText(AppNormalButton, '지금 해 보기'), findsNothing);
      await tap(tester, find.text('물건 찍기'));
      expect(findText('사원증 등록하기'), findsNothing);
      expect(
        findText('등록은 iPhone 17e에서 해요. 그 전에는 오늘 근무로 물어봐요'),
        findsOneWidget,
      );
      expect(findTextContaining('사진은 남기지 않아요'), findsNothing);
      // The picture for the door can be printed from anywhere.
      expect(find.text('현관 QR 저장하기'), findsNothing);
      await tap(tester, find.text('현관 QR'));
      expect(find.text('현관 QR 저장하기'), findsOneWidget);
      expect(find.text('현관 QR 등록하기'), findsNothing);
      expect(find.text('진동부터 3분'), findsNothing);
    });

    afar('are those that phone is able to give', (tester) async {
      await open(
        tester,
        WakeMissionSheet.show,
        before: () {
          there
            ..name = 'Galaxy S25'
            ..platform = 'ANDROID_PHONE';
          space.duty.store.saveWake(
            const WakeSettings(mission: WakeMission.scan),
          );
        },
      );
      expect(find.text('물건 찍기'), findsNothing);
      expect(findTextContaining('Galaxy S25에서 할 수 없어서'), findsOneWidget);
      expect(find.text('진동부터 3분'), findsOneWidget);
    });
  });
}
