import 'dart:async';
import 'dart:typed_data';

import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/controllers/own_item_controller.dart';
import 'package:duty_it/app/modules/decor/models/own_item_visit.dart';
import 'package:duty_it/app/modules/decor/views/own_item_view.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_items_sheet.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_photo.dart';
import 'package:duty_it/app/modules/decor/widgets/own/own_places.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/reveal_painter.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_box.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/pictures/item_workshop.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_captures.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';
import '../../../helpers/photo_table.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/plus_shop.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late Uint8List photo;
  late DutySpaceFixture duty;
  late OwnItemVisit visit;
  late OwnItemController own;
  late MemoryPictures pictures;
  late PlusLine plus;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  /// Lets the phone work on pictures, which a test's own clock does not.
  Future<void> work(WidgetTester tester, bool Function() isDone) async {
    for (var i = 0; i < 200 && !isDone(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(isDone(), isTrue, reason: 'still at work');
    await tester.pumpAndSettle();
  }

  /// The page over a calendar that has [items] already.
  Future<void> open(
    WidgetTester tester, {
    FakeFinder? finder,
    Uint8List? file,
    String? uid = 'A',
    FakePlusShop? shop,
    int items = 0,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    visit = OwnItemVisit();
    pictures = MemoryPictures();
    plus = PlusLine(uid: uid);
    await tester.runAsync(() async {
      photo = await PhotoTable.photo();
      duty = await openDecorated(plus: plus, shop: shop, pictures: pictures);
      for (var i = 0; i < items; i++) {
        await duty.decorBook.addItem(
          ownPicture(0x102030 * (i + 1)),
          name: '스티커 ${i + 1}',
          look: OwnLook.soft,
        );
      }
    });
    own = OwnItemController(
      visit: visit,
      picker: FakePicker(const [1, 1, 1])..file = file ?? photo,
      finder: finder ?? FakeFinder(things: PhotoTable.found()),
    );
    await pumpDutyPage(
      tester,
      const Text('달력'),
      size: size,
      textScale: textScale,
      routes: [
        GetPage<void>(
          name: Routes.OWN_ITEM,
          page: () => const OwnItemView(),
          binding: BindingsBuilder.put(() => own),
        ),
        GetPage<void>(
          name: Routes.LOGIN,
          page: () => const Scaffold(body: Text('로그인 화면')),
        ),
      ],
    );
    unawaited(Get.toNamed<void>(Routes.OWN_ITEM));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester) async {
    await tester.tap(find.text('사진 고르기'));
    await tester.pump();
    await work(
      tester,
      () =>
          !own.isLooking.value && (own.photo.value != null || own.isFirstStep),
    );
  }

  /// The place on the screen of one on the photo.
  Offset at(WidgetTester tester, double x, double y) {
    final photo = tester.getRect(find.byType(AspectRatio));
    return photo.topLeft +
        Offset(
          photo.width * x / PhotoTable.width,
          photo.height * y / PhotoTable.height,
        );
  }

  Future<void> tapPhoto(WidgetTester tester, double x, double y) async {
    await tester.tapAt(at(tester, x, y));
    await tester.pump();
    await work(
      tester,
      () => !own.isCutting && (own.stencil.value != null || own.mask == null),
    );
  }

  /// A line around the cup.
  Future<void> drawAround(WidgetTester tester, {double by = 0}) async {
    final places = [
      (84.0 - by, 86.0 - by),
      (112.0 + by, 86.0 - by),
      (114.0 + by, 110.0),
      (112.0 + by, 134.0 + by),
      (84.0 - by, 134.0 + by),
      (82.0 - by, 100.0),
    ];
    final finger = await tester.startGesture(
      at(tester, places.first.$1, places.first.$2),
    );
    for (final (x, y) in places.skip(1)) {
      await finger.moveTo(at(tester, x, y));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await work(tester, () => !own.isCutting);
  }

  bool canTap(WidgetTester tester, String text) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(text),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  Future<void> makeLooks(WidgetTester tester) async {
    await tester.tap(find.text('다음'));
    await tester.pump();
    await work(
      tester,
      () =>
          own.looks.length == OwnLook.values.length ||
          own.step.value == MakeStep.cut,
    );
  }

  bool isLeft() => find.byType(OwnItemView).evaluate().isEmpty;

  /// The new sticker is shown before it goes on the calendar.
  Future<void> takeIt(WidgetTester tester) async {
    final scene = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is RevealPainter,
    );
    await work(tester, () => scene.evaluate().isNotEmpty);
    expect(find.text('스티커 완성!'), findsOneWidget);
    await tap(tester, find.text('붙이러 가기'));
    expect(isLeft(), isTrue);
  }

  testWidgets('makes an item of what is tapped on a photo', (tester) async {
    await open(tester, items: 2);
    expect(findText('내 물건을 달력에 붙여요'), findsOneWidget);
    expect(findText('스티커로 만들 걸 톡 눌러요'), findsOneWidget);
    expect(find.text('내 스티커 2/10칸'), findsOneWidget);

    await pick(tester);
    expect(findText('무엇을 스티커로 만들까요?'), findsOneWidget);
    expect(find.byType(CategoryTag), findsNWidgets(3));
    expect(canTap(tester, '다음'), isFalse);
    expect(findText('사진에서 톡 눌러 골라요'), findsOneWidget);
    // Between the things there is nothing to take.
    await tapPhoto(tester, 100, 20);
    expect(findText('여기선 못 찾았어요. 손가락으로 한 바퀴 둘러요'), findsOneWidget);
    await tapPhoto(tester, 38, 60);
    expect(findText('고양이를 골랐어요'), findsOneWidget);
    await tapPhoto(tester, 38, 60);
    expect(findText('방석까지 넓혔어요'), findsOneWidget);

    await makeLooks(tester);
    expect(findText('어떤 모습으로 만들까요?'), findsOneWidget);
    expect(find.widgetWithText(TextField, '고양이와 방석'), findsOneWidget);
    await tap(tester, find.text('픽셀'));
    await tester.enterText(find.byType(TextField), '  우리 보리 ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('내 스티커에 저장 · 3/10칸'));
    await takeIt(tester);

    final item = duty.decorBook.decor.value.own[visit.made]!;
    expect((item.name, item.look), ('우리 보리', OwnLook.pixel));
    expect(pictures.files, contains(item.image));
    // The photo itself went nowhere.
    expect(pictures.files.values, isNot(contains(photo)));
  });

  testWidgets('a border and an effect become part of the sticker', (
    tester,
  ) async {
    await open(tester, finder: FakeFinder());
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    final plain = own.ready!;
    final handle = tester.ensureSemantics();

    Future<void> change(Finder target) async {
      final before = own.ready;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pump();
      await work(tester, () => own.ready != before);
    }

    await change(find.bySemanticsLabel('흰색'));
    expect(own.finish.value.edge, StickerEdge.white);
    expect(
      own.ready!.picture.image.width,
      greaterThan(plain.picture.image.width),
    );
    await change(find.text('홀로그램'));
    expect(
      own.finish.value,
      const StickerFinish(
        edge: StickerEdge.white,
        shine: StickerShine.hologram,
      ),
    );
    handle.dispose();

    // Saved right after another tap it is what was tapped last.
    await tester.tap(find.text('반짝이'));
    await tester.tap(find.text('내 스티커에 저장 · 1/10칸'));
    await takeIt(tester);
    expect(own.finish.value.shine, StickerShine.glitter);
    final workshop = const ItemWorkshop();
    final wanted = await tester.runAsync(() async {
      final (:pixels, image: _) = await workshop.open(photo);
      final cup = (await workshop.touch(pixels, 98, 110))!.all;
      final plain = (await workshop.make(pixels, cup, OwnLook.soft))!;
      return workshop.finish(plain, OwnLook.soft, own.finish.value);
    });
    final item = duty.decorBook.decor.value.own[visit.made]!;
    expect(pictures.files[item.image], wanted!.file);
  });

  testWidgets('what was found can be chosen by its name', (tester) async {
    await open(tester);
    await pick(tester);
    await tap(tester, find.widgetWithText(CategoryTag, '컵'));
    await work(tester, () => own.stencil.value != null);
    expect(findText('컵을 골랐어요'), findsOneWidget);
    expect(canTap(tester, '다음'), isTrue);
    await tap(tester, find.widgetWithText(CategoryTag, '컵'));
    await work(tester, () => own.stencil.value == null);
    expect(findText('컵을 뺐어요'), findsOneWidget);
    expect(canTap(tester, '다음'), isFalse);
  });

  testWidgets('the way back takes off one choice after another', (
    tester,
  ) async {
    await open(tester);
    await pick(tester);
    await tapPhoto(tester, 38, 60);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    Future<void> goBack() => tap(tester, find.byTooltip('뒤로 가기'));

    await goBack();
    expect(findText('무엇을 스티커로 만들까요?'), findsOneWidget);
    await goBack();
    expect(own.choice.value!.summary, '고양이');
    await tap(tester, find.text('되돌리기'));
    expect(own.choice.value!.isEmpty, isTrue);
    expect(canTap(tester, '되돌리기'), isFalse);
    await goBack();
    expect(findText('내 물건을 달력에 붙여요'), findsOneWidget);
    expect(own.photo.value, isNull);
    await goBack();
    expect(isLeft(), isTrue);
    expect(visit.made, isNull);
  });

  testWidgets('a touch does where the phone finds nothing by itself', (
    tester,
  ) async {
    await open(tester, finder: FakeFinder(paper: null));
    await pick(tester);
    expect(findText('사진에서 톡 눌러 골라요'), findsOneWidget);
    // Nobody looked whether it shows a screen.
    expect(findText('환자 정보가 보이는 화면이나 서류 사진은 쓰지 마세요'), findsOneWidget);
    expect(find.byType(CategoryTag), findsNothing);
    expect(canTap(tester, '다음'), isFalse);

    await tapPhoto(tester, 98, 110);
    expect(findText('골랐어요'), findsOneWidget);
    expect(findText('더 누르거나 손가락으로 두르면 이어서 더해져요'), findsOneWidget);
    expect(own.mask!.holds(98, 110), isTrue);
    expect(own.mask!.holds(84, 88), isFalse);
    expect(own.mask!.holds(38, 60), isFalse);

    // Another touch leaves the cup where it is.
    await tapPhoto(tester, 38, 60);
    expect(findText('더했어요'), findsOneWidget);
    expect(own.mask!.holds(38, 60), isTrue);
    expect(own.mask!.holds(98, 110), isTrue);

    await makeLooks(tester);
    // No name is made up for it.
    expect(own.name.text, isEmpty);
    await tester.tap(find.text('내 스티커에 저장 · 1/10칸'));
    await takeIt(tester);
    // It was the first one, and is not counted twice.
    expect((own.items.length, own.others), (1, 0));
    expect(duty.decorBook.decor.value.own[visit.made]!.name, '내 스티커');
  });

  testWidgets('a line adds to what was tapped', (tester) async {
    await open(tester);
    await pick(tester);
    await tapPhoto(tester, 38, 60);
    await drawAround(tester, by: 4);
    // The cup and nothing of the table, and still the cat.
    expect(own.mask!.holds(98, 110), isTrue);
    expect(own.mask!.holds(84, 88), isFalse);
    expect(own.mask!.holds(38, 60), isTrue);
    await tap(tester, find.text('그린 그대로'));
    expect(own.mask!.holds(84, 88), isTrue);
    expect(own.mask!.holds(38, 60), isTrue);

    await tap(tester, find.text('되돌리기'));
    expect(own.mask!.holds(98, 110), isFalse);
    expect(own.mask!.holds(38, 60), isTrue);
    expect(find.text('그린 그대로'), findsNothing);
  });

  testWidgets('touches in a row are all added', (tester) async {
    await open(tester, finder: FakeFinder());
    await pick(tester);
    await tester.tapAt(at(tester, 98, 110));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tapAt(at(tester, 38, 60));
    await tester.pump(const Duration(milliseconds: 20));
    expect(own.isCutting, isTrue);
    expect(canTap(tester, '다음'), isFalse);
    await work(tester, () => !own.isCutting);
    expect(own.mask!.holds(98, 110), isTrue);
    expect(own.mask!.holds(38, 60), isTrue);

    // What is still looked for can be called off.
    await tester.tapAt(at(tester, 20, 120));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(own.isCutting, isFalse);
    expect(own.mask!.holds(38, 60), isTrue);
  });

  testWidgets('a line around next to nothing asks for a larger one', (
    tester,
  ) async {
    await open(tester, finder: FakeFinder());
    await pick(tester);
    final finger = await tester.startGesture(at(tester, 60, 30));
    for (final x in [64.0, 68.0, 72.0]) {
      await finger.moveTo(at(tester, x, 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await work(tester, () => !own.isCutting);
    expect(findText('조금 더 크게, 한 바퀴 둘러요'), findsOneWidget);
    expect(own.mask, isNull);
  });

  testWidgets('whoever cannot draw takes the whole photo', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, finder: FakeFinder());
    await pick(tester);
    final photo = find.bySemanticsLabel('고른 사진');
    expect(
      tester.getSemantics(photo),
      isSemantics(hasTapAction: true, onTapHint: '사진 전체 고르기', isImage: true),
    );
    tester.semantics.tap(find.semantics.byLabel('고른 사진'));
    await work(tester, () => own.stencil.value != null);
    expect(findText('사진 전체를 골랐어요'), findsOneWidget);
    expect(own.mask!.holds(0, 0), isTrue);
    semantics.dispose();
  });

  testWidgets('a photo of papers is left out and forgotten', (tester) async {
    await open(
      tester,
      finder: FakeFinder(things: PhotoTable.found(), paper: true),
    );
    await pick(tester);
    expect(
      findText('화면이나 서류가 찍힌 사진 같아요. 환자 정보가 보일 수 있어서 스티커로 만들지 않아요'),
      findsOneWidget,
    );
    expect(own.isFirstStep, isTrue);
    expect(own.photo.value, isNull);
    expect((own.picker as FakePicker).forgot, isTrue);
  });

  testWidgets('says so where a file is no photo', (tester) async {
    await open(tester, file: Uint8List.fromList([1, 2, 3]));
    await pick(tester);
    expect(findText('사진을 열지 못했어요. JPG나 PNG 사진으로 골라주세요'), findsOneWidget);
    expect(own.isFirstStep, isTrue);
  });

  testWidgets('asks a guest to log in, and goes on by itself then', (
    tester,
  ) async {
    await open(tester, uid: null);
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    expect(
      findText('스티커는 계정에 보관해서 저장할 때 로그인이 필요해요. 고른 사진은 이 기기 밖으로 나가지 않아요'),
      findsOneWidget,
    );
    await tap(tester, find.text('로그인하고 저장하기'));
    expect(find.text('로그인 화면'), findsOneWidget);
    expect(pictures.files, isEmpty);

    duty.signInFor(plus);
    Get.back<void>();
    await tester.pump();
    await takeIt(tester);
    expect(duty.decorBook.decor.value.own[visit.made]!.name, '컵');
  });

  testWidgets('a guest who changes their mind keeps what they made', (
    tester,
  ) async {
    await open(tester, uid: null);
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    await tap(tester, find.text('로그인하고 저장하기'));
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(findText('어떤 모습으로 만들까요?'), findsOneWidget);
    expect(own.ready, isNotNull);
    expect(pictures.files, isEmpty);
  });

  testWidgets('one has to go where all places are taken', (tester) async {
    await open(tester, items: 10);
    final first = duty.decorBook.decor.value.own.values.firstWhere(
      (item) => item.name == '스티커 2',
    );
    duty.decorBook.putItem(DateTime.utc(2026, 12, 21), first.id);
    await tester.pumpAndSettle();
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    await tap(tester, find.text('저장하기 · 10칸이 다 찼어요'));
    expect(find.byType(OwnItemsSheet), findsOneWidget);
    expect(findText('하나를 지우면 바로 ‘컵’을 저장해요'), findsOneWidget);
    await tap(tester, find.byTooltip('스티커 2 지우기'));
    expect(findText('붙인 1곳에서도 떼어져요. 되돌릴 수 없어요'), findsOneWidget);
    await tap(tester, find.text('두기'));
    expect(duty.decorBook.decor.value.own, hasLength(10));

    await tap(tester, find.byTooltip('스티커 2 지우기'));
    await tester.tap(find.text('지우고 저장'));
    await takeIt(tester);
    final names = [
      for (final item in duty.decorBook.decor.value.own.values) item.name,
    ];
    expect(names, hasLength(10));
    expect(names, contains('컵'));
    expect(names, isNot(contains('스티커 2')));
    expect(duty.decorBook.decor.value.items.values, isNot(contains(first.id)));
  });

  testWidgets('or there is more room to be had', (tester) async {
    await open(tester, items: 10, shop: FakePlusShop());
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    await tap(tester, find.text('저장하기 · 10칸이 다 찼어요'));
    expect(findText('듀잇 플러스는 월 2,200원이고 언제든 해지해요'), findsOneWidget);
    expect(find.byTooltip('스티커 2 지우기'), findsOneWidget);

    // Whoever only looks is where they were.
    await tap(tester, find.text('듀잇 플러스로 100칸 쓰기'));
    expect(find.byType(PlusSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(PlusSheet))).pop();
    await tester.pumpAndSettle();
    expect(findText('하나를 지우면 바로 ‘컵’을 저장해요'), findsOneWidget);

    await tap(tester, find.text('듀잇 플러스로 100칸 쓰기'));
    await tester.tap(find.text('월 2,200원으로 시작하기'));
    await takeIt(tester);
    final names = [
      for (final item in duty.decorBook.decor.value.own.values) item.name,
    ];
    expect(names, hasLength(11));
    expect(names.first, '컵');
    duty.purchases.onClose();
  });

  testWidgets('what was paid for is on its way', (tester) async {
    await open(tester, items: 10, shop: FakePlusShop());
    plus.answers[PlusLine.purchasesPath] = 503;
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    await tap(tester, find.text('저장하기 · 10칸이 다 찼어요'));
    expect(find.byType(PlusBox), findsNothing);
    await tap(tester, find.text('듀잇 플러스로 100칸 쓰기'));
    await tap(tester, find.text('월 2,200원으로 시작하기'));
    Navigator.of(tester.element(find.byType(PlusSheet))).pop();
    await tester.pumpAndSettle();
    expect(find.text('듀잇 플러스로 100칸 쓰기'), findsNothing);
    expect(findText('결제를 확인하고 있어요'), findsOneWidget);
    // There is still the other way.
    expect(find.byTooltip('스티커 2 지우기'), findsOneWidget);
    duty.purchases.onClose();
  });

  testWidgets('more than one has to go once there is less room', (
    tester,
  ) async {
    await open(tester, items: 11);
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    await tap(tester, find.text('저장하기 · 10칸이 다 찼어요'));
    expect(findText('2개를 지우면 바로 ‘컵’을 저장해요'), findsOneWidget);
    await tap(tester, find.byTooltip('스티커 2 지우기'));
    await tap(tester, find.text('지우기'));
    expect(findText('하나를 지우면 바로 ‘컵’을 저장해요'), findsOneWidget);
    await tap(tester, find.byTooltip('스티커 3 지우기'));
    await tester.tap(find.text('지우고 저장'));
    await takeIt(tester);
    expect(
      [for (final item in duty.decorBook.decor.value.own.values) item.name],
      ['컵', for (var i = 11; i > 3; i--) '스티커 $i', '스티커 1'],
    );
  });

  testWidgets('stays where the phone has no room for it', (tester) async {
    await open(tester);
    await pick(tester);
    await tapPhoto(tester, 98, 110);
    await makeLooks(tester);
    pictures.isFull = true;
    await tester.tap(find.text('내 스티커에 저장 · 1/10칸'));
    await tester.pump();
    await work(tester, () => own.problem.value != null);
    expect(findText('기기에 저장하지 못했어요. 저장 공간을 확인해주세요'), findsOneWidget);
    expect(duty.decorBook.decor.value.own, isEmpty);
    pictures.isFull = false;
    await tester.tap(find.text('내 스티커에 저장 · 1/10칸'));
    await takeIt(tester);
    expect(duty.decorBook.decor.value.own, hasLength(1));
  });

  testWidgets('has room for large letters on a small phone', (tester) async {
    await open(tester, size: const Size(320, 568), textScale: 1.8, items: 10);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(OwnItemScene), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.byType(OwnPlaces), findsOneWidget);
    expect(tester.takeException(), isNull);
    await pick(tester);
    expect(tester.takeException(), isNull);
    own.toggle(2);
    await work(tester, () => own.stencil.value != null);
    await makeLooks(tester);
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('저장하기 · 10칸이 다 찼어요'));
    expect(tester.takeException(), isNull);
  });
}
