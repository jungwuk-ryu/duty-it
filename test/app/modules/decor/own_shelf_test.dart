import 'dart:async';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_layer.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_items_grid.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_landing.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/main/widgets/calendar_tray.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/plus_shop.dart';
import '../../../helpers/shown_text.dart';

void main() {
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DateTime day(int of) => DateTime.utc(2026, 12, of);

  /// The one after the other, a minute apart.
  Future<List<String>> make(DutySpaceFixture duty, List<String> names) async {
    final ids = <String>[];
    for (final (index, name) in names.indexed) {
      duty.now = duty.now.add(const Duration(minutes: 1));
      ids.add(
        await duty.decorBook.addItem(
          ownPicture(0x203010 * (index + 1)),
          name: name,
          look: OwnLook.photo,
        ),
      );
    }
    return ids;
  }

  /// The calendar with a server that takes [items], or none.
  Future<({DutySpaceFixture duty, List<String> ids})> open(
    WidgetTester tester, {
    List<String> items = const [],
    PlusLine? plus,
    FakePlusShop? shop,
    bool isOffered = true,
    Size size = const Size(390, 844),
  }) async {
    late DutySpaceFixture duty;
    late List<String> ids;
    await tester.runAsync(() async {
      duty = await openDecorated(
        plus: isOffered ? plus ?? PlusLine() : null,
        shop: shop,
        pictures: MemoryPictures(),
      );
      ids = await make(duty, items);
    });
    await pumpDutyPage(
      tester,
      const Scaffold(
        extendBody: true,
        body: DutyCalendarView(),
        bottomNavigationBar: CalendarTraySwitcher(child: SizedBox(height: 60)),
      ),
      size: size,
      routes: [
        GetPage<void>(
          name: Routes.OWN_ITEM,
          page: () => Scaffold(
            body: TextButton(
              onPressed: () {
                (Get.arguments as OwnItemVisit).made = ids.last;
                Get.back<void>();
              },
              child: const Text('스티커 만들기 화면'),
            ),
          ),
        ),
      ],
    );
    return (duty: duty, ids: ids);
  }

  Finder inTray(Finder finder) =>
      find.descendant(of: find.byType(DecorTray), matching: finder);

  Finder cellOf(Pattern label) => inTray(
    find.byWidgetPredicate(
      (widget) =>
          widget is TrayCell && label.matchAsPrefix(widget.label) != null,
    ),
  );

  List<String> shelf(WidgetTester tester) => [
    for (final cell in tester.widgetList<ItemCell>(
      inTray(find.byType(ItemCell)),
    ))
      cell.item.name,
  ];

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('has no place where the server knows nothing of it', (
    tester,
  ) async {
    final (:duty, ids: _) = await open(tester, isOffered: false);
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    expect(inTray(find.text('추천')), findsOneWidget);
    expect(inTray(find.text('내 스티커')), findsNothing);
    expect(cellOf('사진으로 내 스티커 만들기'), findsNothing);
  });

  testWidgets('leads to the first one, which stands on the day then', (
    tester,
  ) async {
    final (:duty, :ids) = await open(tester, items: ['보리']);
    // As if it were only made on the page.
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    await tap(tester, cellOf('사진으로 내 스티커 만들기, 10칸 중 1칸 씀'));
    await tap(tester, find.text('스티커 만들기 화면'));
    expect(duty.decorBook.decor.value.items[day(21)], ids.single);
    expect(inTray(findText('만든 스티커를 붙였어요')), findsOneWidget);
    expect(duty.decor.pack.value, DecorPack.own);
    expect(tester.widget<TrayCell>(cellOf('보리')).isOn, isTrue);

    // Where something stands already, that stays.
    duty.decor.choose(day(10));
    await tester.pumpAndSettle();
    await tap(tester, cellOf('사진으로 내 스티커 만들기'));
    await tap(tester, find.text('스티커 만들기 화면'));
    expect(duty.decorBook.decor.value.items[day(10)], DecorItem.kong.id);
    expect(inTray(findText('빈 날을 누르면 붙어요')), findsOneWidget);
  });

  testWidgets('a new one waits for a day of its own', (tester) async {
    final (:duty, :ids) = await open(tester, items: ['보리', '컵']);
    Map<DateTime, String> items() => duty.decorBook.decor.value.items;
    Future<void> makeOn(DateTime day) async {
      duty.decor.start(day: day);
      await tester.pumpAndSettle();
      await tap(tester, cellOf('사진으로 내 스티커 만들기'));
      await tap(tester, find.text('스티커 만들기 화면'));
    }

    // It is the one that is chosen, not the one on the day.
    await makeOn(day(10));
    expect(tester.widget<TrayCell>(cellOf('컵')).isOn, isTrue);
    expect(inTray(find.text('떼기')), findsNothing);
    duty.decor.choose(day(21));
    await tester.pumpAndSettle();
    expect(items()[day(21)], ids.last);
    expect(items()[day(10)], DecorItem.kong.id);
    expect(inTray(findText('만든 스티커를 붙였어요')), findsOneWidget);
    // Only once.
    duty.decor.choose(day(22));
    await tester.pumpAndSettle();
    expect(items()[day(22)], isNull);

    // The arrows only go to a day, and put nothing there.
    await makeOn(day(10));
    await tap(tester, inTray(find.byTooltip('다음 날')));
    expect(duty.decor.day, day(11));
    expect(items()[day(11)], isNull);
    expect(inTray(findText('빈 날을 누르면 붙어요')), findsOneWidget);
    await tap(tester, cellOf('컵'));
    expect(items()[day(11)], ids.last);

    // A day that has one is gone to as ever, and nothing waits any more.
    await makeOn(day(10));
    duty.decor.choose(day(21));
    duty.decor.choose(day(22));
    await tester.pumpAndSettle();
    expect(items()[day(21)], ids.last);
    expect(items()[day(22)], isNull);

    // Nor does it after something else was done.
    await makeOn(day(10));
    duty.decor.take(DecorTool.tape);
    duty.decor.take(DecorTool.item);
    duty.decor.choose(day(22));
    await tester.pumpAndSettle();
    expect(items()[day(22)], isNull);
  });

  testWidgets('one can be made from any pack', (tester) async {
    final (:duty, :ids) = await open(tester, items: ['보리']);
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    for (final pack in [null, DecorPack.nursing, DecorPack.winter]) {
      duty.decor.pack.value = pack;
      await tester.pumpAndSettle();
      // It is the first of them all.
      final first = find.byType(TrayCell).evaluate().first.widget as TrayCell;
      expect(first.label, '사진으로 내 스티커 만들기, 10칸 중 1칸 씀');
      expect(inTray(find.text('만들기')), findsOneWidget);
    }
    duty.decor.pack.value = null;
    await tester.pumpAndSettle();
    await tap(tester, cellOf('사진으로 내 스티커 만들기'));
    await tap(tester, find.text('스티커 만들기 화면'));
    expect(duty.decorBook.decor.value.items[day(21)], ids.single);
    expect(duty.decor.pack.value, DecorPack.own);
  });

  testWidgets('one made from the sheet of a day stands on that day', (
    tester,
  ) async {
    final (:duty, :ids) = await open(tester, size: const Size(390, 1200));
    Finder inSheet(Finder finder) =>
        find.descendant(of: find.byType(DutyDaySheet), matching: finder);
    for (final of in [21, 10]) {
      unawaited(
        DutyDaySheet.show(
          tester.element(find.byType(DutyCalendarView)),
          day(of),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, inSheet(find.text('만들기')));
      // It is not among the others before the page is open.
      await tester.runAsync(
        () async => ids.addAll(await make(duty, ['보리 $of'])),
      );
      await tap(tester, find.text('스티커 만들기 화면'));
      // Also where there was something else.
      expect(duty.decorBook.decor.value.items[day(of)], ids.last);
      final cells = tester.widgetList<ItemCell>(inSheet(find.byType(ItemCell)));
      expect(cells.where((cell) => cell.isOn).single.item.name, '보리 $of');
      // It goes on where it was.
      expect(duty.decor.isOn.value, isFalse);
      Navigator.of(tester.element(find.byType(DutyDaySheet))).pop();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('stands on the day once it has come to its cell', (tester) async {
    final (:duty, :ids) = await open(tester, items: ['보리']);
    final onDay = find.descendant(
      of: find.byType(DecorLayer),
      matching: find.byWidgetPredicate(
        (widget) => widget is ItemPicture && widget.item.id == ids.single,
      ),
    );
    addTearDown(() => StickerLanding.expected.value = null);
    StickerLanding.expected.value = ids.single;
    duty.decor.start(day: day(21));
    duty.decor.takeOwnItem(ids.single);
    await tester.pumpAndSettle();
    expect(duty.decorBook.decor.value.items[day(21)], ids.single);
    expect(shelf(tester), ['보리']);
    expect(onDay, findsNothing);
    StickerLanding.expected.value = null;
    await tester.pumpAndSettle();
    expect(onDay, findsOneWidget);
  });

  testWidgets('shows the newest first, and what is still free', (tester) async {
    final (:duty, ids: _) = await open(tester, items: ['보리', '컵', '기타']);
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    expect(shelf(tester), ['기타', '컵', '보리']);
    expect(
      inTray(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is DashedOutlinePainter,
        ),
      ),
      findsNWidgets(2),
    );
    await tap(tester, cellOf('기타'));
    expect(duty.decor.item?.name, '기타');
    // They can be managed whatever is on the day, and from the same place.
    final manage = inTray(find.text('관리'));
    final at = tester.getCenter(manage);
    await tap(tester, inTray(find.text('떼기')));
    expect(inTray(find.text('떼기')), findsNothing);
    expect(tester.getCenter(manage), at);
  });

  testWidgets('places that are out of sight are only counted', (tester) async {
    final (:duty, ids: _) = await open(
      tester,
      items: ['보리'],
      plus: PlusLine()..answers[PlusLine.minePath] = PlusLine.paying,
    );
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    expect(inTray(find.text('1/100')), findsOneWidget);
    expect(
      inTray(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is DashedOutlinePainter,
        ),
      ),
      findsNWidgets(4),
    );
  });

  /// Opens the tray wide, with all that somebody made.
  Future<({DutySpaceFixture duty, List<String> ids})> sort(
    WidgetTester tester, {
    required List<String> items,
    PlusLine? plus,
    FakePlusShop? shop,
    Size size = const Size(390, 844),
  }) async {
    final opened = await open(
      tester,
      items: items,
      plus: plus,
      shop: shop,
      size: size,
    );
    opened.duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    await tap(tester, inTray(find.text('관리')));
    return opened;
  }

  Finder inGrid(Finder finder) =>
      find.descendant(of: find.byType(OwnItemsGrid), matching: finder);

  /// An item in the grid, by the way to throw it away.
  Finder removes(String name) => inGrid(
    find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label == '$name 지우기',
    ),
  );

  List<String> names(DutySpaceFixture duty) => [
    for (final item in duty.decorBook.decor.value.own.values) item.name,
  ];

  testWidgets('the tray opens wide to throw some away', (tester) async {
    final (:duty, :ids) = await open(tester, items: ['보리', '컵']);
    duty.decorBook
      ..putItem(day(18), ids.first)
      ..putItem(day(25), ids.first);
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    final Rect(:top, :bottom) = tester.getRect(find.byType(DecorTray));
    await tap(tester, inTray(find.text('관리')));
    final wide = tester.getRect(find.byType(DecorTray));
    expect(wide.top, lessThan(top - 40));
    expect(wide.bottom, bottom);
    expect(inTray(find.text('끌어서 순서를 바꿔요')), findsOneWidget);
    expect(inTray(find.text('겨울')), findsNothing);
    expect(inGrid(find.byType(FreePlace)), findsNWidgets(3));

    // Away with one touch, and back with another.
    await tap(tester, removes('보리'));
    expect(names(duty), ['컵']);
    expect(duty.decorBook.decor.value.items[day(18)], isNull);
    expect(inTray(find.text('지웠어요 · 2곳에서도 뗐어요')), findsOneWidget);
    expect(inGrid(find.byType(FreePlace)), findsNWidgets(4));
    await tap(tester, inTray(find.byTooltip('되돌리기')));
    expect(names(duty), ['컵', '보리']);
    expect(duty.decorBook.decor.value.items[day(18)], ids.first);
    expect(removes('보리'), findsOneWidget);

    await tap(tester, removes('컵'));
    expect(inTray(find.text('지웠어요')), findsOneWidget);
    await tap(tester, removes('보리'));
    expect(inGrid(find.byType(FreePlace)), findsNWidgets(5));

    // Done with these, not with the calendar.
    await tap(tester, inTray(find.text('완료')));
    expect(find.byType(OwnItemsGrid), findsNothing);
    expect(duty.decor.isOn.value, isTrue);
    expect(tester.getRect(find.byType(DecorTray)).top, top);
    expect(inTray(findText('사진 속 물건으로 만들어요')), findsOneWidget);
    await tap(tester, inTray(find.text('완료')));
    expect(duty.decor.isOn.value, isFalse);
  });

  testWidgets('they are dragged into another order', (tester) async {
    final (:duty, ids: _) = await sort(tester, items: ['셋', '둘', '하나']);
    expect(names(duty), ['하나', '둘', '셋']);
    final from = tester.getCenter(removes('하나')) + const Offset(-30, 40);
    final to = tester.getCenter(removes('셋')) + const Offset(-30, 40);
    final finger = await tester.startGesture(from);
    await finger.moveTo(Offset.lerp(from, to, .5)!);
    await tester.pumpAndSettle();
    await finger.moveTo(to);
    await tester.pumpAndSettle();
    // Nothing is decided until it is let go.
    expect(names(duty), ['하나', '둘', '셋']);
    await finger.up();
    await tester.pumpAndSettle();
    expect(names(duty), ['둘', '셋', '하나']);
    await tap(tester, inTray(find.byTooltip('되돌리기')));
    expect(names(duty), ['하나', '둘', '셋']);

    // Past the last one it is the last.
    final again = await tester.startGesture(from);
    await again.moveTo(from + const Offset(30, 0));
    await again.moveTo(tester.getRect(find.byType(OwnItemsGrid)).bottomRight);
    await again.up();
    await tester.pumpAndSettle();
    expect(names(duty), ['둘', '셋', '하나']);

    await tap(tester, inTray(find.text('완료')));
    expect(shelf(tester), ['둘', '셋', '하나']);
  });

  testWidgets('or moved by those who hear the screen', (tester) async {
    final semantics = tester.ensureSemantics();
    final (:duty, ids: _) = await sort(tester, items: ['둘', '하나']);
    void act(String cell, String action) {
      final node = tester.getSemantics(find.bySemanticsLabel(cell));
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: SemanticsAction.customAction,
          nodeId: node.id,
          viewId: tester.view.viewId,
          arguments: CustomSemanticsAction.getIdentifier(
            CustomSemanticsAction(label: action),
          ),
        ),
      );
    }

    act('하나, 2개 중 1번째', '뒤로 옮기기');
    await tester.pumpAndSettle();
    expect(names(duty), ['둘', '하나']);
    act('하나, 2개 중 2번째', '앞으로 옮기기');
    await tester.pumpAndSettle();
    expect(names(duty), ['하나', '둘']);
    semantics.dispose();
  });

  testWidgets('a finger that rests takes one up where they scroll', (
    tester,
  ) async {
    final (:duty, ids: _) = await sort(
      tester,
      items: [for (var i = 20; i > 0; i--) '$i'],
      plus: PlusLine()..answers[PlusLine.minePath] = PlusLine.paying,
    );
    final page = Scrollable.of(tester.element(find.byType(OwnItemsGrid)));
    expect(page.position.maxScrollExtent, greaterThan(0));
    expect(inGrid(find.byType(FreePlace)), findsNothing);
    final first = tester.getCenter(removes('5')) + const Offset(-20, 30);
    await tester.dragFrom(first, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(page.position.pixels, greaterThan(0));
    expect(names(duty).take(3), ['1', '2', '3']);
    page.position.jumpTo(0);
    await tester.pumpAndSettle();

    final finger = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 200));
    await finger.moveTo(tester.getCenter(removes('1')) + const Offset(-20, 30));
    await tester.pump(const Duration(milliseconds: 20));
    await finger.up();
    await tester.pumpAndSettle();
    expect(names(duty).take(3), ['5', '1', '2']);
  });

  testWidgets('a hundred of them are built only where they are in sight', (
    tester,
  ) async {
    final (:duty, :ids) = await open(
      tester,
      items: [for (var i = 100; i > 0; i--) '$i'],
      plus: PlusLine()..answers[PlusLine.minePath] = PlusLine.paying,
    );
    duty.decorBook.putItem(day(21), ids.first);
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    // The one on the day is far down the row, which goes there by itself.
    final cells = inTray(find.byType(TrayCell));
    final picked = find.byWidgetPredicate(
      (widget) => widget is TrayCell && widget.isOn,
    );
    expect(picked, findsOneWidget);
    expect(
      tester.getRect(find.byType(DecorTray)).overlaps(tester.getRect(picked)),
      isTrue,
    );
    expect(cells.evaluate().length, lessThan(20));
    await tap(tester, cells.at(cells.evaluate().length ~/ 2 - 2));
    expect(picked, findsOneWidget);

    await tap(tester, inTray(find.text('관리')));
    expect(inGrid(find.text('100/100')), findsOneWidget);
    expect(removes('1'), findsOneWidget);
    expect(removes('100'), findsNothing);
    final built = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          (widget.properties.label?.endsWith(' 지우기') ?? false),
    );
    expect(inGrid(built).evaluate().length, lessThan(60));

    // All of them are there to be scrolled to.
    final page = Scrollable.of(tester.element(find.byType(OwnItemsGrid)))
        .position;
    page.jumpTo(page.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(removes('1'), findsNothing);
    expect(inGrid(built).evaluate().length, lessThan(60));
    await tap(tester, removes('100'));
    expect(names(duty), hasLength(99));
    expect(names(duty), isNot(contains('100')));
  });

  testWidgets('another tool, or a day, leaves them', (tester) async {
    final (:duty, ids: _) = await sort(tester, items: ['보리']);
    expect(inTray(find.text('계정에 보관해요')), findsOneWidget);
    await tap(tester, inTray(find.text('테이프')));
    expect(find.byType(OwnItemsGrid), findsNothing);
    duty.decor
      ..take(DecorTool.item)
      ..startSorting();
    await tester.pumpAndSettle();
    expect(find.byType(OwnItemsGrid), findsOneWidget);
    duty.decor.goBack();
    await tester.pumpAndSettle();
    expect(find.byType(OwnItemsGrid), findsNothing);
    expect(duty.decor.isOn.value, isTrue);
    duty.decor
      ..startSorting()
      ..choose(day(22));
    await tester.pumpAndSettle();
    expect(find.byType(OwnItemsGrid), findsNothing);
    expect(duty.decor.day, day(22));
    duty.decor.goBack();
    expect(duty.decor.isOn.value, isFalse);
  });

  testWidgets('what is made from there goes on the day', (tester) async {
    final (:duty, :ids) = await sort(tester, items: ['보리']);
    await tap(tester, inGrid(cellOf('사진으로 내 스티커 만들기')));
    await tap(tester, find.text('스티커 만들기 화면'));
    expect(find.byType(OwnItemsGrid), findsNothing);
    expect(duty.decorBook.decor.value.items[day(21)], ids.last);
  });

  testWidgets('leads to more room where they are managed', (tester) async {
    Future<DutySpaceFixture> manage({FakePlusShop? shop}) async {
      final (:duty, ids: _) = await sort(
        tester,
        items: ['보리', '컵'],
        shop: shop,
      );
      return duty;
    }

    Future<void> close(DutySpaceFixture duty) async {
      if (Get.isRegistered<PlusPurchases>()) duty.purchases.onClose();
      await tester.pumpWidget(const SizedBox());
      closeDutySpace();
    }

    // Nobody is told of what cannot be had.
    var duty = await manage();
    expect(inGrid(find.text('2/10')), findsOneWidget);
    expect(findTextContaining('플러스'), findsNothing);
    await close(duty);

    duty = await manage(shop: FakePlusShop());
    expect(findText('스티커 100칸, AI 하루 60번'), findsOneWidget);
    expect(findText('듀잇 플러스 · 월 2,200원'), findsOneWidget);
    await tap(tester, find.text('보기'));
    await tap(tester, find.text('월 2,200원으로 시작하기'));
    expect(find.text('쓰는 중이에요 · 다음 결제 1월 8일'), findsOneWidget);
    Navigator.of(tester.element(find.byType(PlusSheet))).pop();
    await tester.pumpAndSettle();
    expect(inGrid(find.text('2/100')), findsOneWidget);
    expect(findText('쓰는 중 · 다음 결제 1월 8일'), findsOneWidget);
    await close(duty);
  });

  testWidgets('keeps more than there is room for', (tester) async {
    final (:duty, ids: _) = await sort(
      tester,
      items: [for (var i = 1; i <= 8; i++) '$i', '보리', '모자', '장갑', '컵'],
    );
    expect(inTray(find.text('새로 만들 때만 10칸에 맞춰요')), findsOneWidget);
    // The account would not take it back.
    await tap(tester, removes('모자'));
    expect(findText('‘모자’를 지울까요?'), findsOneWidget);
    expect(findText('지우면 되돌릴 수 없어요'), findsOneWidget);
    await tap(tester, find.text('취소'));
    expect(names(duty), hasLength(12));
    await tap(tester, removes('모자'));
    await tap(tester, find.text('지우기'));
    expect(names(duty), hasLength(11));
    expect(duty.decorBook.canUndo, isFalse);
    expect(find.byType(OwnItemsGrid), findsOneWidget);
  });

  testWidgets('the newest is offered on the sheet of a day', (tester) async {
    final (:duty, :ids) = await open(
      tester,
      items: ['보리', '컵'],
      size: const Size(390, 1200),
    );
    unawaited(
      DutyDaySheet.show(tester.element(find.byType(DutyCalendarView)), day(21)),
    );
    await tester.pumpAndSettle();
    final cells = find.descendant(
      of: find.byType(DutyDaySheet),
      matching: find.byType(ItemCell),
    );
    List<String> names() => [
      for (final cell in tester.widgetList<ItemCell>(cells)) cell.item.name,
    ];
    expect(names(), hasLength(3));
    expect(names().last, '컵');
    await tap(tester, cells.last);
    expect(duty.decorBook.decor.value.items[day(21)], ids.last);
    // Another one takes the place where it stands.
    duty.decorBook.putItem(day(21), ids.first);
    await tester.pumpAndSettle();
    expect(names().last, '보리');
  });

  testWidgets('stays in reach while the server is silent', (tester) async {
    final (:duty, ids: _) = await open(tester, items: ['보리'], isOffered: false);
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    expect(shelf(tester), ['보리']);
    // Nobody knows how many there are places for.
    expect(cellOf('사진으로 내 스티커 만들기'), findsOneWidget);
    expect(inTray(find.textContaining('/')), findsNothing);
  });

  testWidgets('one whose picture is still to come has its place', (
    tester,
  ) async {
    final (:duty, ids: _) = await open(tester);
    duty.store.edit((records) {
      records.create(DutyCollection.myItems, 'myAbCdEf12', {
        'name': '기타',
        'look': 'ph',
        'image': 'f' * 64,
        'madeAt': 1,
      });
      return true;
    });
    duty.decor.start(day: day(21));
    await tester.pumpAndSettle();
    await tap(tester, inTray(find.text('내 스티커')));
    expect(shelf(tester), ['기타']);
    expect(
      find.descendant(
        of: cellOf('기타'),
        matching: find.byIcon(Icons.image_outlined),
      ),
      findsOneWidget,
    );
  });
}
