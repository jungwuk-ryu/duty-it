import 'dart:async';

import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_settings_group.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_alarm_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_offer_card.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late FakeWakePhone phone;
  late DutySpaceFixture duty;

  /// The duty calendar at 21:40 on Sunday, December 27, 2026, before three
  /// days in a row. [on] is null for a phone without alarms of ours.
  Future<void> open(
    WidgetTester tester, {
    required FakeWakePhone? on,
    bool isTurnedOn = true,
    bool isFolded = false,
    int? commute = 40,
    WakeSettings settings = const WakeSettings(),
    Widget page = const DutyCalendarView(),
    void Function()? before,
  }) async {
    duty = await DutySpaceFixture.open(
      now: '2026-12-27 21:40',
      first: '2026-12-22',
      ids: 'E E N N O O D D D O E E N N O O',
      wake: on,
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
    duty.store.saveCardFolded(isFolded);
    if (on != null) {
      phone = on;
      phone.watch.start();
      if (isTurnedOn) unawaited(duty.wake.turnOn());
    }
    before?.call();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await pumpDutyPage(tester, page, size: const Size(700, 2400));
  }

  void door(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    TargetPlatform platform = TargetPlatform.iOS,
  }) => testWidgets(name, (tester) async {
    debugDefaultTargetPlatformOverride = platform;
    phone = FakeWakePhone();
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
      find.descendant(of: find.byType(NextDutyCard), matching: findText(text));

  void expectSheetFor(String time, String heading) {
    expect(find.byType(WakeSheet), findsOneWidget);
    for (final text in [time, heading]) {
      expect(
        find.descendant(
          of: find.byType(WakeAlarmCard),
          matching: findTextContaining(text),
        ),
        findsOneWidget,
      );
    }
  }

  group('the card', () {
    door('leads to the alarm it tells of', (tester) async {
      await open(tester, on: FakeWakePhone());
      expect(find.byType(WakeOfferCard), findsNothing);
      await tester.tap(onCard('05:20 기상 알람'));
      await tester.pumpAndSettle();
      expectSheetFor('05:20', '다음 알람');
    });

    door('leads to one that is off, not to the next', (tester) async {
      await open(
        tester,
        on: FakeWakePhone(),
        before: () => duty.store.setAlarmSkipped(
          dutyDate('2026-12-28'),
          WakeKind.wake,
          true,
        ),
      );
      await tester.tap(onCard('05:20 기상 · 알람 꺼짐'));
      await tester.pumpAndSettle();
      expectSheetFor('05:20', '이번만 꺼 뒀어요');
    });

    door('offers an alarm once, and asks for the way first', (tester) async {
      await open(tester, on: FakeWakePhone(), isTurnedOn: false, commute: null);
      await tester.tap(onCard('출근 알람 맞추기'));
      await tester.pumpAndSettle();
      expect(find.byType(WakeSheet), findsOneWidget);
      expect(findText('집에서 병원까지 얼마나 걸려요?'), findsOneWidget);
    });

    door('says so where the phone does not ring', (tester) async {
      await open(tester, on: FakeWakePhone(isAllowed: false));
      expect(onCard('05:20 기상'), findsOneWidget);
      await tester.tap(onCard('알람 권한이 꺼졌어요'));
      await tester.pumpAndSettle();
      expect(find.byType(WakeCheckSheet), findsOneWidget);
    });

    door('says so folded, too, beside what it is about', (tester) async {
      await open(tester, on: FakeWakePhone(isAllowed: false), isFolded: true);
      expect(onCard('알람 권한이 꺼져서 울리지 않아요'), findsOneWidget);
      // The strip is no part of what unfolds the card.
      await tester.tap(onCard('고치기'));
      await tester.pumpAndSettle();
      expect(find.byType(WakeCheckSheet), findsOneWidget);
      expect(duty.store.cardFolded.value, isTrue);
    });

    door('says nothing more folded where all is well', (tester) async {
      await open(tester, on: FakeWakePhone(), isFolded: true);
      expect(onCard('고치기'), findsNothing);
      expect(onCard('05:20 기상 알람'), findsNothing);
    });

    door('has the way to work where there are no alarms', (tester) async {
      await open(tester, on: null, commute: null);
      expect(find.byType(WakeOfferCard), findsNothing);
      await tester.tap(onCard('출발 시각 맞추기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyTimingSheet), findsOneWidget);
    });
  });

  // Whoever set the rest up before the alarms came has a card for them.
  group('the offer', () {
    void isSetUp() => duty.store.saveSetup(const DutySetup(isOver: true));

    door('leads to the alarms', (tester) async {
      await open(
        tester,
        on: FakeWakePhone(),
        isTurnedOn: false,
        before: isSetUp,
      );
      expect(onCard('05:20 기상 · 알람 맞추기'), findsOneWidget);
      expect(findText('출근 알람도 맞춰 둘까요?'), findsOneWidget);
      await tester.tap(find.text('맞추기'));
      await tester.pumpAndSettle();
      expectSheetFor('05:20', '다음 알람');
      await tester.tap(find.text('이 폰에서 울리기'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(WakeSheet))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(WakeOfferCard), findsNothing);
      expect(onCard('05:20 기상 알람'), findsOneWidget);
    });

    door('is made only once', (tester) async {
      await open(
        tester,
        on: FakeWakePhone(),
        isTurnedOn: false,
        before: isSetUp,
      );
      await tester.tap(find.text('나중에'));
      await tester.pumpAndSettle();
      expect(find.byType(WakeOfferCard), findsNothing);
      expect(onCard('05:20 기상'), findsOneWidget);
      expect(findTextContaining('언제든 맞출 수 있어요'), findsOneWidget);
      // The time still leads there.
      await tester.tap(onCard('05:20 기상'));
      await tester.pumpAndSettle();
      expect(find.text('이 폰에서 울리기'), findsOneWidget);
    });

    door('is not made to a tablet', (tester) async {
      await open(
        tester,
        on: FakeWakePhone()..isTablet = true,
        isTurnedOn: false,
        before: isSetUp,
      );
      expect(find.byType(WakeOfferCard), findsNothing);
      expect(onCard('05:20 기상'), findsOneWidget);
    });
  });

  group('a day', () {
    Future<void> openDay(WidgetTester tester, String iso) async {
      final page = tester.element(find.byType(DutyCalendarView));
      unawaited(DutyDaySheet.show(page, dutyDate(iso)));
      await tester.pumpAndSettle();
    }

    door('tells what rings on it, and why it is hard', (tester) async {
      await open(tester, on: FakeWakePhone());
      await openDay(tester, '2026-12-28');
      expect(find.text('05:20 데이 기상'), findsOneWidget);
      expect(findText('나이트 뒤 첫 데이 · 오늘 근무 고르기'), findsOneWidget);
      await tester.tap(find.text('05:20 데이 기상'));
      await tester.pumpAndSettle();
      expectSheetFor('05:20', '다음 알람');
    });

    door('has the alarms around a night where they ring', (tester) async {
      await open(tester, on: FakeWakePhone());
      // The first of two nights is on the 3rd.
      await openDay(tester, '2027-01-03');
      expect(find.text('19:30 낮잠 기상'), findsOneWidget);
      expect(findText('22:20 출발'), findsOneWidget);
      expect(find.textContaining('나이트 뒤 기상'), findsNothing);
      Navigator.of(tester.element(find.byType(DutyDaySheet))).pop();
      await tester.pumpAndSettle();
      // What gets them up after it belongs to the night before.
      await openDay(tester, '2027-01-04');
      expect(find.text('14:00 나이트 뒤 기상'), findsOneWidget);
      expect(findText('07:00 퇴근'), findsOneWidget);
      expect(find.textContaining('낮잠 기상'), findsNothing);
    });

    door('says nothing of alarms that are off, or over', (tester) async {
      await open(tester, on: FakeWakePhone(), isTurnedOn: false);
      await openDay(tester, '2026-12-28');
      expect(find.text('05:20 데이 기상'), findsNothing);
    });

    door('tells of those that may ring late', (tester) async {
      await open(tester, on: FakeWakePhone(isAllowed: false));
      await openDay(tester, '2026-12-28');
      expect(find.text('05:20 데이 기상'), findsOneWidget);
    }, platform: TargetPlatform.android);

    door('tells of none an iPhone keeps silent', (tester) async {
      await open(tester, on: FakeWakePhone(isAllowed: false));
      await openDay(tester, '2026-12-28');
      expect(find.text('05:20 데이 기상'), findsNothing);
    });
  });

  group('the settings and the things to do', () {
    const group = Material(
      child: SingleChildScrollView(child: DutySettingsGroup()),
    );

    door('have the alarms and when the next one is', (tester) async {
      await open(tester, on: FakeWakePhone(), page: group);
      expect(find.text('출발 시각'), findsNothing);
      expect(findText('다음은 내일 05:20'), findsOneWidget);
      await tester.tap(find.text('근무별 알람'));
      await tester.pumpAndSettle();
      expect(find.byType(WakeSheet), findsOneWidget);
    });

    door('say what is wrong instead', (tester) async {
      await open(tester, on: FakeWakePhone(isAllowed: false), page: group);
      expect(findText('알람 권한이 꺼졌어요'), findsOneWidget);
    });

    door('have the times alone on a tablet', (tester) async {
      await open(
        tester,
        on: FakeWakePhone()..isTablet = true,
        page: group,
        isTurnedOn: false,
      );
      expect(find.text('근무별 기상 시각'), findsOneWidget);
    });

    door('have the way to work where there are no alarms', (tester) async {
      await open(tester, on: null, page: group);
      expect(find.text('출발 시각'), findsOneWidget);
      expect(find.text('근무별 알람'), findsNothing);
    });

    door('are found behind the plus as well', (tester) async {
      await open(tester, on: FakeWakePhone());
      final page = tester.element(find.byType(DutyCalendarView));
      unawaited(
        DutyAddSheet.show(
          page,
          visit: const AssistantVisit(screen: 'CALENDAR'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('출발 시각 맞추기'), findsNothing);
      await tester.tap(find.text('근무별 알람'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyAddSheet), findsNothing);
      expect(find.byType(WakeSheet), findsOneWidget);
    });
  });
}
