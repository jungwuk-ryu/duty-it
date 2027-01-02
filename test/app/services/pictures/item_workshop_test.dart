import 'dart:math';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/thing_choice.dart';
import 'package:duty_it/app/core/pictures/square_photo.dart';
import 'package:duty_it/app/services/pictures/item_workshop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// A red ball on white, or on nothing, as a file.
Future<Uint8List> _ball(int width, int height, {bool isAlone = false}) async {
  final size = ui.Size(width.toDouble(), height.toDouble());
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  if (!isAlone) {
    canvas.drawRect(
      ui.Offset.zero & size,
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
  }
  canvas.drawCircle(
    size.center(ui.Offset.zero),
    height * .3,
    ui.Paint()..color = const ui.Color(0xFFE02020),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const workshop = ItemWorkshop();

  List<int> at(Pixels pixels, int x, int y) {
    final i = (y * pixels.width + x) * 4;
    return pixels.bytes.sublist(i, i + 4);
  }

  /// A rough line around the ball in the middle.
  Outline ring(Pixels photo) => [
    for (var k = 0; k < 36; k++)
      (
        photo.width / 2 + photo.height * .38 * cos(k * pi / 18),
        photo.height / 2 + photo.height * .38 * sin(k * pi / 18),
      ),
  ];

  test('opens a photo no larger than it needs to be', () async {
    final (:pixels, :image) = await workshop.open(await _ball(3000, 1500));
    expect((pixels.width, pixels.height), (1024, 512));
    expect((image.width, image.height), (1024, 512));
    final small = await workshop.open(await _ball(300, 400));
    expect((small.pixels.width, small.pixels.height), (300, 400));
    expect(workshop.open(Uint8List.fromList([1, 2, 3])), throwsA(anything));
  });

  test('puts paper behind a picture without a ground', () async {
    final (:pixels, image: _) = await workshop.open(
      await _ball(120, 100, isAlone: true),
    );
    expect(at(pixels, 0, 0), [255, 255, 255, 255]);
    expect(at(pixels, 60, 50), [224, 32, 32, 255]);
  });

  test('finds the thing in a line, and makes an item of it', () async {
    final (:pixels, image: _) = await workshop.open(await _ball(240, 200));
    final MarkedPart(:thing, :all) = (await workshop.outline(
      pixels,
      ring(pixels),
    ))!;
    expect(thing!.holds(120, 100), isTrue);
    // Inside of the line, but beside the ball.
    expect(thing.holds(120, 168), isFalse);
    expect(all.holds(120, 168), isTrue);

    for (final look in OwnLook.values) {
      final plain = (await workshop.make(pixels, thing, look))!;
      final made = await workshop.finish(plain, look, const StickerFinish());
      expect(String.fromCharCodes(made.file.sublist(8, 12)), 'WEBP');
      expect(made.shape.width / made.shape.height, closeTo(1, .15));
    }

    expect(await workshop.outline(pixels, [(5, 5), (6, 5), (6, 6)]), isNull);
  });

  test('shows an item as large as a screen', () async {
    final (:pixels, image: _) = await workshop.open(await _ball(240, 200));
    final ball = (await workshop.touch(pixels, 100, 90))!.mask;
    const finish = StickerFinish(edge: StickerEdge.mint);
    for (final look in OwnLook.values) {
      final large = await workshop.portrait(pixels, ball, look, finish);
      // Large pixels are as good as they get.
      if (look == OwnLook.pixel) {
        expect(large, isNull);
        continue;
      }
      expect(large!.width, inInclusiveRange(600, 900));
      expect(large.width / large.height, closeTo(1, .05));
      final data = await large.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      final drawn = Pixels(
        data!.buffer.asUint8List(),
        width: large.width,
        height: large.height,
      );
      expect(at(drawn, 0, 0)[3], lessThan(30));
      final [red, green, _, all] = at(
        drawn,
        large.width ~/ 2,
        large.height ~/ 2,
      );
      expect(red, greaterThan(green + 90));
      expect(all, 255);
    }
  });

  test('finds the thing under a finger', () async {
    final (:pixels, image: _) = await workshop.open(await _ball(240, 200));
    final ball = (await workshop.touch(pixels, 100, 90))!;
    expect(ball.mask.holds(120, 100), isTrue);
    expect(ball.mask.holds(120, 168), isFalse);
    expect(await workshop.touch(pixels, 10, 10), isNull);
    // There is nothing around it.
    expect(await workshop.touch(pixels, 100, 90, chosen: ball.mask), isNull);
  });

  test('draws what is chosen as a stencil', () async {
    final (:pixels, image: _) = await workshop.open(await _ball(240, 200));
    final part = await workshop.outline(pixels, ring(pixels));
    final stencil = await workshop.stencil(part!.all);
    final data = await stencil.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    final drawn = Pixels(data!.buffer.asUint8List(), width: 240, height: 200);
    expect(at(drawn, 120, 100), [255, 255, 255, 255]);
    expect(at(drawn, 2, 2).last, 0);
  });

  test('a square goes beside a D-day', () async {
    final (:pixels, image: _) = await workshop.open(await _ball(600, 400));
    final file = await workshop.square(pixels, sides: SquarePhoto.forCard);
    final square = await workshop.open(file);
    expect((square.pixels.width, square.pixels.height), (216, 216));
    expect(at(square.pixels, 108, 108), [224, 32, 32, 255]);
  });
}
