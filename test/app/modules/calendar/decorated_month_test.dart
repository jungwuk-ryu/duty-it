import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_agenda.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_filter_bar.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_day_header.dart';
import 'package:duty_it/app/modules/calendar/widgets/custom_calendar_week_cell.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sky_card.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/views/main_view.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/main_tabs.dart';
import '../../../helpers/memory_box.dart';

void main() {
  mockAnalytics();
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DateTime day(int of) => DateTime.utc(2026, 12, of);

  JobPosting job(int id, int closes) => JobPosting(
    id: id,
    companyName: '이음병원',
    title: '이음병원 신규 간호사 $id',
    expiresAt: DateTime(2026, 12, closes, 18),
  );

  /// The calendar of somebody without a roster, in its tab.
  Future<DutySpaceFixture> open(
    WidgetTester tester, {
    DutyRole? role = DutyRole.student,
    bool isBare = false,
    DecorPaper? paper,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
    int jobsOnTenth = 1,
  }) async {
    final duty = await openDecorated(role: role, isBare: isBare);
    Get.delete<MainViewController>(force: true);
    Get.put<MainViewController>(
      MainTabs({MainViewController.calendar: const CalendarView()}),
    ).changeTab(MainViewController.calendar);
    duty.calendar
      ..data = CalendarMonthData(
        settled: true,
        deviceEvents: [phoneEvent('성인간호 시험', DateTime(2026, 12, 10))],
        jobs: [for (var i = 1; i <= jobsOnTenth; i++) job(i, 8)],
      )
      ..showMonth(DateTime(2026, 12))
      ..selectDay(day(9));
    if (paper != null) duty.decorBook.setPaper(paper);
    await pumpDutyPage(
      tester,
      const MainView(),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    return duty;
  }

  Finder onLayer(Type type) =>
      find.descendant(of: find.byType(DecorLayer), matching: find.byType(type));
  Finder header(int of) => find.byWidgetPredicate(
    (widget) => widget is DayHeader && widget.date == day(of),
  );
  Finder numberOf(int of) =>
      find.descendant(of: header(of), matching: find.text('$of'));
  Finder week(int sunday) => find.byWidgetPredicate(
    (widget) =>
        widget is CustomCalendarWeekCell && widget.weekStart == day(sunday),
  );
  AppPalette paletteAt(WidgetTester tester, Finder finder) =>
      Theme.of(tester.element(finder.first)).extension<AppPalette>()!;

  group('a month', () {
    testWidgets('has its things on their days, and says so', (tester) async {
      await open(tester);
      expect(onLayer(ItemPicture), findsOneWidget);
      expect(onLayer(TapeStrip), findsNWidgets(2));
      expect(find.byType(MonthTitleTape), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('12월 10일.*콩이 붙임')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('12월 7일.*테이프 나이트 3일')),
        findsOneWidget,
      );
      // It stands beside its date, on it.
      final cell = tester.getRect(header(10));
      final item = tester.getRect(onLayer(ItemPicture));
      expect(item.left, greaterThan(tester.getRect(numberOf(10)).left));
      expect(item.center.dx, greaterThan(cell.center.dx));
      expect(item.bottom, inInclusiveRange(cell.top + 20, cell.bottom + 6));
      // Outside the mode it is out of the way of a finger.
      await tester.tapAt(cell.centerLeft + const Offset(12, 0));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(find.text('12월 10일 (목)'), findsOneWidget);
    });

    testWidgets('makes room for its tapes under what its days have', (
      tester,
    ) async {
      await open(tester);
      final withTape = tester.getSize(week(6)).height;
      final without = tester.getSize(week(20)).height;
      expect(withTape - without, closeTo(26, .01));
      final tape = tester.getRect(
        find.ancestor(
          of: find.text('나이트 3일'),
          matching: find.byType(TapeStrip),
        ),
      );
      // The posting that closes on the eighth is above it.
      final mark = tester.getRect(
        find.descendant(of: week(6), matching: find.textContaining('이음')),
      );
      expect(tape.top, greaterThanOrEqualTo(mark.bottom - 1));
      expect(tape.bottom, lessThanOrEqualTo(tester.getRect(week(6)).bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('is as it always was before anybody says what they do', (
      tester,
    ) async {
      final duty = await open(tester, role: null, paper: PlainPaper.kraft);
      expect(find.byType(DecorLayer), findsNothing);
      expect(find.byType(MonthTitleTape), findsNothing);
      expect(find.byType(PaperFill), findsNothing);
      expect(find.bySemanticsLabel('꾸미기'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('^디데이')), findsNothing);
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.waiting));
      await tester.pumpAndSettle();
      expect(find.byType(DecorLayer), findsOneWidget);
      expect(find.byType(PaperFill), findsOneWidget);
      expect(find.bySemanticsLabel('꾸미기'), findsOneWidget);
    });

    testWidgets('keeps an item after a Saturday on the page', (tester) async {
      for (final size in const [Size(320, 640), Size(390, 844)]) {
        final duty = await open(tester, isBare: true, size: size);
        duty.decorBook.putItem(day(12), 'heart');
        await tester.pumpAndSettle();
        final item = tester.getRect(onLayer(ItemPicture));
        expect(item.right, lessThanOrEqualTo(size.width));
        final number = tester.getRect(numberOf(12));
        expect(item.left, greaterThan(number.center.dx));
        await tester.pumpWidget(const SizedBox());
        closeDutySpace();
      }
    });

    testWidgets('can be seen without anything on it', (tester) async {
      await open(tester, paper: PlainPaper.grid);
      await tester.ensureVisible(find.bySemanticsLabel('깔끔 보기'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('깔끔 보기'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(DecorLayer), findsNothing);
      expect(find.byType(PaperFill), findsNothing);
      expect(find.byType(MonthTitleTape), findsNothing);
      await tester.tap(find.bySemanticsLabel('깔끔 보기'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(DecorLayer), findsOneWidget);
      expect(find.byType(PaperFill), findsOneWidget);
    });

    testWidgets('offers no clean view of a calendar that is bare', (
      tester,
    ) async {
      await open(tester, isBare: true);
      expect(find.bySemanticsLabel('꾸미기'), findsOneWidget);
      expect(find.bySemanticsLabel('깔끔 보기'), findsNothing);
    });
  });

  group('a paper', () {
    testWidgets('lies under the month, and not under what its day has', (
      tester,
    ) async {
      await open(tester, paper: PlainPaper.night);
      final month = paletteAt(tester, header(10));
      final below = paletteAt(tester, find.byType(DDayCard));
      expect(month.text, isNot(AppPalette.light.text));
      expect(below.text, AppPalette.light.text);
      final paper = tester.getRect(find.byType(PaperFill));
      expect(paper.width, 390 - 2 * CalendarPaper.side);
      expect(
        paper.bottom,
        greaterThan(tester.getRect(find.byType(CalendarFilterBar)).bottom),
      );
      expect(
        paper.bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(DDayCard)).top),
      );
    });

    testWidgets('of a scene has its ground whole under the month', (
      tester,
    ) async {
      final duty = await open(tester, isBare: true);
      final before = tester.getSize(week(20)).height;
      duty.decorBook.setPaper(PixelScene.snow);
      await tester.pumpAndSettle();
      final scene = tester.getRect(find.byType(PixelSceneView));
      final filters = tester.getRect(find.byType(CalendarFilterBar));
      expect(scene.bottom - filters.bottom, greaterThan(90));
      // The weeks are no lower for it.
      expect(tester.getSize(week(20)).height, before);
      expect(
        find.descendant(of: week(6), matching: find.textContaining('시험')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('of a scene can stand still', (tester) async {
      final duty = await open(tester, isBare: true, paper: PixelScene.spa);
      expect(
        tester.widget<PixelSceneView>(find.byType(PixelSceneView)).moves,
        isTrue,
      );
      final button = find.bySemanticsLabel('배경 움직임 멈추기');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        tester.widget<PixelSceneView>(find.byType(PixelSceneView)).moves,
        isFalse,
      );
      expect(duty.decorBook.scenesMove.value, isFalse);
      expect(find.bySemanticsLabel('배경 움직이기'), findsOneWidget);
    });
  });

  group('while it is decorated', () {
    testWidgets('the month has the page to itself', (tester) async {
      final duty = await open(tester, paper: PlainPaper.grid);
      final weeks = [
        for (final sunday in [6, 13, 20, 27]) tester.getRect(week(sunday)),
      ];
      await tester.tap(find.bySemanticsLabel('꾸미기'));
      await tester.pumpAndSettle();
      expect(duty.decor.isOn.value, isTrue);
      expect(find.byType(DecorTray), findsOneWidget);
      expect(find.bySemanticsLabel('꾸미기'), findsNothing);
      expect(find.byType(CalendarAgenda), findsNothing);
      expect(find.byType(CalendarFilterBar), findsNothing);
      // The card above it has gone under the bar, and nothing else has moved.
      final moved = tester.getRect(week(6)).top - weeks.first.top;
      expect(moved, lessThan(0));
      expect(
        [
          for (final sunday in [6, 13, 20, 27]) tester.getRect(week(sunday)),
        ],
        [for (final week in weeks) week.translate(0, moved)],
      );
      await tester.ensureVisible(week(27));
      await tester.pumpAndSettle();
      final tools = tester.getRect(find.byType(DecorTray));
      expect(tester.getRect(week(27)).bottom, lessThanOrEqualTo(tools.top));

      await tester.tap(find.text('완료'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarFilterBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    for (final height in [844.0, 956.0]) {
      testWidgets('its title is clear of the bar on top of $height', (
        tester,
      ) async {
        final duty = await open(tester, size: Size(393, height));
        final title = find.byType(MonthTitleTape);
        final before = tester.getRect(title);
        duty.decor.start();
        await tester.pumpAndSettle();
        final bar = DuitTopAppBarSliver.extentOf(tester.element(title));
        // Where the blur under it has all but ended.
        expect(tester.getRect(title).top, greaterThan(bar + 24));
        // And nothing of the card is left between the two.
        expect(
          tester.getRect(find.byType(SkyFrame)).bottom,
          lessThanOrEqualTo(bar + .5),
        );
        // And the page comes back to where it was.
        duty.decor.stop();
        await tester.pumpAndSettle();
        expect(tester.getRect(title), before);
      });
    }

    testWidgets('a tap goes to another day, and an item can be carried', (
      tester,
    ) async {
      final duty = await open(tester);
      duty.decor.start();
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getRect(header(17)).center);
      await tester.pumpAndSettle();
      expect(duty.decor.day, day(17));
      duty.decor.putItem(duty.decor.itemOn(day(10))!);
      await tester.pumpAndSettle();
      expect(onLayer(ItemPicture), findsNWidgets(2));

      final from = tester.getRect(header(17)).center;
      final to = tester.getRect(header(22)).center;
      final item = tester.getRect(onLayer(ItemPicture).last).center;
      await tester.dragFrom(item, to - from);
      await tester.pumpAndSettle();
      expect(duty.decor.decor.items.keys, unorderedEquals([day(10), day(22)]));
      expect(duty.calendar.currentDate, DateTime(2026, 12));
      expect(tester.takeException(), isNull);
    });

    testWidgets('what is worked on stays in sight on a small page', (
      tester,
    ) async {
      final duty = await open(
        tester,
        size: const Size(360, 640),
        textScale: 1.5,
      );
      duty.decor.start(day: day(31));
      await tester.pumpAndSettle();
      final tools = tester.getRect(find.byType(DecorTray));
      final bar = tester.getRect(find.byType(HomeAppBar));
      Rect frame() => tester.getRect(find.byKey(const ValueKey('spot')));
      expect(frame().bottom, lessThanOrEqualTo(tools.top));
      expect(frame().top, greaterThanOrEqualTo(bar.bottom));
      duty.decor.choose(day(1));
      await tester.pumpAndSettle();
      expect(frame().bottom, lessThanOrEqualTo(tools.top));
      expect(frame().top, greaterThanOrEqualTo(bar.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the choice of a paper shows the ground of a scene', (
      tester,
    ) async {
      final duty = await open(tester, paper: PixelScene.camp);
      duty.decor.start(tool: DecorTool.paper);
      await tester.pumpAndSettle();
      final tools = tester.getRect(find.byType(DecorTray));
      final paper = tester.getRect(find.byType(PixelSceneView));
      // All of it: its foot is on the page.
      expect(paper.bottom, lessThanOrEqualTo(tools.top));
      expect(
        paper.bottom - tester.getRect(week(27)).bottom,
        greaterThanOrEqualTo(120),
      );
    });

    testWidgets('it can be turned to another month', (tester) async {
      final duty = await open(tester, paper: const SceneOfTheMonth());
      duty.decor.start();
      await tester.pumpAndSettle();
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      expect(duty.calendar.currentDate, DateTime(2027));
      expect(
        tester.widget<PixelSceneView>(find.byType(PixelSceneView)).scene,
        PixelScene.of(1),
      );
      expect(find.byType(CalendarAgenda), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('the day counted down to', () {
    Finder card() => find.bySemanticsLabel(RegExp('^디데이, 크리스마스 이브까지 16일'));

    testWidgets('stands under the month', (tester) async {
      await open(tester, size: const Size(390, 1400));
      expect(card(), findsOneWidget);
      expect(
        tester.getRect(card()).top,
        greaterThanOrEqualTo(
          tester.getRect(find.byType(CalendarFilterBar)).bottom,
        ),
      );
    });

    testWidgets('stands under the month while it is chosen', (tester) async {
      final duty = await open(tester);
      duty.decor.start(tool: DecorTool.dDay);
      await tester.pumpAndSettle();
      final tools = tester.getRect(find.byType(DecorTray));
      expect(
        tester.getRect(card()).top,
        greaterThanOrEqualTo(tester.getRect(week(27)).bottom),
      );
      expect(tester.getRect(card()).bottom, lessThanOrEqualTo(tools.top));
    });

    testWidgets('opens its day', (tester) async {
      await open(tester);
      await tester.ensureVisible(card());
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getRect(card()).center);
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(find.text('12월 24일 (목)'), findsOneWidget);
    });

    testWidgets('is not in months before today or after it', (tester) async {
      final duty = await open(tester, size: const Size(390, 1400));
      for (final month in [DateTime(2026, 11), DateTime(2027)]) {
        duty.calendar.showMonth(month);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp('^디데이')), findsNothing);
      }
    });
  });

  group('in a wide window', () {
    const size = Size(1200, 900);

    testWidgets('a paper is a sheet beside the day', (tester) async {
      await open(tester, size: size, paper: PixelScene.bloom);
      final paper = tester.getRect(find.byType(PaperCard));
      final agenda = tester.getRect(find.byType(CalendarAgenda));
      expect(paper.right, lessThan(agenda.left));
      // Its whole ground is there.
      expect(
        tester.getRect(find.byType(PixelSceneView)).bottom,
        closeTo(paper.bottom, 1),
      );
    });

    testWidgets('the day stays while the tools are at the foot', (
      tester,
    ) async {
      final duty = await open(
        tester,
        // They stand beside the month in a larger one.
        size: const Size(1000, 900),
        paper: PlainPaper.dot,
      );
      duty.decor.start();
      await tester.pumpAndSettle();
      expect(find.byType(CalendarAgenda), findsOneWidget);
      await tester.tapAt(tester.getRect(header(3)).center);
      await tester.pumpAndSettle();
      expect(duty.decor.day, day(3));
      // All of it can be brought over them.
      await tester.ensureVisible(week(27));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(week(27)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(DecorTray)).top),
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('everything fits in the largest text and in the dark', (
    tester,
  ) async {
    final duty = await open(
      tester,
      textScale: 2,
      isDark: true,
      paper: PixelScene.moon,
      jobsOnTenth: 4,
    );
    expect(tester.takeException(), isNull);
    for (final tool in DecorTool.values) {
      duty.decor.start(tool: tool);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tool.name);
    }
  });
}
