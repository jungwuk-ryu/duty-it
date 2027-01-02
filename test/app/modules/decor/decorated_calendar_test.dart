import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_foot.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_months.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

void main() {
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DateTime day(int of) => DateTime.utc(2026, 12, of);

  Future<void> pump(
    WidgetTester tester, {
    bool isDark = false,
    double textScale = 1,
    Size size = const Size(390, 1600),
  }) => pumpDutyPage(
    tester,
    const DutyCalendarView(),
    size: size,
    isDark: isDark,
    textScale: textScale,
  );

  Finder onLayer(Type type) =>
      find.descendant(of: find.byType(DecorLayer), matching: find.byType(type));

  Finder dayCell(int of) => find.bySemanticsLabel(RegExp('^12월 $of일')).first;

  testWidgets('has its things on their days, and says so', (tester) async {
    await openDecorated();
    await pump(tester);
    expect(onLayer(ItemPicture), findsOneWidget);
    // The note and the tape over the nights.
    expect(onLayer(TapeStrip), findsNWidgets(2));
    expect(find.text('나이트 3일'), findsOneWidget);
    expect(find.byType(MonthTitleTape), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^12월 10일.*콩이')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('^12월 7일.*테이프 나이트 3일')), findsWidgets);
    // It stands beside its date.
    final cell = tester.getRect(dayCell(10));
    final item = tester.getRect(onLayer(ItemPicture));
    expect(item.center.dx, greaterThan(cell.center.dx));
    expect(item.center.dy, inInclusiveRange(cell.top - 6, cell.bottom));
    // Outside the mode a tap still opens the day.
    await tester.tapAt(item.center);
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
  });

  testWidgets('has nothing on it before anybody says what they do', (
    tester,
  ) async {
    final duty = await openDecorated(role: null);
    await pump(tester);
    expect(onLayer(ItemPicture), findsNothing);
    expect(find.byType(MonthTitleTape), findsNothing);
    expect(find.text('꾸미기'), findsNothing);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await tester.pumpAndSettle();
    expect(onLayer(ItemPicture), findsOneWidget);
    expect(find.text('꾸미기'), findsOneWidget);
  });

  testWidgets('is laid bare with a tap, and dressed again', (tester) async {
    await openDecorated();
    await pump(tester);
    await tapDown(tester, find.text('깔끔 보기'));
    expect(onLayer(ItemPicture), findsNothing);
    expect(onLayer(TapeStrip), findsNothing);
    expect(find.byType(MonthTitleTape), findsNothing);
    expect(findText('꾸민 것을 숨겼어요 · 근무만 보여요'), findsOneWidget);
    // What there is to count is no decoration.
    expect(find.byType(DDayCard), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tapDown(tester, find.text('깔끔 보기'));
    expect(onLayer(ItemPicture), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  for (final moves in [true, false]) {
    testWidgets('stands right below the bar for the tools, '
        '${moves ? 'with' : 'without'} motion', (tester) async {
      final duty = await openDecorated();
      await pumpDutyPage(
        tester,
        const DutyCalendarView(),
        size: const Size(393, 956),
        moves: moves,
        settles: false,
      );
      await tester.pump(const Duration(seconds: 1));
      final card = tester.getRect(find.byType(NextDutyCard));
      final tape = tester.getRect(find.byType(MonthTitleTape));
      duty.decor.start(day: day(2));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final title = find.byType(MonthTitleTape);
      final bar = DuitTopAppBarSliver.extentOf(tester.element(title));
      // Clear of its blur, with nothing of the card left between the two.
      expect(tester.getRect(title).top, greaterThan(bar + 24));
      expect(
        tester.getRect(find.byType(NextDutyCard)).bottom,
        lessThanOrEqualTo(bar + .5),
      );
      // And the page comes back to where it was.
      duty.decor.stop();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.getRect(find.byType(NextDutyCard)).top, card.top);
      expect(tester.getRect(title), tape);
    });
  }

  testWidgets('comes back from the brush to where the stickers began', (
    tester,
  ) async {
    final duty = await openDecorated();
    await pump(tester, size: const Size(393, 956));
    final card = find.byType(NextDutyCard);
    final before = tester.getRect(card);
    duty.decor.start(day: day(2));
    await tester.pumpAndSettle();
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(duty.decor.isOn.value, isFalse);
    expect(tester.getRect(card).top, lessThan(before.top));
    duty.space.stopPainting();
    await tester.pumpAndSettle();
    expect(tester.getRect(card), before);
  });

  testWidgets('needs no clean view while there is nothing on it', (
    tester,
  ) async {
    final duty = await openDecorated(isBare: true);
    await pump(tester);
    expect(find.text('꾸미기'), findsOneWidget);
    expect(find.byType(CleanViewButton), findsNothing);
    duty.decorBook.putItem(day(3), 'heart');
    await tester.pumpAndSettle();
    expect(find.byType(CleanViewButton), findsOneWidget);
  });

  testWidgets('gives way to the brush', (tester) async {
    final duty = await openDecorated();
    await pump(tester);
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(onLayer(ItemPicture), findsNothing);
    expect(find.byType(CalendarFoot), findsOneWidget);
    expect(find.text('꾸미기'), findsNothing);
    duty.space.stopPainting();
    await tester.pumpAndSettle();
    expect(onLayer(ItemPicture), findsOneWidget);
  });

  testWidgets('gives way to a friend\'s days', (tester) async {
    final space = await FriendSpace.open();
    space.duty.decorBook
      ..putItem(day(8), 'kong')
      ..setPaper(PlainPaper.kraft);
    await pumpDutyPage(
      tester,
      const DutyCalendarView(),
      size: const Size(390, 1600),
    );
    expect(onLayer(ItemPicture), findsOneWidget);
    space.service.layBeside(space.numbers['박지우']);
    await tester.pumpAndSettle();
    expect(onLayer(ItemPicture), findsNothing);
    expect(
      CalendarPaper.isUnder(tester.element(find.byType(DutyMonths))),
      isFalse,
    );
    // Going to work on it takes them away.
    await tapDown(tester, find.text('꾸미기'));
    expect(space.service.beside, isNull);
    expect(onLayer(ItemPicture), findsOneWidget);
    space.duty.decor.stop();
    await closeFriends(tester);
  });

  group('a paper', () {
    BuildContext month(WidgetTester tester) =>
        tester.element(find.byType(DutyMonths));

    testWidgets('of the night has light letters in the light theme', (
      tester,
    ) async {
      final duty = await openDecorated();
      await pump(tester);
      expect(CalendarPaper.isUnder(month(tester)), isFalse);
      final before = month(tester).colors.text;
      duty.decorBook.setPaper(PlainPaper.night);
      await tester.pumpAndSettle();
      expect(CalendarPaper.isUnder(month(tester)), isTrue);
      expect(Theme.of(month(tester)).brightness, Brightness.dark);
      expect(month(tester).colors.text, isNot(before));
      expect(DutyColors.of(month(tester)).day.ink, DutyColors.dark.day.ink);
      // The page around it is as it was.
      expect(
        Theme.of(tester.element(find.byType(DutyCalendarView))).brightness,
        Brightness.light,
      );
    });

    testWidgets('of the month changes with it', (tester) async {
      final duty = await openDecorated();
      duty.decorBook.setPaper(const SceneOfTheMonth());
      await pump(tester);
      PixelScene scene() =>
          tester.widget<PixelSceneView>(find.byType(PixelSceneView)).scene;
      expect(scene(), PixelScene.snow);
      duty.calendar.showMonth(DateTime(2027));
      await tester.pumpAndSettle();
      expect(scene(), PixelScene.of(1));
    });

    testWidgets('stands still for whoever wants it to', (tester) async {
      final duty = await openDecorated();
      duty.decorBook.setPaper(PixelScene.snow);
      await pump(tester);
      expect(duty.decorBook.scenesMove.value, isTrue);
      await tapDown(tester, find.bySemanticsLabel('배경 움직임 멈추기'));
      expect(duty.decorBook.scenesMove.value, isFalse);
      expect(find.bySemanticsLabel('배경 움직이기'), findsOneWidget);
    });

    testWidgets('lies under every size of text and window', (tester) async {
      final duty = await openDecorated();
      for (final paper in <DecorPaper>[PlainPaper.grid, PixelScene.sea]) {
        duty.decorBook.setPaper(paper);
        for (final (size, textScale, isDark) in const [
          (Size(320, 1600), 1.0, false),
          (Size(390, 2400), 2.0, true),
          (Size(1000, 1600), 1.0, false),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await pump(tester, size: size, textScale: textScale, isDark: isDark);
          expect(tester.takeException(), isNull, reason: '$paper $size');
        }
      }
    });
  });

  group('the D-day', () {
    Finder card(String words) => find.descendant(
      of: find.byType(DDayCard),
      matching: find.bySemanticsLabel(RegExp(words)),
    );

    testWidgets('stands under the months on the way there', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      expect(card('크리스마스 이브까지 근무 .*16일 뒤.*그날은 오프'), findsOneWidget);
      duty.calendar.showMonth(DateTime(2027));
      await tester.pumpAndSettle();
      expect(card('크리스마스'), findsNothing);
      duty.calendar.showMonth(DateTime(2026, 11));
      await tester.pumpAndSettle();
      expect(card('크리스마스'), findsNothing);
    });

    testWidgets('leads to its day, and goes once it is over', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      await tapDown(tester, card('크리스마스 이브'));
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(find.text('12월 24일 (목)'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      duty.now = dutyTime('2026-12-24 08:00');
      await pump(tester);
      expect(card('크리스마스 이브, 오늘이에요'), findsOneWidget);
      duty.now = dutyTime('2026-12-25 08:00');
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(card('크리스마스'), findsNothing);
    });
  });

  group('the sheet of a day', () {
    Future<void> openDay(WidgetTester tester, int of) async {
      await tester.tap(dayCell(of));
      await tester.pumpAndSettle();
    }

    Finder cell(DecorItem item) => find.byWidgetPredicate(
      (widget) => widget is ItemCell && widget.item == item,
    );

    testWidgets('puts an item there at once', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      await openDay(tester, 11);
      final offered = tester
          .widgetList<ItemCell>(find.byType(ItemCell))
          .map((cell) => cell.item)
          .toList();
      expect(offered, hasLength(3));
      await tapDown(tester, cell(offered.last));
      expect(duty.decor.itemOn(day(11)), offered.last);
      expect(tester.widget<ItemCell>(cell(offered.last)).isOn, isTrue);
      await tapDown(tester, cell(offered.last));
      expect(duty.decor.itemOn(day(11)), isNull);
    });

    testWidgets('has what stands there among them', (tester) async {
      final duty = await openDecorated();
      duty.decorBook.putItem(day(11), 'pen3');
      await pump(tester);
      await openDay(tester, 11);
      expect(find.byType(ItemCell), findsNWidgets(3));
      expect(tester.widget<ItemCell>(cell(DecorItem.pen)).isOn, isTrue);
    });

    testWidgets('counts down to it', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      await openDay(tester, 25);
      await tapDown(tester, find.text('디데이로 세기'));
      expect(duty.decor.dDay?.date, day(25));
      expect(duty.decor.dDay?.name, '성탄절');
      expect(findTextContaining('달력 아래에 보여요 · 근무'), findsOneWidget);
      await tapDown(tester, find.text('디데이로 세기'));
      expect(duty.decor.dDay, isNull);
      // A day that is over counts nothing.
      AppUtils.back<void>();
      await tester.pumpAndSettle();
      await openDay(tester, 7);
      expect(find.text('디데이로 세기'), findsNothing);
      expect(find.byType(ItemCell), findsNWidgets(3));
    });

    testWidgets('leads to everything else there is', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      await openDay(tester, 11);
      await tapDown(tester, find.text('더 꾸미기'));
      expect(find.byType(DutyDaySheet), findsNothing);
      expect(duty.decor.isOn.value, isTrue);
      expect(duty.decor.day, day(11));
      expect(duty.tabs.opened, isEmpty);
      duty.decor.stop();
      await tester.pumpAndSettle();
      // From another tab it goes to the calendar first.
      duty.tabs.pageIndex.value = MainViewController.dutyRecords;
      await openDay(tester, 12);
      await tapDown(tester, find.text('더 꾸미기'));
      expect(duty.tabs.opened, [MainViewController.calendar]);
      expect(duty.decor.day, day(12));
    });
  });
}
