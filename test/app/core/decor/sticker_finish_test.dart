import 'dart:math';

import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:flutter_test/flutter_test.dart';

/// A ball of one colour that fills a square of [side].
Pixels _ball(int side, [int rgb = 0x4060A0]) {
  final picture = Pixels.empty(side, side);
  final middle = (side - 1) / 2;
  for (var y = 0, at = 0; y < side; y++) {
    for (var x = 0; x < side; x++, at += 4) {
      if (pow(x - middle, 2) + pow(y - middle, 2) > middle * middle) continue;
      picture.bytes
        ..[at] = rgb >> 16
        ..[at + 1] = rgb >> 8 & 255
        ..[at + 2] = rgb & 255
        ..[at + 3] = 255;
    }
  }
  return picture;
}

List<int> _at(Pixels picture, int x, int y) {
  final i = (y * picture.width + x) * 4;
  return picture.bytes.sublist(i, i + 4);
}

void main() {
  test('without a border or an effect it stays as it is', () {
    final ball = _ball(100);
    expect(const StickerFinish().isPlain, isTrue);
    expect(identical(const StickerFinish().of(ball), ball), isTrue);
  });

  test('a border goes all around and leaves the thing alone', () {
    for (final edge in StickerEdge.values.skip(1)) {
      final made = StickerFinish(edge: edge).of(_ball(272));
      final box = made.bounds!;
      // As wide on each side, and with room for it.
      expect(box.width, closeTo(272 + 24, 6), reason: edge.label);
      expect(box.height, closeTo(272 + 24, 6), reason: edge.label);
      expect(box.left, greaterThan(0));
      expect(box.right, lessThan(made.width));
      final (x, y) = (made.width ~/ 2, made.height ~/ 2);
      expect(_at(made, x, y), [0x40, 0x60, 0xA0, 255]);
      final [r, g, b, a] = _at(made, box.left + 7, y);
      final color = edge.color!;
      expect(a, 255);
      expect(r, closeTo(color >> 16, 3), reason: edge.label);
      expect(g, closeTo(color >> 8 & 255, 3), reason: edge.label);
      expect(b, closeTo(color & 255, 3), reason: edge.label);
    }
  });

  test('a border closes narrow gaps', () {
    // Two parts of one thing, with less between them than two borders.
    final pair = Pixels.empty(272, 120);
    for (var y = 0; y < 120; y++) {
      for (var x = 0; x < 272; x++) {
        if (x >= 126 && x < 146) continue;
        pair.bytes.setAll((y * 272 + x) * 4, [200, 40, 40, 255]);
      }
    }
    final made = const StickerFinish(edge: StickerEdge.white).of(pair);
    expect(_at(made, made.width ~/ 2, made.height ~/ 2), [
      for (var i = 0; i < 3; i++) greaterThan(225),
      255,
    ]);
  });

  test('every effect shows, and only on the sticker', () {
    final ball = _ball(200);
    for (final shine in StickerShine.values.skip(1)) {
      final made = StickerFinish(shine: shine).of(ball);
      expect((made.width, made.height), (200, 200));
      var changed = 0;
      for (var i = 0; i < ball.bytes.length; i += 4) {
        expect(made.bytes[i + 3], ball.bytes[i + 3]);
        final by = [
          for (var k = 0; k < 3; k++)
            (made.bytes[i + k] - ball.bytes[i + k]).abs(),
        ].reduce(max);
        if (ball.bytes[i + 3] > 0 && by > 12) changed++;
      }
      expect(changed, greaterThan(1500), reason: shine.label);
    }
  });

  test('is the same whenever it is made', () {
    const finish = StickerFinish(
      edge: StickerEdge.pink,
      shine: StickerShine.glitter,
    );
    expect(finish.of(_ball(120)).bytes, finish.of(_ball(120)).bytes);
  });

  test('one of large pixels has a border of those', () {
    final ball = _ball(44);
    final made = const StickerFinish(
      edge: StickerEdge.yellow,
      shine: StickerShine.hologram,
    ).of(ball, isDrawn: true);
    // Two around, and one of shade to the right and below.
    expect(made.bounds!.width, ball.bounds!.width + 5);
    expect(made.bounds!.height, ball.bounds!.height + 5);
    final seen = {for (var i = 3; i < made.bytes.length; i += 4) made.bytes[i]};
    expect(seen, hasLength(3));
    expect(seen, containsAll([0, 255]));
  });
}
