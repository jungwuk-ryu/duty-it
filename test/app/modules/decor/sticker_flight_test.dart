import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/reveal_painter.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_flight.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_landing.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_pack.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_reveal.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/own_pictures.dart';

void main() {
  late OwnItem made;
  late bool isBack;

  tearDown(Get.reset);

  /// A page on which the sticker has its cell, [before] far down, once the one
  /// on which it was made is gone. That one is open, and the pack as well.
  Future<void> show(
    WidgetTester tester, {
    double before = 0,
    bool hasCell = true,
    bool moves = true,
  }) async {
    isBack = false;
    late ui.Image picture;
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(ownPicture(0x4080C0));
      picture = (await codec.getNextFrame()).image;
    });
    addTearDown(picture.dispose);
    made = OwnItem(
      id: 'bori',
      name: '보리',
      look: OwnLook.photo,
      image: 'bori',
      madeAt: 1,
      picture: (
        day: picture,
        night: picture,
        shape: const DecorShape(1.4, 1.75, .5, .6),
      ),
    );
    await pumpDutyPage(
      tester,
      StatefulBuilder(
        builder: (context, setState) => ListView(
          children: [
            TextButton(
              onPressed: () async {
                await Get.toNamed<void>('/made');
                setState(() => isBack = true);
              },
              child: const Text('만들기'),
            ),
            SizedBox(height: before),
            if (isBack && hasCell)
              Align(
                child: ItemCell(
                  made,
                  pose: ItemPose.day,
                  isOn: true,
                  onTap: () {},
                ),
              ),
            const SizedBox(height: 300),
          ],
        ),
      ),
      moves: moves,
      routes: [
        GetPage<void>(
          name: '/made',
          page: () => StickerReveal(
            id: made.id,
            picture: picture,
            name: made.name,
            isHologram: false,
            pack: PackKind.check,
            onDone: Get.back<void>,
          ),
        ),
      ],
    );
    await tester.tap(find.text('만들기'));
    final scene = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is RevealPainter,
    );
    for (var i = 0; i < 100 && scene.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(seconds: 1));
    await tester.tapAt(const Offset(195, 300));
    for (var at = 0.0; at < 4; at += .05) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  double shownInCell(WidgetTester tester) => tester
      .widget<Opacity>(
        find.descendant(
          of: find.byType(StickerLanding),
          matching: find.byType(Opacity),
        ),
      )
      .opacity;

  Future<void> pass(WidgetTester tester, int milliseconds) async {
    for (var at = 0; at < milliseconds; at += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets('goes to its cell, which is empty until then', (tester) async {
    await show(tester, before: 200);
    await tester.tap(find.text('붙이러 가기'));
    await pass(tester, 60);
    // The page it was made on is gone at once, and only fades.
    expect(find.byType(StickerReveal), findsNothing);
    expect(isBack, isTrue);
    expect(find.byType(StickerFlight), findsOneWidget);
    expect(shownInCell(tester), 0);
    // Nothing of it is in the way.
    expect(find.byType(ItemCell).hitTestable(), findsOneWidget);

    await pass(tester, 500);
    expect(shownInCell(tester), 0);
    await pass(tester, 240);
    expect(shownInCell(tester), 1);
    await tester.pumpAndSettle();
    expect(find.byType(StickerFlight), findsNothing);
    expect(StickerLanding.expected.value, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page it was made on opens again after it', (tester) async {
    await show(tester);
    await tester.tap(find.text('붙이러 가기'));
    await tester.pumpAndSettle();
    expect(Get.currentRoute, isNot('/made'));
    await tester.tap(find.text('만들기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerReveal), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('has its cell come into sight', (tester) async {
    await show(tester, before: 900);
    await tester.tap(find.text('붙이러 가기'));
    await tester.pumpAndSettle();
    final cell = tester.getRect(find.byType(ItemCell));
    expect(cell.bottom, lessThanOrEqualTo(844 + 12));
    expect(shownInCell(tester), 1);
  });

  testWidgets('leaves as well where there is no cell for it', (tester) async {
    await show(tester, hasCell: false);
    await tester.tap(find.text('붙이러 가기'));
    await tester.pumpAndSettle();
    expect(find.byType(StickerFlight), findsNothing);
    expect(StickerLanding.expected.value, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what is taken down meanwhile keeps nothing empty', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.text('붙이러 가기'));
    await pass(tester, 200);
    expect(StickerLanding.expected.value, 'bori');
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(StickerLanding.expected.value, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without motion it is in its cell already', (tester) async {
    await show(tester, moves: false);
    await tester.tap(find.text('붙이러 가기'));
    await tester.pumpAndSettle();
    expect(find.byType(StickerFlight), findsNothing);
    expect(shownInCell(tester), 1);
  });
}
