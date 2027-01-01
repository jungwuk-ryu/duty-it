import 'dart:ui' as ui;

import 'package:duty_it/app/modules/decor/widgets/own/reveal/peel.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/reveal_painter.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_reveal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/own_pictures.dart';

void main() {
  group('what comes off', () {
    const place = Rect.fromLTWH(0, 0, 200, 160);
    const size = Size(100, 80);

    test('shows its back only once it is bent over', () {
      expect(Peel(place: place, part: 0, curl: 5.6).back(size), isNull);
      expect(Peel(place: place, part: 0, curl: 5.6).shade(size), isNull);
      expect(Peel(place: place, part: .1, curl: 5.6).back(size), isNull);
      expect(Peel(place: place, part: .6, curl: 5.6).back(size), isNotNull);
      // Flat again when it is off.
      expect(Peel(place: place, part: 1, curl: 0).back(size), isNull);
      expect(Peel(place: place, part: 1, curl: 0).shade(size), isNotNull);
    });
  });

  late ui.Image picture;

  /// The scene, and how often somebody went on from it.
  Future<int Function()> show(
    WidgetTester tester, {
    bool moves = true,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    var gone = 0;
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
        onDone: () => gone++,
      ),
      moves: moves,
      settles: false,
      size: size,
      textScale: textScale,
    );
    for (
      var i = 0;
      i < 20 && find.byWidgetPredicate(_isScene).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    return () => gone;
  }

  testWidgets('a new sticker comes out, and then the way on', (tester) async {
    final felt = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
        return null;
      },
    );
    final gone = await show(tester);
    for (var at = 0; at < 20; at++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // What is not to be seen yet cannot be tapped. That tap goes straight to
    // the sticker itself.
    await tester.tap(find.text('붙이러 가기'), warnIfMissed: false);
    expect(gone(), 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(felt.last, 'HapticFeedbackType.heavyImpact');
    expect(felt, contains('HapticFeedbackType.selectionClick'));
    await tester.pumpAndSettle();
    expect(find.text('우리 보리'), findsOneWidget);

    // It can be tilted, and swings back.
    await tester.drag(find.byType(StickerReveal), const Offset(90, -40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('붙이러 가기'));
    expect(gone(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('can be seen from the first to the last moment', (tester) async {
    final gone = await show(tester);
    for (var at = 0.0; at < RevealTimes.end + .2; at += .05) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('붙이러 가기'));
    expect(gone(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('without motion it is simply there', (tester) async {
    final gone = await show(tester, moves: false);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.text('붙이러 가기'));
    expect(gone(), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('leaves room for large words on a small screen', (tester) async {
    await show(tester, moves: false, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    final words = tester.getRect(find.text('스티커 완성!'));
    expect(words.top, greaterThan(200));
  });
}

bool _isScene(Widget widget) =>
    widget is CustomPaint && widget.painter is RevealPainter;
