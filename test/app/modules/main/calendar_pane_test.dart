import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_month.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/views/main_view.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/main_tabs.dart';
import '../../../helpers/memory_box.dart';

const _landscape = Size(1180, 820);
const _portrait = Size(820, 1180);

/// The tools a calendar is decorated with, in a wide window.
void main() {
  mockAnalytics();
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DateTime day(int of) => DateTime.utc(2026, 12, of);

  Future<DutySpaceFixture> pump(
    WidgetTester tester, {
    DutyRole role = DutyRole.nurse,
    Size size = _landscape,
    double textScale = 1,
    DecorTool? tool = DecorTool.item,
    int on = 4,
    bool isRoute = false,
  }) async {
    final duty = await openDecorated(role: role);
    duty.calendar
      ..showMonth(DateTime(2026, 12))
      ..selectDay(day(9));
    Get.delete<MainViewController>(force: true);
    Get.put<MainViewController>(
      MainTabs({
        MainViewController.calendar: const CalendarView(),
        MainViewController.dutyCalendar: const DutyCalendarView(),
      }),
    ).changeTab(MainViewController.calendar);
    await pumpDutyPage(
      tester,
      isRoute ? const SizedBox() : const MainView(),
      size: size,
      textScale: textScale,
    );
    if (isRoute) {
      // As in the app, with nothing around it that knows the keyboard.
      Get.key.currentState!
          .push(MaterialPageRoute<void>(builder: (_) => const MainView()))
          .ignore();
      await tester.pumpAndSettle();
    }
    if (tool != null) {
      duty.decor.start(tool: tool, day: day(on));
      await tester.pumpAndSettle();
    }
    return duty;
  }

  bool isAway(WidgetTester tester, Finder what) => tester
      .widget<GivesWay>(
        find.ancestor(of: what, matching: find.byType(GivesWay)).first,
      )
      .isAway;

  testWidgets('stand beside the calendar, which stays as it was', (
    tester,
  ) async {
    await pump(tester, tool: null);
    final before = tester.getRect(find.byType(DutyMonthGrid).first);
    expect(isAway(tester, find.byType(NextDutyCard)), isFalse);

    await tester.tap(find.text('꾸미기'));
    await tester.pumpAndSettle();
    expect(find.byType(DecorTray), findsNothing);
    expect(
      tester.getRect(find.byType(DecorPane)),
      const Rect.fromLTRB(1180 - 402, 7, 1170, 810),
    );
    expect(tester.getRect(find.byType(DutyMonthGrid).first), before);
    expect(isAway(tester, find.byType(NextDutyCard)), isTrue);

    await tester.tap(find.text('완료'));
    await tester.pumpAndSettle();
    expect(find.byType(DecorPane), findsNothing);
    expect(isAway(tester, find.byType(NextDutyCard)), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('have everything laid out', (tester) async {
    final duty = await pump(tester);
    final cells = find.byType(ItemCell, skipOffstage: false);
    final all = [
      for (final pack in [DecorPack.basic, DecorPack.winter, DecorPack.nursing])
        ...duty.decor.decor.itemsIn(pack),
    ];
    expect(
      tester.widgetList<ItemCell>(cells).map((cell) => cell.item),
      containsAll(all),
    );
    // Six to a row, and none out of the pane.
    final top = tester.getTopLeft(cells.first).dy;
    expect([
      for (final cell in cells.evaluate())
        if (tester.getTopLeft(find.byWidget(cell.widget)).dy == top) cell,
    ], hasLength(6));
    expect(
      tester.getRect(cells.at(5)).right,
      lessThan(tester.getRect(find.byType(DecorPane)).right - 11),
    );

    await tester.tap(find.text('겨울'));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<ItemCell>(cells).map((cell) => cell.item),
      duty.decor.decor.itemsIn(DecorPack.winter),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the days counted down to are to be seen among them', (
    tester,
  ) async {
    await pump(tester, tool: DecorTool.dDay);
    Finder card() => find.descendant(
      of: find.byType(DecorPane),
      matching: find.byType(DDayCard),
    );
    expect(card(), findsOneWidget);
    await tester.tap(find.text('그만 세기'));
    await tester.pumpAndSettle();
    expect(card(), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('make room for the keyboard', (tester) async {
    final duty = await pump(
      tester,
      tool: DecorTool.tape,
      on: 22,
      isRoute: true,
    );
    final weeks = tester.getSize(find.byType(DutyMonthGrid).first);
    expect(find.text('속지'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(DecorPane)).bottom, 410);
    expect(find.text('속지'), findsNothing);
    // The calendar is no lower, and has gone up for what is worked on.
    expect(tester.getSize(find.byType(DutyMonthGrid).first), weeks);
    final frame = tester.getRect(find.byKey(duty.decor.frameKey));
    expect(frame.bottom, lessThan(420));
    expect(frame.top, greaterThan(60));
    expect(tester.takeException(), isNull);
  });

  testWidgets('go to the foot as the window turns', (tester) async {
    final duty = await pump(tester);
    expect(find.byType(DecorPane), findsOneWidget);
    tester.view.physicalSize = _portrait;
    await tester.pumpAndSettle();
    expect(find.byType(DecorPane), findsNothing);
    expect(find.byType(DecorTray), findsOneWidget);
    expect(duty.decor.isOn.value, isTrue);

    tester.view.physicalSize = _landscape;
    await tester.pumpAndSettle();
    expect(find.byType(DecorPane), findsOneWidget);
    expect(find.byType(DecorTray), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('beside everybody\'s calendar', () {
    testWidgets('they take the place of the day', (tester) async {
      final duty = await pump(tester, role: DutyRole.student, tool: null);
      final agenda = find.byType(CalendarAgenda);
      expect(isAway(tester, agenda), isFalse);
      duty.decor.start(day: day(4));
      await tester.pumpAndSettle();
      expect(isAway(tester, agenda), isTrue);
      expect(find.byType(DecorPane), findsOneWidget);
      duty.decor.stop();
      await tester.pumpAndSettle();
      expect(isAway(tester, agenda), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('they leave the month alone', (tester) async {
      for (final (size, textScale) in const [
        (Size(1180, 820), 1.0),
        (Size(1024, 768), 1.0),
        // There the day is under the month otherwise.
        (Size(1180, 820), 1.5),
      ]) {
        await pump(
          tester,
          role: DutyRole.student,
          size: size,
          textScale: textScale,
        );
        expect(
          tester.getRect(find.byType(CalendarMonth)).right,
          lessThanOrEqualTo(tester.getRect(find.byType(DecorPane)).left),
          reason: '$size $textScale',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        closeDutySpace();
      }
    });
  });
}
