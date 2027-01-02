import 'dart:io';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/decor/paper_inks.dart';
import 'package:duty_it/app/core/utils/perceived_color.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _decode(String path) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  return (await codec.getNextFrame()).image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every item has its pictures, by day and by night', () async {
    expect(DecorItem.all, hasLength(52));
    expect({for (final item in DecorItem.all) item.id}, hasLength(52));
    for (final item in DecorItem.all) {
      // One's own items start like that.
      expect(item.id, isNot(startsWith('my')));
      for (final pose in item.isLiving ? ItemPose.values : [ItemPose.free]) {
        final shape = item.shape(pose);
        for (final isNight in [false, true]) {
          final image = await _decode(item.picture(pose, isNight: isNight));
          expect(
            image.width / image.height,
            closeTo(shape.width / shape.height, .03),
            reason: item.picture(pose, isNight: isNight),
          );
          image.dispose();
        }
      }
    }
  });

  test('the packs begin with the season of the day', () {
    for (final (month, season) in [
      (1, DecorPack.winter),
      (3, DecorPack.spring),
      (5, DecorPack.spring),
      (6, DecorPack.summer),
      (8, DecorPack.summer),
      (9, DecorPack.autumn),
      (11, DecorPack.autumn),
      (12, DecorPack.winter),
    ]) {
      final packs = DecorPack.on(DateTime(2027, month, 15));
      expect(packs.take(4), [
        DecorPack.own,
        DecorPack.basic,
        season,
        DecorPack.nursing,
      ]);
      expect(packs.toSet(), DecorPack.values.toSet());
      expect(packs, hasLength(DecorPack.values.length));
    }
    expect(DecorPack.on(DateTime(2027, 7)).skip(4), [
      DecorPack.autumn,
      DecorPack.winter,
      DecorPack.spring,
    ]);
  });

  test('each month has a scene with all of its frames', () async {
    expect(PixelScene.values, hasLength(12));
    expect(PixelScene.of(1).label, '겨울 온천');
    expect(PixelScene.of(12).label, '눈 오는 마을');
    for (final scene in PixelScene.values) {
      final rows = (scene.frames / scene.columns).ceil();
      expect(scene.still, lessThan(scene.frames));
      for (final isNight in [false, true]) {
        for (final (path, columns, height) in [
          (
            scene.skyFrames(isNight: isNight),
            scene.columns,
            rows * PixelScene.skyHeight,
          ),
          (
            scene.groundFrames(isNight: isNight),
            scene.columns,
            rows * PixelScene.groundHeight,
          ),
          (scene.stillGround(isNight: isNight), 1, PixelScene.groundHeight),
        ]) {
          final image = await _decode(path);
          expect(
            (image.width, image.height),
            (columns * PixelScene.width, height),
            reason: path,
          );
          image.dispose();
        }
      }
    }
  });

  test('a paper is found by what the account calls it', () {
    for (final paper in <DecorPaper>[
      ...PlainPaper.values,
      ...PixelScene.values,
      const SceneOfTheMonth(),
      ...StickerBag.values,
    ]) {
      expect(DecorPaper.fromCode(paper.code), same(paper));
      // As the server takes names.
      expect(paper.code, matches(r'^[A-Za-z0-9]{1,32}$'));
    }
    expect(DecorPaper.fromCode(null), isNull);
    expect(DecorPaper.fromCode('of a later version'), isNull);
    expect(TapePattern.fromCode('stripe'), TapePattern.stripe);
    expect(TapePattern.fromCode('lace'), isNull);
  });

  group('everything written on a paper can be read', () {
    void check(PaperInks inks, List<ui.Color> surfaces, String reason) {
      for (final surface in surfaces) {
        double on(ui.Color ink) => PerceivedColor.contrast(ink, surface);
        expect(on(inks.text), greaterThanOrEqualTo(6.95), reason: reason);
        expect(on(inks.secondary), greaterThanOrEqualTo(5.95), reason: reason);
        for (final ink in [inks.muted, inks.sunday, inks.saturday]) {
          expect(on(ink), greaterThanOrEqualTo(4.55), reason: reason);
        }
      }
    }

    for (final paper in PlainPaper.values) {
      test('on ${paper.label}', () {
        for (final isNight in [false, true]) {
          final inks = PaperInks.on(paper, isNight: isNight);
          expect(inks.isNight, isNight || paper.isAlwaysDark);
          final (:ground, :pattern) = paper.groundAt(isNight: inks.isNight);
          check(inks, [
            ground,
            paper == PlainPaper.night ? PaperInks.nightSkyFoot : pattern,
            inks.card,
          ], '${paper.label}, night: $isNight');
        }
      });
    }

    test('and over every scene', () {
      for (final scene in PixelScene.values) {
        for (final isNight in [false, true]) {
          final inks = PaperInks.over(scene, isNight: isNight);
          final sky = scene.skyAt(isNight: isNight);
          check(inks, [
            sky.top,
            sky.low,
            inks.card,
            ui.Color(isNight ? 0xFF565656 : 0xFFC0C0C0),
          ], '${scene.label}, night: $isNight');
        }
      }
    });
  });
}
