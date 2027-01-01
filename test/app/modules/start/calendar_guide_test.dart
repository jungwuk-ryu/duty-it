import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/modules/duty/widgets/sample_mark.dart';
import 'package:duty_it/app/modules/main/widgets/calendar_tray.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/modules/start/widgets/guide_starter.dart';
import 'package:duty_it/app/modules/start/widgets/guide_tray.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';

/// The guide through a calendar somebody sees for the first time, on the 8th
/// of December 2026.
void main() {
  late MemoryStorage storage;
  late DutySpaceFixture duty;

  setUp(() {
    storage = MemoryStorage();
    LocalBox.storageFactory = (_) => storage;
  });
  tearDown(closeDutySpace);

  const bar = Key('bar');
  final tray = find.byType(GuideTray);

  /// The calendar over the place of the tabs, right after it came up.
  Future<void> open(
    WidgetTester tester, {
    DutyRole? role = DutyRole.nurse,
    String ids = '',
    Size size = const Size(390, 844),
    double textScale = 1,
    bool moves = false,
    bool isDark = false,
  }) async {
    duty = await DutySpaceFixture.open(ids: ids, isGuided: true);
    duty.store.saveSettings(DutySpaceSettings(role: role));
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) => Scaffold(
          extendBody: true,
          body: CalendarPane(
            isTyping: false,
            page: role == DutyRole.nurse
                ? const DutyCalendarView()
                : const CalendarView(),
          ),
          bottomNavigationBar: const CalendarTraySwitcher(
            child: SizedBox(key: bar, height: 60, width: double.infinity),
          ),
        ),
      ),
      size: size,
      textScale: textScale,
      moves: moves,
      isDark: isDark,
    );
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(GuideStarter.pause);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: tray, matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  testWidgets('shows what a calendar can be, on the calendar itself', (
    tester,
  ) async {
    await open(tester);
    expect(tray, findsNothing);
    expect(find.byType(FirstRosterCard), findsOneWidget);
    await wait(tester);

    // The papers, which are laid under the month with a tap.
    expect(tray, findsOneWidget);
    expect(find.text('배경을 골라 보세요'), findsOneWidget);
    expect(find.byType(FirstRosterCard), findsNothing);
    await tester.tap(find.text('눈 오는 마을'));
    await tester.pumpAndSettle();
    expect(duty.decorBook.decor.value.paper, PixelScene.snow);

    // The items, which stand on the day.
    await press(tester, '다음');
    expect(find.text('스티커도 붙여 보세요'), findsOneWidget);
    await tester.tap(find.byType(ItemCell).first);
    await tester.pumpAndSettle();
    expect(duty.decorBook.decor.value.items.keys, [duty.today]);

    // What comes with duties.
    await press(tester, '다음');
    expect(find.text('근무를 채우면'), findsOneWidget);
    expect(duty.space.sample.value, isNotNull);
    expect(find.byType(SampleMark), findsNWidgets(2));
    expect(find.bySemanticsLabel(RegExp('^12월 9일 .*데이')), findsOneWidget);

    // And the way to one's own.
    await press(tester, '내 근무 넣기');
    expect(tray, findsNothing);
    expect(find.byType(SampleMark), findsNothing);
    expect(duty.space.sample.value, isNull);
    final card = tester.getRect(find.byType(FirstRosterCard));
    expect(card.top, greaterThan(0));
    expect(card.bottom, lessThan(844 - 60));

    // What was chosen stays, and nothing else came in.
    expect(duty.decorBook.decor.value.paper, PixelScene.snow);
    expect(duty.store.roster.value.days, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('comes once', (tester) async {
    await open(tester);
    await wait(tester);
    await press(tester, '건너뛰기');
    expect(tray, findsNothing);
    expect(duty.decor.isOn.value, isFalse);
    await wait(tester);
    expect(tray, findsNothing);
    expect(storage.saved['local/guided'], isTrue);
  });

  testWidgets('leaves the tabs in reach', (tester) async {
    await open(tester);
    final before = tester.getRect(find.byKey(bar));
    await wait(tester);
    expect(tester.getRect(find.byKey(bar)), before);
    expect(tester.getRect(tray).bottom, lessThanOrEqualTo(before.top));
  });

  testWidgets('waits until nobody touches the page', (tester) async {
    await open(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(GuideStarter.pause ~/ 2);
      await tester.drag(
        find.byType(DutyCalendarView),
        const Offset(0, -20),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(tray, findsNothing);
    }
    await wait(tester);
    expect(tray, findsOneWidget);
  });

  testWidgets('waits for a sheet over the page to close', (tester) async {
    await open(tester);
    final context = tester.element(find.byType(DutyCalendarView));
    DutyDaySheet.show(context, duty.today).ignore();
    await tester.pumpAndSettle();
    await wait(tester);
    expect(duty.guide.step.value, isNull);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    await wait(tester);
    expect(tray, findsOneWidget);
  });

  group('is not for', () {
    Future<void> expectNone(WidgetTester tester) async {
      await wait(tester);
      expect(tray, findsNothing);
      expect(storage.saved['local/guided'], isNull);
    }

    testWidgets('a roster in use', (tester) async {
      await open(tester, ids: 'D D E E O');
      await expectNone(tester);
    });

    testWidgets('a calendar that is decorated', (tester) async {
      await open(tester);
      duty.decorBook.putItem(duty.today, 'kong');
      await expectNone(tester);
    });

    testWidgets('those who never said what they do', (tester) async {
      await open(tester, role: null);
      await expectNone(tester);
    });

    testWidgets('somebody with the brush in hand', (tester) async {
      await open(tester);
      duty.space.startPainting();
      await tester.pumpAndSettle();
      await expectNone(tester);
    });
  });

  group('is over', () {
    testWidgets('once somebody paints', (tester) async {
      await open(tester);
      await wait(tester);
      duty.space.startPainting();
      await tester.pumpAndSettle();
      expect(tray, findsNothing);
      expect(find.byType(PaintTray), findsOneWidget);
      expect(duty.guide.step.value, isNull);
    });

    testWidgets('once the tools are taken up for real', (tester) async {
      await open(tester);
      await wait(tester);
      await press(tester, '다음');
      await press(tester, '다음');
      duty.decor.start();
      await tester.pumpAndSettle();
      expect(tray, findsNothing);
      expect(find.byType(DecorTray), findsOneWidget);
      expect(duty.space.sample.value, isNull);
    });

    testWidgets('once a roster comes in from the account', (tester) async {
      await open(tester);
      await wait(tester);
      await press(tester, '다음');
      await press(tester, '다음');
      duty.fill('2026-12-01', 'N N N O O');
      await tester.pumpAndSettle();
      expect(tray, findsNothing);
      expect(find.bySemanticsLabel(RegExp('^12월 1일 .*나이트')), findsOneWidget);
    });

    testWidgets('once a first duty of their own is in', (tester) async {
      await open(tester);
      await wait(tester);
      await press(tester, '다음');
      await press(tester, '다음');
      duty.fill('2026-12-08', 'N');
      await tester.pumpAndSettle();
      expect(tray, findsNothing);
      expect(duty.space.shownRoster, duty.store.roster.value);
    });

    testWidgets('once a day is opened under the sample', (tester) async {
      await open(tester);
      await wait(tester);
      await press(tester, '다음');
      await press(tester, '다음');
      await tester.tap(find.bySemanticsLabel(RegExp('^12월 9일')));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(duty.guide.step.value, isNull);
      expect(duty.space.sample.value, isNull);
    });
  });

  testWidgets('goes on to the items with a tap on a day', (tester) async {
    await open(tester);
    await wait(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^12월 15일')));
    await tester.pumpAndSettle();
    expect(duty.guide.step.value, GuideStep.items);
    expect(duty.decor.day, DateTime.utc(2026, 12, 15));
  });

  testWidgets('has the duties come in one by one', (tester) async {
    await open(tester, moves: true);
    await wait(tester);
    await press(tester, '다음');
    await tester.tap(find.text('다음'));
    await tester.pump();
    final seen = <int>{};
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      seen.add(
        duty.space.sample.value!.days.keys
            .where((day) => day.year == 2026 && day.month == 12)
            .length,
      );
    }
    expect(seen.first, 0);
    expect(seen.last, 31);
    expect(seen.length, greaterThan(20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a student has nothing to hear of duties', (tester) async {
    await open(tester, role: DutyRole.student);
    await wait(tester);
    expect(tray, findsOneWidget);
    expect(find.byType(CalendarLine), findsNothing);
    await press(tester, '다음');
    expect(find.text('스티커도 붙여 보세요'), findsOneWidget);
    await press(tester, '완료');
    expect(tray, findsNothing);
    expect(duty.decor.isOn.value, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 1.0),
    (Size(390, 844), 2.0),
    (Size(390, 844), 3.0),
    (Size(844, 390), 1.0),
    (Size(700, 1000), 1.0),
    (Size(1180, 820), 1.0),
  ]) {
    for (final role in const [DutyRole.nurse, DutyRole.student]) {
      testWidgets('fits a window of $size at $scale for a ${role.name}', (
        tester,
      ) async {
        await open(tester, size: size, textScale: scale, role: role);
        await wait(tester);
        for (final label in [
          '다음',
          if (role == DutyRole.nurse) ...['다음', '내 근무 넣기'] else '완료',
        ]) {
          expect(tester.takeException(), isNull);
          expect(tray, findsOneWidget);
          final place = tester.getRect(tray);
          expect(place.top, greaterThan(0));
          expect(place.bottom, lessThanOrEqualTo(size.height));
          await press(tester, label);
        }
        expect(tray, findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
