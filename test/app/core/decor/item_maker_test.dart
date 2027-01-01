import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/item_maker.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/pixel_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the phone makes of [file]. What is half see-through is darker.
Future<Pixels> _read(Uint8List file) async {
  final codec = await ui.instantiateImageCodec(file);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData();
  return Pixels(
    data!.buffer.asUint8List(),
    width: image.width,
    height: image.height,
  );
}

const _width = 300;
const _height = 240;

CutMask _mask(bool Function(int x, int y) holds) => CutMask(
  Uint8List.fromList([
    for (var y = 0; y < _height; y++)
      for (var x = 0; x < _width; x++) holds(x, y) ? 255 : 0,
  ]),
  width: _width,
  height: _height,
);

Pixels _photo(int Function(int x, int y) rgb) {
  final photo = Pixels.empty(_width, _height);
  for (var y = 0, at = 0; y < _height; y++) {
    for (var x = 0; x < _width; x++, at += 4) {
      final color = rgb(x, y);
      photo.bytes
        ..[at] = color >> 16 & 255
        ..[at + 1] = color >> 8 & 255
        ..[at + 2] = color & 255
        ..[at + 3] = 255;
    }
  }
  return photo;
}

/// Round, as large as a thumb, in one colour on another.
final _ball = _mask((x, y) => pow(x - 150, 2) + pow(y - 120, 2) < 70 * 70);
final _ballPhoto = _photo((x, y) => _ball.holds(x, y) ? 0x5A8C64 : 0xF0E8D8);

MadeItem? _make(
  Pixels photo,
  CutMask mask,
  OwnLook look, [
  StickerFinish finish = const StickerFinish(),
]) => switch (ItemMaker.plain(photo, mask, look)) {
  final plain? => ItemMaker.finished(plain, look, finish),
  null => null,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  ({int r, int g, int b, int a}) at(Pixels picture, double x, double y) {
    final i =
        ((y * (picture.height - 1)).round() * picture.width +
            (x * (picture.width - 1)).round()) *
        4;
    final bytes = picture.bytes;
    return (r: bytes[i], g: bytes[i + 1], b: bytes[i + 2], a: bytes[i + 3]);
  }

  int light(({int r, int g, int b, int a}) color) =>
      color.r + color.g + color.b;

  test('a soft one is lit from the top left and keeps its colour', () async {
    final made = _make(_ballPhoto, _ball, OwnLook.soft)!;
    final picture = await _read(made.file);
    final middle = at(picture, .5, .5);
    expect(middle.a, 255);
    expect(middle.g, greaterThan(middle.r));
    expect(middle.g, greaterThan(middle.b));
    final top = at(picture, .25, .22);
    final bottom = at(picture, .75, .8);
    expect(light(top), greaterThan(light(middle)));
    expect(light(middle), greaterThan(light(bottom)));
    // The corners around it are empty.
    expect(at(picture, 0, 0).a, 0);
    // Nothing of the bright ground came along.
    for (var x = .04; x < 1; x += .02) {
      final edge = at(picture, x, .5);
      expect(edge.g, greaterThanOrEqualTo(edge.b), reason: '$x');
    }
  });

  test('a photo stays as it is', () async {
    final made = _make(_ballPhoto, _ball, OwnLook.photo)!;
    final picture = await _read(made.file);
    expect(picture.width, closeTo(269, 1));
    for (final (x, y) in [(.5, .5), (.2, .4), (.8, .7), (.5, .02)]) {
      expect(at(picture, x, y), (r: 0x5A, g: 0x8C, b: 0x64, a: 255));
    }
  });

  test('a pixel drawing has few colours and a dark line around', () async {
    // Every colour there is.
    final made = _make(
      _photo((x, y) => (x * 255 ~/ _width) << 16 | (y ~/ 2) << 8 | 90),
      _ball,
      OwnLook.pixel,
    )!;
    final picture = await _read(made.file);
    expect(picture.width, inInclusiveRange(45, PixelLook.cells));
    expect(made.file.length, lessThan(2400));
    final middle = (picture.width - 1) / 2;
    final colors = <int>{};
    for (var y = 0; y < picture.height; y++) {
      for (var x = 0; x < picture.width; x++) {
        final i = (y * picture.width + x) * 4;
        final [r, g, b, a] = picture.bytes.sublist(i, i + 4);
        expect(a == 0 || a == 255, isTrue);
        // Well inside, away from the line and the light along it.
        if (pow(x - middle, 2) + pow(y - middle, 2) > 380) continue;
        colors.add(r << 16 | g << 8 | b);
      }
    }
    expect(colors.length, inInclusiveRange(2, 16));
    final side = at(picture, 0, .5);
    final inside = at(picture, 3 / picture.width, .5);
    expect(light(side), lessThan(light(inside) / 2));
  });

  test('a pixel drawing keeps what is small', () async {
    // A dark ball with two bright eyes, each smaller than a pixel and a half.
    final made = _make(
      _photo(
        (x, y) =>
            (x - 125).abs() <= 2 && (y - 100).abs() <= 2 ||
                (x - 175).abs() <= 2 && (y - 100).abs() <= 2
            ? 0xF2D840
            : 0x3A3E46,
      ),
      _ball,
      OwnLook.pixel,
    )!;
    final picture = await _read(made.file);
    bool isEye(double x) {
      for (var y = .3; y < .42; y += .01) {
        for (var u = x - .03; u < x + .03; u += .01) {
          final color = at(picture, u, y);
          if (color.r > color.b + 70) return true;
        }
      }
      return false;
    }

    expect(isEye(.5 - 25 / 140), isTrue);
    expect(isEye(.5 + 25 / 140), isTrue);
    expect(isEye(.5), isFalse);
  });

  test('keeps the size of the others and stands on its foot', () {
    // Twice as wide as high.
    final wide = _make(
      _ballPhoto,
      _mask((x, y) => x >= 40 && x < 240 && y >= 60 && y < 160),
      OwnLook.photo,
    )!.shape;
    expect(wide.width, 1.8);
    expect(wide.height, closeTo(.9, .02));
    expect(wide.footWidth, closeTo(1, .02));

    // A tall glass on a thin stem, off to the left.
    final glass = _make(
      _ballPhoto,
      _mask(
        (x, y) =>
            y >= 20 && y < 120 && x >= 100 && x < 180 ||
            y >= 120 && y < 180 && x >= 110 && x < 130,
      ),
      OwnLook.photo,
    )!.shape;
    expect(glass.height, 1.9);
    expect(glass.width, closeTo(.95, .02));
    expect(glass.footWidth, closeTo(.25, .03));
    expect(glass.footX, closeTo(.25, .03));
  });

  test('even grain that nothing repeats in stays within what is taken', () {
    final random = Random(1);
    final noise = _photo((_, _) => random.nextInt(1 << 24));
    final all = _mask((_, _) => true);
    for (final look in OwnLook.values) {
      final made = _make(noise, all, look)!;
      expect(made.file.length, lessThanOrEqualTo(ItemMaker.mostBytes));
    }
  });

  test('a border and an effect still fit the account', () {
    final random = Random(3);
    final grain = _photo((_, _) => random.nextInt(0x1000000));
    for (final look in OwnLook.values) {
      for (final shine in StickerShine.values) {
        final made = _make(
          grain,
          _ball,
          look,
          StickerFinish(edge: StickerEdge.white, shine: shine),
        )!;
        expect(made.file.length, lessThanOrEqualTo(ItemMaker.mostBytes));
        // As wide as it is high, still.
        expect(made.shape.width, closeTo(1.8, .1));
      }
    }
  });

  test('of nothing nothing is made', () {
    final nothing = _mask((_, _) => false);
    for (final look in OwnLook.values) {
      expect(_make(_ballPhoto, nothing, look), isNull);
    }
  });

  test('looks are told by the names the account knows', () {
    for (final look in OwnLook.values) {
      expect(OwnLook.fromCode(look.code), look);
    }
    expect(OwnLook.fromCode('clay'), isNull);
    expect(OwnLook.fromCode(null), isNull);
  });
}
