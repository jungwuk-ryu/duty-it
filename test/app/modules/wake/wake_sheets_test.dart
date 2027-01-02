import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_alarm_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_mission_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_thing_sheet.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/shown_text.dart';

/// An Android phone that is all right.
const _fine = <String, Object?>{
  'notifies': true,
  'isOverLock': true,
  'isLeftAlone': true,
  'volume': 5,
  'maxVolume': 7,
  'battery': 82,
  'isCharging': false,
};

void main() {
  late FakeWakePhone phone;
  late DutySpaceFixture duty;

  /// Opens a sheet at 21:40 on Sunday, December 27, 2026, a day off after two
  /// nights: three days are ahead, then a day off, evenings and nights.
  Future<void> open(
    WidgetTester tester,
    Future<void> Function(BuildContext context) show, {
    String ids = 'E E N N O O D D D O E E N N O O',
    FakeWakePhone? on,
    Map<String, Object?> told = _fine,
    int? commute = 40,
    bool isTurnedOn = true,
    WakeSettings settings = const WakeSettings(),
    Size size = const Size(700, 2400),
  }) async {
    phone = (on ?? FakeWakePhone())..told = told;
    duty = await DutySpaceFixture.open(
      now: '2026-12-27 21:40',
      first: '2026-12-22',
      ids: ids,
      wake: phone,
    );
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    if (commute != null) {
      duty.store.saveTiming(
        commuteMinutes: commute,
        prepareMinutes: 60,
        earlyMinutes: 0,
      );
    }
    duty.store.saveWake(settings);
    phone.watch.start();
    if (isTurnedOn) unawaited(duty.wake.turnOn());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await pumpDutyPage(tester, const SizedBox(), size: size);
    unawaited(show(tester.element(find.byType(SizedBox).first)));
    await tester.pumpAndSettle();
  }

  /// Lets what was changed reach the phone.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  void sheet(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    TargetPlatform platform = TargetPlatform.android,
  }) => testWidgets(name, (tester) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => null,
    );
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

  Finder card() => find.byType(WakeAlarmCard);
  Finder inCard(String text) =>
      find.descendant(of: card(), matching: findTextContaining(text));

  /// The steppers of the sheet, by what is theirs to change.
  Finder more(String title) => find.descendant(
    of: find.ancestor(of: find.text(title), matching: find.byType(StepperRow)),
    matching: find.byIcon(Icons.add_rounded),
  );
  Finder less(String title) => find.descendant(
    of: find.ancestor(of: find.text(title), matching: find.byType(StepperRow)),
    matching: find.byIcon(Icons.remove_rounded),
  );

  group('the alarms by duty', () {
    sheet('ask for the way to work first, then offer to ring', (tester) async {
      await open(tester, WakeSheet.show, commute: null, isTurnedOn: false);
      expect(find.text('근무별 알람'), findsOneWidget);
      expect(card(), findsNothing);
      await tap(tester, find.text('30분').first);
      expect(duty.store.timing.value.commuteMinutes, 30);
      expect(findText('집에서 병원까지 얼마나 걸려요?'), findsNothing);
      expect(inCard('05:30'), findsOneWidget);
      expect(inCard('알람 꺼짐 · 내일 (월)'), findsOneWidget);
      expect(phone.names, isNot(contains('set')));

      await tap(tester, find.text('알람 켜기'));
      await settle(tester);
      expect(duty.wake.isOn.value, isTrue);
      expect(phone.times.first, startsWith('12/28 05:30'));
      expect(inCard('다음 알람 · 내일 (월)'), findsOneWidget);
      expect(inCard('끄면 이번만 안 울려요'), findsOneWidget);
    });

    sheet('have nothing that looks switched on before they ring', (
      tester,
    ) async {
      await open(tester, WakeSheet.show, isTurnedOn: false);
      expect(inCard('지금은 울리지 않아요'), findsOneWidget);
      expect(find.byType(AppToggleButton), findsNothing);
      expect(find.text('데이 알람'), findsNothing);
      expect(find.text('알람 점검'), findsNothing);
      expect(find.text('일어나게 만들기'), findsNothing);
      // The times they would ring at are there to be set all the same.
      await tap(tester, less('기상'));
      expect(inCard('05:10'), findsOneWidget);

      await tap(tester, find.text('알람 켜기'));
      await settle(tester);
      // This one alarm, its mission, and all for day duties.
      expect(find.byType(AppToggleButton), findsNWidgets(3));
      expect(find.text('데이 알람'), findsOneWidget);
      expect(find.text('알람 점검'), findsOneWidget);
    });

    sheet('can be turned on with every kind of duty left out', (tester) async {
      await open(
        tester,
        WakeSheet.show,
        isTurnedOn: false,
        settings: const WakeSettings(
          dayOn: false,
          nightOn: false,
          educationOn: false,
        ),
      );
      expect(card(), findsNothing);
      await tap(tester, find.text('알람 켜기'));
      await settle(tester);
      await tap(tester, find.text('데이 알람'));
      await settle(tester);
      expect(phone.times.first, startsWith('12/28 05:20'));
    });

    sheet('ring for whoever asked for them, once the way is known', (
      tester,
    ) async {
      await open(
        tester,
        (context) => WakeSheet.show(context, turnsOn: true),
        commute: null,
        isTurnedOn: false,
      );
      expect(duty.wake.isOn.value, isFalse);
      await tap(tester, find.text('30분').first);
      await settle(tester);
      expect(duty.wake.isOn.value, isTrue);
      expect(phone.times.first, startsWith('12/28 05:30'));
    });

    sheet('are turned off for once, and on again', (tester) async {
      await open(tester, WakeSheet.show);
      expect(phone.times.first, startsWith('12/28 05:20'));
      await tap(tester, inCard('끄면 이번만 안 울려요'));
      await settle(tester);
      expect(phone.times.first, startsWith('12/29 05:20'));
      // It stays where it was: that is where it is turned on again.
      expect(inCard('05:20'), findsOneWidget);
      expect(inCard('이 알람 · 내일 (월)'), findsOneWidget);
      await tap(tester, inCard('이번만 꺼 뒀어요'));
      await settle(tester);
      expect(phone.times.first, startsWith('12/28 05:20'));
      expect(inCard('다음 알람 · 내일 (월)'), findsOneWidget);
    });

    sheet('are there for an evening once somebody wants one', (tester) async {
      await open(
        tester,
        (context) => WakeSheet.show(context, alarm: '2027-01-01:WAKE'),
      );
      expect(inCard('이브닝 알람을 꺼 뒀어요'), findsOneWidget);
      expect(find.text('이브닝 알람'), findsOneWidget);
      // Nothing to set before it rings at all.
      expect(more('기상'), findsNothing);
      await tap(tester, inCard('이브닝 알람을 꺼 뒀어요'));
      await settle(tester);
      expect(duty.store.wake.value.eveningOn, isTrue);
      expect(inCard('끄면 이번만 안 울려요'), findsOneWidget);
      expect(phone.alarms, contains('2027-01-01:WAKE'));

      await tap(tester, more('기상'));
      await settle(tester);
      expect(duty.store.wake.value.eveningWakeMinute, 610);
      expect(inCard('10:10'), findsOneWidget);
    });

    sheet('move by the kind of duty', (tester) async {
      await open(tester, WakeSheet.show);
      await tap(tester, less('기상'));
      await tap(tester, less('기상'));
      await settle(tester);
      expect(duty.store.timing.value.dayAdjustMinutes, -20);
      expect(inCard('05:00'), findsOneWidget);
      expect(find.textContaining('20분 일찍 맞췄어요'), findsOneWidget);
      expect(phone.times.first, startsWith('12/28 05:00'));

      await tap(tester, find.text('나이트'));
      // The nap, and the sleep after the night.
      expect(find.text('깨우는 시각'), findsNWidgets(2));
      await tap(tester, more('깨우는 시각').last);
      await tap(tester, less('깨우는 시각').first);
      expect(duty.store.timing.value.afterNightMinutes, 430);
      expect(duty.store.timing.value.nightAdjustMinutes, -10);

      bool rings(String kind) =>
          phone.alarms.keys.any((key) => key.endsWith(':$kind'));
      await settle(tester);
      expect((rings('NAP'), rings('AFTER_NIGHT')), (true, true));
      await tap(tester, find.text('낮잠 기상'));
      await settle(tester);
      expect((rings('NAP'), rings('AFTER_NIGHT')), (false, true));
      expect(find.text('깨우는 시각'), findsOneWidget);
      await tap(tester, find.text('나이트 뒤 기상'));
      await settle(tester);
      expect((rings('NAP'), rings('AFTER_NIGHT')), (false, false));
      expect(duty.store.wake.value.nightOn, isFalse);
    });

    sheet('ring again as often as somebody wants', (tester) async {
      await open(tester, WakeSheet.show);
      expect(phone.times.first, '12/28 05:20 +5 +10');
      await tap(tester, more('횟수'));
      await tap(tester, less('간격'));
      await settle(tester);
      expect(phone.times.first, '12/28 05:20 +4 +8 +12');
      for (var i = 0; i < 3; i++) {
        await tap(tester, less('횟수'));
      }
      await settle(tester);
      expect(phone.times.first, '12/28 05:20');
      expect(find.text('간격'), findsNothing);
    });

    sheet('take a mission or none just for one day', (tester) async {
      await open(tester, WakeSheet.show);
      expect(phone.alarms['2026-12-28:WAKE']!['task'], isNotNull);
      await tap(tester, inCard('일어나게 만들기'));
      await settle(tester);
      expect(phone.alarms['2026-12-28:WAKE']!['task'], isNull);
      expect(duty.store.wake.value.missionDays, MissionDays.hard);
      await tap(tester, inCard('일어나게 만들기'));
      await settle(tester);
      expect(phone.alarms['2026-12-28:WAKE']!['task'], isNotNull);
      // As the rule has it again, nothing is kept for that day.
      expect(duty.store.wakeDays.values, everyElement(WakeDay.none));
    });

    sheet('are all turned off at once, and that is undone', (tester) async {
      await open(tester, WakeSheet.show);
      expect(phone.alarms, isNotEmpty);
      await tap(tester, find.text('이 폰에서 알람 모두 끄기'));
      await settle(tester);
      expect(phone.alarms, isEmpty);
      expect(find.text('알람 켜기'), findsOneWidget);
      expect(findText('이 폰에서는 이제 울리지 않아요'), findsOneWidget);
      await tester.tap(find.text('되돌리기'));
      await settle(tester);
      expect(phone.alarms, isNotEmpty);
    });

    sheet('are times to know where the phone cannot ring', (tester) async {
      await open(
        tester,
        WakeSheet.show,
        on: FakeWakePhone()..isTablet = true,
        isTurnedOn: false,
      );
      expect(find.text('근무별 기상 시각'), findsOneWidget);
      expect(inCard('알람은 폰에서만 울려요'), findsOneWidget);
      expect(inCard('05:20'), findsOneWidget);
      expect(find.text('일어나게 만들기'), findsNothing);
      expect(find.text('알람 점검'), findsNothing);
      expect(find.text('이브닝'), findsNothing);
      expect(find.text('이 폰에서 알람 모두 끄기'), findsNothing);
    });

    sheet('say what keeps them from ringing', (tester) async {
      await open(tester, WakeSheet.show, on: FakeWakePhone(isAllowed: false));
      expect(findText('지금은 알람이 울리지 않아요'), findsOneWidget);
      phone.calls.clear();
      await tap(tester, find.text('설정 열기'));
      expect(phone.calls, contains(('settings', 'exact')));
    }, platform: TargetPlatform.iOS);

    for (final (isAllowed, title) in const [
      (false, '지금은 알람이 울리지 않아요'),
      (null, '알람을 아직 허용하지 않았어요'),
    ]) {
      sheet('look off while they may not ring, allowed: $isAllowed', (
        tester,
      ) async {
        await open(
          tester,
          WakeSheet.show,
          told: {..._fine, 'isAllowed': isAllowed},
        );
        expect(inCard(title), findsOneWidget);
        expect(findTextContaining('알람 꺼짐'), findsOneWidget);
        expect(find.byType(AppToggleButton), findsNothing);
        expect(find.text('데이 알람'), findsNothing);
        expect(find.text('알람 점검'), findsOneWidget);
      }, platform: TargetPlatform.iOS);
    }

    sheet('have nothing to ring for without a duty', (tester) async {
      await open(tester, WakeSheet.show, ids: 'D D O O O O O O');
      expect(find.text('앞으로 들어온 근무가 없어요'), findsOneWidget);
      expect(card(), findsNothing);
    });

    sheet('lead on to the check and the missions', (tester) async {
      await open(tester, WakeSheet.show, told: {..._fine, 'volume': 1});
      expect(findTextContaining('가지만 더 하면 돼요'), findsOneWidget);
      await tap(tester, find.text('알람 점검'));
      expect(find.byType(WakeCheckSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(WakeCheckSheet))).pop();
      await tester.pumpAndSettle();
      expect(findText('위험한 날만 · 오늘 근무 고르기'), findsOneWidget);
      await tap(tester, find.text('일어나게 만들기'));
      expect(find.byType(WakeMissionSheet), findsOneWidget);
    });
  });

  group('the check', () {
    sheet('leads to what is to be put right', (tester) async {
      await open(
        tester,
        WakeCheckSheet.show,
        told: {..._fine, 'volume': 1, 'isLeftAlone': false},
      );
      expect(findText('2가지만 더 하면 돼요'), findsOneWidget);
      phone.calls.clear();
      await tap(tester, find.text('소리 키우기'));
      expect(phone.calls, contains(('settings', 'volume')));

      // Nobody has to come back and look: it does so by itself.
      phone.told = _fine;
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(findText('울릴 준비가 다 됐어요'), findsOneWidget);
      expect(find.text('소리 키우기'), findsNothing);
    });

    sheet('lets people hear one', (tester) async {
      await open(tester, WakeCheckSheet.show);
      await tester.tap(find.text('잠근 채로 울려 보기'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(phone.extras, contains('TEST'));
      expect(find.text('10초 뒤에 울려요'), findsOneWidget);
      expect(find.text('잠근 채로 울려 보기'), findsNothing);
      duty.now = duty.now.add(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('7초 뒤에 울려요'), findsOneWidget);
      duty.now = duty.now.add(const Duration(seconds: 7));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('지금 울려요'), findsOneWidget);
      duty.now = duty.now.add(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('지금 울려요'), findsNothing);
      expect(find.text('잠근 채로 울려 보기'), findsOneWidget);
    });

    sheet('has more to be safe with on Android', (tester) async {
      await open(tester, WakeCheckSheet.show);
      await tap(tester, find.text('자기 전 한 번 살피기'));
      expect(duty.store.wake.value.checksEvening, isFalse);
      await tap(tester, find.text('넣기'));
      final (_, given) = phone.calls.firstWhere((call) => call.$1 == 'clock');
      expect(given, {'minute': 5 * 60 + 25, 'label': '데이 기상'});
      expect(findText('05:25에 넣었어요'), findsOneWidget);
      expect(find.text('넣기'), findsNothing);
    });

    sheet('has nothing of it on an iPhone', (tester) async {
      await open(tester, WakeCheckSheet.show);
      expect(find.text('이럴 때도 울리나요'), findsOneWidget);
      expect(find.text('자기 전 한 번 살피기'), findsNothing);
      expect(find.text('폰 시계에도 하나 더'), findsNothing);
    }, platform: TargetPlatform.iOS);
  });

  group('the missions', () {
    /// The mornings in the list whose switch is on.
    List<String> picked(WidgetTester tester) => [
      for (final line in tester.widgetList<Text>(
        find.textContaining(RegExp(r'^\d+월 \d+일 \(.\) \d\d:\d\d$')),
      ))
        if (tester
            .widget<AppToggleButton>(
              find.descendant(
                of: find
                    .ancestor(
                      of: find.text(line.data!),
                      matching: find.byType(InkWell),
                    )
                    .first,
                matching: find.byType(AppToggleButton),
              ),
            )
            .checked)
          line.data!,
    ];

    const hard = 'E E N N O O D D D O E D N N O D';

    sheet('are for the mornings that need one', (tester) async {
      await open(tester, WakeMissionSheet.show, ids: hard);
      // The day after the nights and a day off, and the one after an evening.
      expect(picked(tester), [
        '12월 28일 (월) 05:20',
        '1월 2일 (토) 05:20',
        '1월 6일 (수) 05:20',
      ]);
      await tap(tester, find.text('일찍 나갈 때'));
      expect(duty.store.wake.value.missionDays, MissionDays.early);
      expect(picked(tester), contains('12월 29일 (화) 05:20'));
      await tap(tester, find.text('고른 날만'));
      expect(duty.store.wake.value.missionDays, MissionDays.never);
      expect(picked(tester), isEmpty);
      expect(find.text('끄는 방법'), findsNothing);
      expect(
        tester
            .widgetList<AppNormalButton>(find.byType(AppNormalButton))
            .where((button) => button.enabled),
        isEmpty,
      );
    });

    sheet('are for the days somebody picks', (tester) async {
      await open(
        tester,
        WakeMissionSheet.show,
        ids: hard,
        settings: const WakeSettings(missionDays: MissionDays.never),
      );
      await tap(tester, find.text('12월 30일 (수) 05:20'));
      await settle(tester);
      expect(picked(tester), ['12월 30일 (수) 05:20']);
      expect(find.text('끄는 방법'), findsOneWidget);
      expect(phone.alarms['2026-12-30:WAKE']!['task'], isNotNull);
      expect(phone.alarms['2026-12-29:WAKE']!['task'], isNull);
      await tap(tester, find.text('12월 30일 (수) 05:20'));
      expect(picked(tester), isEmpty);
    });

    sheet('are done one way at a time', (tester) async {
      await open(tester, WakeMissionSheet.show, ids: hard);
      await tap(tester, find.text('걷기'));
      expect(duty.store.wake.value.mission, WakeMission.walk);
      await settle(tester);
      expect(phone.alarms['2026-12-28:WAKE']!['task'], '걷기 시작');
      await tap(tester, find.text('5분 뒤 한 번 더 묻기'));
      expect(duty.store.wake.value.asksAgain, isFalse);
      await tap(tester, find.text('진동부터 3분'));
      expect(duty.store.wake.value.vibratesFirst, isTrue);
    });

    sheet('say when this phone has to ask for something else', (tester) async {
      await open(
        tester,
        WakeMissionSheet.show,
        ids: hard,
        settings: const WakeSettings(mission: WakeMission.scan),
      );
      // Chosen on another phone of theirs.
      expect(findTextContaining('이 폰에서 할 수 없어서 오늘 근무로 물어봐요'), findsOneWidget);
      expect(find.text('찍을 물건'), findsNothing);
    });

    sheet('are tried out as they will be that morning', (tester) async {
      await open(tester, WakeMissionSheet.show, ids: hard);
      await tester.tap(
        find.widgetWithText(AppNormalButton, '지금 해 보기'),
        warnIfMissed: false,
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(find.byType(WakeView), findsOneWidget);
      expect(find.text('05:20'), findsOneWidget);
      // Nothing rings for it.
      expect(phone.extras, isEmpty);
    });

    sheet('look at the light only where they may', (tester) async {
      await open(
        tester,
        WakeMissionSheet.show,
        ids: hard,
        on: FakeWakePhone()..canSense = false,
      );
      await tester.tap(find.text('불 켜기'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(duty.store.wake.value.mission, WakeMission.duty);
      expect(findTextContaining('카메라를 허용해 주세요'), findsOneWidget);
      phone.canSense = true;
      await tester.pump(const Duration(seconds: 8));
      await tap(tester, find.text('불 켜기'));
      expect(duty.store.wake.value.mission, WakeMission.light);
    }, platform: TargetPlatform.iOS);

    sheet('know a thing once it was looked at', (tester) async {
      await open(
        tester,
        WakeMissionSheet.show,
        ids: hard,
        on: FakeWakePhone(senses: {'motion', 'light', 'code'}),
        settings: const WakeSettings(mission: WakeMission.scan),
      );
      expect(phone.alarms['2026-12-28:WAKE']!['task'], '근무 고르기');
      await tap(tester, find.text('사원증 등록하기'));
      expect(find.byType(WakeThingSheet), findsOneWidget);
      expect(find.text('등록하기'), findsNothing);
      await phone.sense('code', 'salt.mark');
      await tester.pumpAndSettle();
      expect(find.text('이제 이걸 찍어야 꺼져요'), findsOneWidget);
      // Another try before it counts.
      await tap(tester, find.text('다시 찍기'));
      expect(find.text('등록하기'), findsNothing);
      await phone.sense('code', 'salt.other');
      await tester.pumpAndSettle();
      await tap(tester, find.text('등록하기'));
      expect(find.byType(WakeThingSheet), findsNothing);
      expect(duty.wake.codes, {WakeThing.badge: 'salt.other'});
      expect(find.text('사원증 다시 등록하기'), findsOneWidget);
      await settle(tester);
      expect(phone.alarms['2026-12-28:WAKE']!['task'], '사원증 찍기');
    }, platform: TargetPlatform.iOS);
  });

  test('the roster these are about', () {
    expect(dutyDate('2026-12-27').weekday, DateTime.sunday);
    expect(DutyType.builtInById['D']!.startMinute, 7 * 60);
  });
}
