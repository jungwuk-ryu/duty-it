import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/sticker_bag_view.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_card.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/scene_choices.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tape_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/main/widgets/calendar_tray.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

void main() {
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DateTime day(int of) => DateTime.utc(2026, 12, of);

  /// The calendar with the tools at its foot.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    double keyboard = 0,
  }) async {
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(viewInsets: EdgeInsets.only(bottom: keyboard)),
          child: const Scaffold(
            extendBody: true,
            body: DutyCalendarView(),
            bottomNavigationBar: CalendarTraySwitcher(
              child: SizedBox(height: 60),
            ),
          ),
        ),
      ),
      size: size,
      textScale: textScale,
    );
  }

  Finder inTray(Finder finder) =>
      find.descendant(of: find.byType(DecorTray), matching: finder);

  Finder cellOf(String label) => inTray(
    find.byWidgetPredicate(
      (widget) => widget is TrayCell && widget.label == label,
    ),
  );

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// Everything the calendar shows of items.
  List<DecorItem> items(WidgetTester tester) => tester
      .widgetList<ItemPicture>(
        find.descendant(
          of: find.byType(DecorLayer),
          matching: find.byType(ItemPicture),
        ),
      )
      .map((picture) => picture.item)
      .toList();

  testWidgets('comes in the place of the bar and goes with it', (tester) async {
    final duty = await openDecorated();
    await pump(tester);
    expect(find.byType(DecorTray), findsNothing);
    duty.decor.start(day: day(10));
    await tester.pumpAndSettle();
    expect(find.byType(DecorTray), findsOneWidget);
    expect(inTray(find.text('12월 10일 (목)')), findsOneWidget);
    expect(inTray(find.text('콩이 · 끌어서 옮기기')), findsOneWidget);
    await tap(tester, inTray(find.text('완료')));
    expect(find.byType(DecorTray), findsNothing);
    expect(duty.decor.isOn.value, isFalse);
  });

  group('items', () {
    testWidgets('stand where they are put, and go back a step at a time', (
      tester,
    ) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(day: day(12));
      await tester.pumpAndSettle();
      expect(items(tester), [DecorItem.kong]);
      IconButton undo() => tester.widget(
        find.ancestor(
          of: inTray(find.byIcon(Icons.undo_rounded)),
          matching: find.byType(IconButton),
        ),
      );
      expect(undo().onPressed, isNull);

      await tap(tester, cellOf('하트'));
      expect(items(tester), [DecorItem.kong, DecorItem.heart]);
      expect(tester.widget<TrayCell>(cellOf('하트')).isOn, isTrue);
      await tap(tester, cellOf('별'));
      expect(items(tester), [DecorItem.kong, DecorItem.star]);
      await tap(tester, find.byTooltip('되돌리기'));
      expect(items(tester), [DecorItem.kong, DecorItem.heart]);
      await tap(tester, find.byTooltip('다시 하기'));
      expect(items(tester), [DecorItem.kong, DecorItem.star]);
      await tap(tester, inTray(find.text('떼기')));
      expect(items(tester), [DecorItem.kong]);
    });

    testWidgets('are offered by the day and by the pack', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(day: day(10));
      await tester.pumpAndSettle();
      List<DecorItem> offered() => tester
          .widgetList<ItemCell>(inTray(find.byType(ItemCell)))
          .map((cell) => cell.item)
          .toList();
      expect(offered().first, DecorItem.moon);
      expect(offered(), contains(DecorItem.kong));
      await tap(tester, inTray(find.text('간호 생활')));
      expect(offered(), DecorItem.of(DecorPack.nursing));
      await tap(tester, inTray(find.text('추천')));
      expect(offered().first, DecorItem.moon);
    });

    testWidgets('stay on their days as the arrows go to another', (
      tester,
    ) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(day: day(10));
      await tester.pumpAndSettle();
      final next = inTray(find.byTooltip('다음 날'));
      final at = tester.getCenter(next);
      await tap(tester, next);
      expect(duty.decor.decor.items.keys, [day(10)]);
      expect(inTray(find.text('12월 11일 (금)')), findsOneWidget);
      expect(inTray(find.text('11일')), findsOneWidget);
      // Nothing else comes under the finger, whatever can be done there.
      expect(inTray(find.text('떼기')), findsNothing);
      expect(tester.getCenter(next), at);
      await tap(tester, inTray(find.text('겨울')));
      expect(tester.getCenter(next), at);
      await tap(tester, inTray(find.byTooltip('전날')));
      expect(inTray(find.text('12월 10일 (목)')), findsOneWidget);
      expect(inTray(find.text('떼기')), findsOneWidget);
    });
  });

  testWidgets('a tape gets its length and its words', (tester) async {
    final duty = await openDecorated();
    await pump(tester);
    duty.decor.start(tool: DecorTool.tape, day: day(17));
    await tester.pumpAndSettle();
    expect(
      findTextContaining('무늬를 누르면 12월 17일부터 붙여요. 같은 근무가 이어지면'),
      findsOneWidget,
    );
    await tap(tester, cellOf('물방울'));
    // The three days off from there.
    expect(inTray(find.text('3일')), findsOneWidget);
    await tap(tester, find.byTooltip('하루 줄이기'));
    expect(inTray(find.text('2일')), findsOneWidget);
    // Not over the end of the week.
    await tap(tester, find.byTooltip('하루 늘리기'));
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(
              of: inTray(find.byIcon(Icons.add_rounded)),
              matching: find.byType(IconButton),
            ),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(inTray(find.byType(TextField)), '부산 ');
    await tester.pumpAndSettle();
    expect(duty.decor.tape?.tape.text, '부산');
    // The space is still there to go on from.
    expect(
      tester.widget<TextField>(inTray(find.byType(TextField))).controller?.text,
      '부산 ',
    );
    await tester.enterText(inTray(find.byType(TextField)), '부산 여행');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(DecorLayer),
        matching: find.text('부산 여행'),
      ),
      findsOneWidget,
    );
    // All that was written is one step.
    await tap(tester, find.byTooltip('되돌리기'));
    expect(duty.decor.tape?.tape.text, '');
    expect(
      tester.widget<TextField>(inTray(find.byType(TextField))).controller?.text,
      '',
    );
    await tap(tester, inTray(find.text('떼기')));
    expect(duty.decor.tape, isNull);
  });

  testWidgets('a field belongs to the day it writes on', (tester) async {
    final duty = await openDecorated();
    await pump(tester);
    duty.decor.start(tool: DecorTool.text, day: day(14));
    await tester.pumpAndSettle();
    String? typed() => tester
        .widget<TextField>(inTray(find.byType(TextField)))
        .controller
        ?.text;
    expect(typed(), '치과');
    duty.decor.choose(day(15));
    await tester.pumpAndSettle();
    expect(typed(), '');
    await tester.enterText(inTray(find.byType(TextField)), '회식');
    await tester.pumpAndSettle();
    expect(duty.decor.decor.tapes[day(15)]?.isMemo, isTrue);
    expect(duty.decor.decor.tapes[day(14)]?.text, '치과');

    await tap(tester, inTray(find.text('이달 제목')));
    expect(typed(), '올해의 끝자락');
    expect(inTray(find.byType(TapeCell)), findsWidgets);
    await tap(tester, cellOf('물방울'));
    expect(
      duty.decor.decor.titleOf(DateTime(2026, 12))?.pattern,
      TapePattern.dot,
    );
  });

  group('a tap on the title of the month', () {
    TextField field(WidgetTester tester) =>
        tester.widget<TextField>(inTray(find.byType(TextField)));

    testWidgets('has it typed anew right away', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      expect(duty.decor.isOn.value, isFalse);
      await tap(tester, find.byType(MonthTitleTape));
      expect(duty.decor.isOn.value, isTrue);
      expect(duty.decor.tool.value, DecorTool.text);
      expect(field(tester).controller?.text, '올해의 끝자락');
      expect(tester.testTextInput.isVisible, isTrue);

      tester.testTextInput.enterText('새해 준비');
      await tester.pumpAndSettle();
      expect(duty.decor.decor.titleOf(DateTime(2026, 12))?.text, '새해 준비');
      expect(
        find.descendant(
          of: find.byType(MonthTitleTape),
          matching: find.text('새해 준비'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('has it stand clear of the bar', (tester) async {
      await openDecorated();
      await pump(tester, keyboard: 336);
      await tap(tester, find.byType(MonthTitleTape));
      final bar = DuitTopAppBarSliver.extentOf(
        tester.element(find.byType(DutyCalendarView)),
      );
      final title = tester.getRect(find.byType(MonthTitleTape));
      // The bar blurs what is right under it.
      expect(title.top, greaterThanOrEqualTo(bar + 32));
      expect(
        title.bottom,
        lessThan(tester.getRect(find.byType(DecorTray)).top),
      );
    });

    testWidgets('leads there from another tool as well', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(tool: DecorTool.text, day: day(14));
      await tester.pumpAndSettle();
      expect(field(tester).controller?.text, '치과');
      expect(tester.testTextInput.isVisible, isFalse);
      await tap(tester, find.byType(MonthTitleTape));
      expect(field(tester).controller?.text, '올해의 끝자락');
      expect(tester.testTextInput.isVisible, isTrue);
      // Once more, while it is typed in.
      await tap(tester, find.byType(MonthTitleTape));
      expect(tester.testTextInput.isVisible, isTrue);
      // The steps back are still those of the whole visit.
      tester.testTextInput.enterText('');
      await tester.pumpAndSettle();
      expect(find.byType(MonthTitleTape), findsNothing);
      await tap(tester, find.byTooltip('되돌리기'));
      expect(field(tester).controller?.text, '올해의 끝자락');
    });

    testWidgets('is offered to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await openDecorated();
      await pump(tester);
      expect(
        tester.getSemantics(find.byType(MonthTitleTape)),
        isSemantics(
          label: '이달 제목, 올해의 끝자락',
          isButton: true,
          hasTapAction: true,
          onTapHint: '고치기',
        ),
      );
      semantics.dispose();
    });
  });

  testWidgets('what could tell who a patient is can be covered', (
    tester,
  ) async {
    final duty = await openDecorated();
    await pump(tester);
    duty.decor.start(tool: DecorTool.text, day: day(21));
    await tester.pumpAndSettle();
    expect(findText('환자를 알아볼 수 있는 정보 같아요'), findsNothing);
    await tester.enterText(inTray(find.byType(TextField)), '302호 면담');
    await tester.pumpAndSettle();
    expect(findText('환자를 알아볼 수 있는 정보 같아요'), findsOneWidget);
    expect(findText('병실 호수 1개'), findsOneWidget);
    await tap(tester, inTray(find.text('가려서 적기')));
    expect(findText('환자를 알아볼 수 있는 정보 같아요'), findsNothing);
    expect(duty.decor.tape?.tape.text, isNot(contains('302')));
    expect(duty.decor.tape?.tape.text, contains('면담'));
  });

  testWidgets('a day is counted down to with a tap, and named', (tester) async {
    final duty = await openDecorated(isBare: true);
    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        phoneEvent('강릉 여행', DateTime(2026, 12, 18), to: DateTime(2026, 12, 20)),
        phoneEvent('치과', DateTime(2026, 12, 20), hours: '10:00-11:00'),
      ],
    );
    await pump(tester);
    duty.decor.start(tool: DecorTool.dDay, day: day(10));
    await tester.pumpAndSettle();
    expect(findText('달력에서 누르거나 위에서 고르기'), findsOneWidget);
    // A trip is offered for the day it begins, not for each of its days.
    expect(inTray(find.textContaining('강릉 여행')), findsOneWidget);
    expect(inTray(find.text('치과 12/20')), findsOneWidget);
    await tap(tester, inTray(find.text('강릉 여행 12/18')));
    expect(duty.decor.dDay?.date, day(18));
    expect(inTray(find.text('12월 18일 (금)')), findsOneWidget);
    Finder card(String words) => find.descendant(
      of: find.byType(DDayCard),
      matching: find.bySemanticsLabel(RegExp(words)),
    );
    expect(card('강릉 여행까지 근무 .번, 10일 뒤'), findsOneWidget);
    await tester.enterText(inTray(find.byType(TextField)), '바다');
    await tester.pumpAndSettle();
    expect(card('바다까지 근무'), findsOneWidget);
    await tap(tester, inTray(find.text('그만 세기')));
    expect(duty.decor.dDay, isNull);
  });

  testWidgets('papers are laid out at once', (tester) async {
    final duty = await openDecorated();
    await pump(tester);
    duty.decor.start(tool: DecorTool.paper);
    await tester.pumpAndSettle();
    expect(inTray(find.text('12월 전체')), findsOneWidget);
    // This month's own scene comes first.
    expect(cellOf('눈 오는 마을, 12월 풍경'), findsOneWidget);
    await tap(tester, cellOf('눈 오는 마을, 12월 풍경'));
    expect(duty.decor.decor.paper, PixelScene.snow);
    await tap(tester, inTray(find.text('밤')));
    expect(duty.decor.decor.isAlwaysNight, isTrue);
    expect(duty.decorBook.scenesMove.value, isTrue);
    await tap(tester, inTray(find.text('움직임')));
    expect(duty.decorBook.scenesMove.value, isFalse);
    await tap(tester, inTray(find.text('종이 속지')));
    await tap(tester, cellOf('모눈'));
    expect(duty.decor.decor.paper, PlainPaper.grid);
    await tap(tester, cellOf('기본, 속지 없음'));
    expect(duty.decor.decor.paper, isNull);
  });

  testWidgets('a bag is filled with what somebody likes', (tester) async {
    final duty = await openDecorated();
    await pump(tester);
    duty.decor.start(tool: DecorTool.paper);
    await tester.pumpAndSettle();
    expect(find.byType(BagGoods), findsNothing);
    await tap(tester, cellOf('스티커 팩, 기울이면 굴러다니는 스티커'));
    expect(duty.decor.decor.paper, StickerBag.mixed);
    expect(tester.takeException(), isNull);
    // It lies behind the calendar, with the way to hold it still beside it.
    expect(
      find.descendant(
        of: find.byType(CalendarPaper),
        matching: find.byType(StickerBagView),
      ),
      findsOneWidget,
    );
    expect(find.byType(SceneMotionButton), findsOneWidget);

    Finder goods(String label) =>
        find.descendant(of: find.byType(BagGoods), matching: find.text(label));
    expect(goods('골고루'), findsOneWidget);
    // There is none of one's own to put in.
    expect(goods(DecorPack.own.shortLabel), findsNothing);
    await tap(tester, goods(DecorPack.nursing.shortLabel));
    expect(duty.decor.decor.paper, StickerBag.nursing);
    // It is the same bag all the while.
    expect(
      tester.widget<TrayCell>(cellOf('스티커 팩, 기울이면 굴러다니는 스티커')).isOn,
      isTrue,
    );
    await tap(tester, inTray(find.text('밤')));
    expect(duty.decor.decor.isAlwaysNight, isTrue);
    await tap(tester, cellOf('기본, 속지 없음'));
    expect(find.byType(BagGoods), findsNothing);
  });

  group('an account is offered', () {
    Future<DutySpaceFixture> open(WidgetTester tester) async {
      final duty = await DutySpaceFixture.open(
        ids: 'D D E',
        account: (now) => FakeDutyApi(now: now)..uid = null,
      );
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      await pump(tester);
      return duty;
    }

    Future<void> close(WidgetTester tester, DutySpaceFixture duty) async {
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      duty.sync.onClose();
    }

    testWidgets('once, after something was put there', (tester) async {
      final duty = await open(tester);
      duty.decor.start(day: day(2));
      await tester.pumpAndSettle();
      await tap(tester, inTray(find.text('완료')));
      expect(findText('이 기기에 저장했어요'), findsNothing);

      duty.decor.start(day: day(2));
      await tester.pumpAndSettle();
      await tap(tester, cellOf('하트'));
      await tap(tester, inTray(find.text('완료')));
      expect(findText('이 기기에 저장했어요'), findsOneWidget);
      expect(find.text('다른 기기에서도 보기'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();

      duty.decor.start(day: day(2));
      await tester.pumpAndSettle();
      await tap(tester, cellOf('별'));
      await tap(tester, inTray(find.text('완료')));
      expect(findText('이 기기에 저장했어요'), findsNothing);
      await close(tester, duty);
    });
  });

  testWidgets('fits a small phone, large text and a keyboard', (tester) async {
    final duty = await openDecorated();
    for (final (size, textScale, keyboard) in const [
      (Size(320, 568), 1.0, 0.0),
      (Size(320, 568), 1.0, 253.0),
      (Size(390, 844), 2.0, 0.0),
      (Size(390, 844), 2.0, 336.0),
      (Size(900, 700), 1.0, 0.0),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await pump(tester, size: size, textScale: textScale, keyboard: keyboard);
      for (final tool in DecorTool.values) {
        duty.decor.start(tool: tool, day: day(8));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size $tool');
        final tray = tester.getRect(find.byType(DecorTray));
        expect(tray.bottom, lessThanOrEqualTo(size.height - keyboard));
        expect(tray.top, greaterThan(0));
        duty.decor.stop();
        await tester.pumpAndSettle();
      }
    }
  });

  group('the calendar', () {
    testWidgets('chooses a day instead of opening it', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(day: day(10));
      await tester.pumpAndSettle();
      await tap(tester, find.bySemanticsLabel(RegExp('^12월 16일')));
      expect(duty.decor.day, day(16));
      expect(inTray(find.text('12월 16일 (수)')), findsOneWidget);
      expect(find.text('바꾸기'), findsNothing);
    });

    testWidgets('has an item carried to another day', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(day: day(10));
      await tester.pumpAndSettle();
      final item = find.descendant(
        of: find.byType(DecorLayer),
        matching: find.byType(ItemPicture),
      );
      final cell = tester.getSize(find.bySemanticsLabel(RegExp('^12월 16일')));
      final finger = await tester.startGesture(tester.getCenter(item));
      await finger.moveBy(Offset(-cell.width, 0));
      await tester.pump();
      await finger.moveBy(Offset(-cell.width, 0));
      await tester.pump();
      // Not there yet.
      expect(duty.decor.decor.items.keys, [day(10)]);
      await finger.up();
      await tester.pumpAndSettle();
      expect(duty.decor.decor.items.keys, [day(8)]);
      expect(duty.decor.day, day(8));
      await tap(tester, find.byTooltip('되돌리기'));
      expect(duty.decor.decor.items.keys, [day(10)]);
    });

    testWidgets('leads from a tape to its words', (tester) async {
      final duty = await openDecorated();
      await pump(tester);
      duty.decor.start(day: day(10));
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: find.byType(DecorLayer),
          matching: find.widgetWithText(TapeStrip, '나이트 3일'),
        ),
      );
      expect(duty.decor.tool.value, DecorTool.tape);
      expect(duty.decor.day, day(7));
      expect(inTray(find.byType(TextField)), findsOneWidget);
    });

    testWidgets('keeps the day in sight', (tester) async {
      final duty = await openDecorated();
      await pump(tester, size: const Size(390, 640));
      Future<void> choose(int of) async {
        duty.decor.choose(day(of));
        await tester.pumpAndSettle();
        final cell = tester.getRect(
          find.bySemanticsLabel(RegExp('^12월 $of일')).first,
        );
        final tray = tester.getRect(find.byType(DecorTray));
        expect(cell.top, greaterThan(60), reason: '$of');
        expect(cell.bottom, lessThan(tray.top + 8), reason: '$of');
      }

      duty.decor.start(day: day(8));
      await tester.pumpAndSettle();
      await choose(29);
      await choose(2);
      await choose(16);
    });
  });
}
