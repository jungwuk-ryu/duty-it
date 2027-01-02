import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_month.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/decor_pick.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/pick_up.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tape_tray.dart';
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
    bool moves = false,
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
      moves: moves,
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

  Offset placeOf(WidgetTester tester, int date) => tester.getCenter(
    find.bySemanticsLabel(RegExp('^(2026년 )?12월 $date일')).first,
  );

  /// Takes [what] up and carries it to [to].
  Future<TestGesture> carry(
    WidgetTester tester,
    Finder what, {
    required Offset to,
    Offset first = const Offset(-30, 0),
  }) async {
    final finger = await tester.startGesture(tester.getCenter(what));
    await finger.moveBy(first);
    await tester.pump();
    await finger.moveTo(to);
    await tester.pump();
    return finger;
  }

  Future<void> letGo(WidgetTester tester, TestGesture finger) async {
    await finger.up();
    await tester.pumpAndSettle();
  }

  Finder cellOf(String name) => find
      .byWidgetPredicate(
        (widget) => widget is ItemCell && widget.item.name == name,
      )
      .hitTestable();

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

  group('an item', () {
    testWidgets('is carried to a day', (tester) async {
      final duty = await pump(tester);
      final finger = await carry(
        tester,
        cellOf('하트').first,
        to: placeOf(tester, 23),
      );
      // It is on its way: nothing has it yet, and the day is told.
      expect(duty.decor.itemOn(day(23)), isNull);
      expect(duty.decor.day, day(4));
      final frame = tester.getRect(find.byKey(const ValueKey('frame')));
      expect(frame.contains(placeOf(tester, 23)), isTrue);

      await letGo(tester, finger);
      expect(duty.decor.itemOn(day(23))?.name, '하트');
      expect(duty.decor.day, day(23));

      // The same one again stays, where a tap would take it away.
      await letGo(
        tester,
        await carry(tester, cellOf('하트').first, to: placeOf(tester, 23)),
      );
      expect(duty.decor.itemOn(day(23))?.name, '하트');
      // Another one takes its place.
      await letGo(
        tester,
        await carry(tester, cellOf('별').first, to: placeOf(tester, 23)),
      );
      expect(duty.decor.itemOn(day(23))?.name, '별');
      duty.decor.undo();
      expect(duty.decor.itemOn(day(23))?.name, '하트');
      expect(tester.takeException(), isNull);
    });

    testWidgets('goes back where there is no day', (tester) async {
      final duty = await pump(tester);
      final before = duty.decor.decor.items;
      for (final to in [
        // Of the next month, over the menu, and in the pane itself.
        placeOf(tester, 31) + const Offset(94, 0),
        const Offset(40, 400),
        const Offset(900, 780),
      ]) {
        final finger = await carry(tester, cellOf('하트').first, to: to);
        await letGo(tester, finger);
        expect(duty.decor.decor.items, before, reason: '$to');
        expect(duty.decor.day, day(4));
      }
    });

    testWidgets('is still chosen with a touch, and scrolls by', (tester) async {
      final duty = await pump(tester, size: const Size(1180, 640));
      await tester.tap(cellOf('하트').first);
      await tester.pumpAndSettle();
      expect(duty.decor.item?.name, '하트');

      final cell = find.byType(ItemCell).first;
      final before = tester.getTopLeft(cell).dy;
      await tester.drag(cell, const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(cell).dy, lessThan(before - 100));
      expect(duty.decor.item?.name, '하트');
    });
  });

  testWidgets('a tape is carried to where it begins', (tester) async {
    final duty = await pump(tester, tool: DecorTool.tape);
    Finder tape(TapePattern pattern) => find.byWidgetPredicate(
      (widget) => widget is TapeCell && widget.pattern == pattern,
    );
    // Over the days that follow each other from there, as with a touch.
    await letGo(
      tester,
      await carry(tester, tape(TapePattern.dot), to: placeOf(tester, 27)),
    );
    final put = duty.decor.decor.tapes[day(27)]!;
    expect(put.pattern, TapePattern.dot);
    expect(put.days, 3);
    expect(duty.decor.day, day(27));

    // One that is there already only looks different.
    await letGo(
      tester,
      await carry(tester, tape(TapePattern.check), to: placeOf(tester, 8)),
    );
    final other = duty.decor.decor.tapes[day(7)]!;
    expect(other.pattern, TapePattern.check);
    expect((other.days, other.text), (3, '나이트 3일'));
    expect(duty.decor.decor.tapes[day(8)], isNull);
  });

  for (final size in [const Size(390, 844), _landscape]) {
    testWidgets('the calendars change places under the settings with a day to '
        'count to, ${size.width} wide', (tester) async {
      final duty = await pump(
        tester,
        size: size,
        tool: null,
        isRoute: true,
        moves: true,
      );
      for (final role in [
        DutyRole.student,
        DutyRole.nurse,
        DutyRole.waiting,
        DutyRole.nurse,
      ]) {
        Get.key.currentState!
            .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
            .ignore();
        await tester.pumpAndSettle();
        duty.store.saveSettings(DutySpaceSettings(role: role));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$role');
        // Both are there while one fades into the other.
        Get.key.currentState!.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: '$role');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$role');
        expect(
          find.byType(role == DutyRole.nurse ? DutyCalendarView : CalendarView),
          findsOneWidget,
        );
        expect(find.byType(DDayCard), findsOneWidget);
      }
    });
  }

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
    await pump(tester, tool: DecorTool.tape, on: 22, isRoute: true);
    final weeks = tester.getSize(find.byType(DutyMonthGrid).first);
    expect(find.text('속지'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(DecorPane)).bottom, 410);
    expect(find.text('속지'), findsNothing);
    // The calendar is no lower, and has gone up for what is worked on.
    expect(tester.getSize(find.byType(DutyMonthGrid).first), weeks);
    final frame = tester.getRect(find.byKey(const ValueKey('spot')));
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

    // Upwards leads to the calendar from here.
    await letGo(
      tester,
      await carry(
        tester,
        cellOf('하트').first,
        to: placeOf(tester, 11),
        first: const Offset(0, -30),
      ),
    );
    expect(duty.decor.itemOn(day(11))?.name, '하트');

    tester.view.physicalSize = _landscape;
    await tester.pumpAndSettle();
    expect(find.byType(DecorPane), findsOneWidget);
    expect(find.byType(DecorTray), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone has no room to carry things about', (tester) async {
    await pump(tester, size: const Size(390, 844));
    expect(find.byType(DecorTray), findsOneWidget);
    expect(find.byType(PickUp), findsWidgets);
    expect(find.bySubtype<Draggable<DecorPick>>(), findsNothing);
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
      await letGo(
        tester,
        await carry(tester, cellOf('하트').first, to: placeOf(tester, 16)),
      );
      expect(duty.decor.itemOn(day(16))?.name, '하트');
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
