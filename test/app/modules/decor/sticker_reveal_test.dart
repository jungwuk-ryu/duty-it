import 'dart:math';
import 'dart:ui' as ui;

import 'package:duty_it/app/modules/decor/widgets/own/reveal/reveal_painter.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_pack.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_reveal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/own_pictures.dart';

void main() {
  final felt = <Object?>[];
  late ui.Image picture;

  /// The scene, and how often somebody went on from it.
  Future<int Function()> show(
    WidgetTester tester, {
    PackKind pack = PackKind.clear,
    bool moves = true,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    var gone = 0;
    felt.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
        return null;
      },
    );
    await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(ownPicture(0x4080C0));
      picture = (await codec.getNextFrame()).image;
    });
    addTearDown(picture.dispose);
    await pumpDutyPage(
      tester,
      StickerReveal(
        picture: picture,
        name: '우리 보리',
        isHologram: true,
        pack: pack,
        onDone: () => gone++,
      ),
      moves: moves,
      settles: false,
      size: size,
      textScale: textScale,
    );
    final scene = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is RevealPainter,
    );
    for (var i = 0; i < 100 && scene.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(scene, findsOneWidget);
    return () => gone;
  }

  Future<void> run(WidgetTester tester, double seconds) async {
    for (var at = 0.0; at < seconds; at += .05) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  final onwards = find.text('붙이러 가기');

  for (final pack in PackKind.values) {
    testWidgets('a finger tears the ${pack.name} pack open', (tester) async {
      final gone = await show(tester, pack: pack);
      await run(tester, 1);
      expect(felt, ['HapticFeedbackType.lightImpact']);

      final finger = await tester.startGesture(const Offset(90, 300));
      for (var i = 0; i < 8; i++) {
        await finger.moveBy(const Offset(14, 1));
        await tester.pump(const Duration(milliseconds: 16));
      }
      // It is felt giving way.
      expect(
        felt.where((each) => each == 'HapticFeedbackType.selectionClick'),
        hasLength(greaterThan(2)),
      );
      await finger.up();
      await run(tester, 3.2);
      expect(felt, contains('HapticFeedbackType.mediumImpact'));
      expect(felt.last, 'HapticFeedbackType.heavyImpact');

      // It can be tilted, and swings back.
      await tester.drag(find.byType(StickerReveal), const Offset(90, -40));
      await tester.pumpAndSettle();
      expect(gone(), 0);
      await tester.tap(onwards);
      expect(gone(), 1);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('left alone it opens by itself', (tester) async {
    final gone = await show(tester);
    await run(tester, .78 + 4.2);
    expect(felt, ['HapticFeedbackType.lightImpact']);
    await run(tester, .6 + OpenTimes.end);
    await tester.tap(onwards);
    expect(gone(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('a tap opens it, and another one skips to the sticker', (
    tester,
  ) async {
    final gone = await show(tester);
    await run(tester, 1);
    await tester.tap(onwards, warnIfMissed: false);
    await run(tester, .7);
    expect(felt.last, 'HapticFeedbackType.mediumImpact');
    await tester.tapAt(const Offset(195, 300));
    await run(tester, OpenTimes.end - 1.25);
    expect(gone(), 0);
    await tester.tap(onwards);
    expect(gone(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('without motion it is simply there', (tester) async {
    final gone = await show(tester, moves: false);
    await tester.pump();
    await tester.tap(onwards);
    expect(gone(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('leaves room for large words on a small screen', (tester) async {
    await show(tester, moves: false, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    final words = tester.getRect(find.text('스티커 완성!'));
    expect(words.top, greaterThan(200));
  });

  test('no pack comes twice in a row, and all of them come', () {
    final random = Random(3);
    final packs = [for (var i = 0; i < 60; i++) PackKind.next(random)];
    expect(packs.toSet(), PackKind.values.toSet());
    for (var i = 1; i < packs.length; i++) {
      expect(packs[i], isNot(packs[i - 1]));
    }
  });
}
