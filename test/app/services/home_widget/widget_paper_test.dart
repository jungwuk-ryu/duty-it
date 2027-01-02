import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/services/home_widget/widget_paper.dart';
import 'package:flutter_test/flutter_test.dart';

/// The cases that hold the phones' own code to the same rules.
final Map<String, dynamic> _shared = (jsonDecode(
  File('test/fixtures/home_widgets.json').readAsStringSync(),
) as Map<String, dynamic>)['paper'];

Map<String, dynamic> _fileOf(String? paper, {bool? isAlwaysNight}) =>
    jsonDecode(
      jsonEncode(
        WidgetPaper.of(Decor(paperCode: paper, isAlwaysNight: isAlwaysNight)),
      ),
    );

String _hex(Object? rgb) =>
    (rgb! as int).toRadixString(16).toUpperCase().padLeft(6, '0');

/// One look, as the phones' tests say it.
String _spoken(Map<String, dynamic> look) => [
  look['isNight'] == true ? 'night' : 'day',
  (look['ground'] as List).map(_hex).join('-'),
  if (look['pattern'] case final pattern?)
    '$pattern ${look['ink'] == null ? '-' : _hex(look['ink'])}',
  if (look['picture'] case final String picture)
    '${picture.split('/').last.split('.').first} ${look['underfoot']}',
  for (final ink in ['text', 'muted', 'sunday', 'saturday']) _hex(look[ink]),
].join(' ');

void main() {
  group('the file', () {
    for (final Map<String, dynamic> shared in _shared['cases']) {
      test('for ${shared['paper']}, by night ${shared['isAlwaysNight']}', () {
        final file = _fileOf(
          shared['paper'],
          isAlwaysNight: shared['isAlwaysNight'],
        );
        expect(file, shared['file']);
        for (final Map<String, dynamic> month in shared['shown']) {
          final looks = file['looks'] as List?;
          final look = looks?[file['months'][month['month'] - 1]];
          for (final mode in ['light', 'dark']) {
            expect(look == null ? null : _spoken(look[mode]), month[mode]);
          }
        }
      });
    }

    test('has every month in every paper there is', () {
      for (final paper in <DecorPaper>[
        ...PlainPaper.forCalendar,
        ...PixelScene.values,
        const SceneOfTheMonth(),
      ]) {
        final file = _fileOf(paper.code);
        final looks = file['looks'] as List;
        expect(file['months'], hasLength(12), reason: paper.label);
        expect((file['months'] as List).toSet(), {
          for (var index = 0; index < looks.length; index++) index,
        });
        for (final look in looks) {
          for (final side in [look['light'], look['dark']]) {
            expect(side['ground'], isNotEmpty);
            // Either is there to be found, with the app.
            if (side['picture'] case final String picture) {
              expect(File(picture).existsSync(), isTrue, reason: picture);
            } else if (paper != PlainPaper.dusk) {
              expect(side['pattern'], paper.code);
            }
          }
        }
      }
      expect(_fileOf(const SceneOfTheMonth().code)['looks'], hasLength(12));
    });

    test('has the back of the bag alone for one of stickers', () {
      for (final bag in StickerBag.values) {
        final file = _fileOf(bag.code);
        expect(file['looks'], hasLength(1));
        for (final isNight in [false, true]) {
          final look = file['looks'][0][isNight ? 'dark' : 'light'];
          final (:ground, :pattern) = StickerBag.groundAt(isNight: isNight);
          expect(look['isNight'], isNight);
          expect(look['ground'], [
            for (final color in [ground, pattern]) color.toARGB32() & 0xFFFFFF,
          ]);
          expect(look, isNot(contains('pattern')));
          expect(look, isNot(contains('picture')));
        }
      }
    });

    test('has a scene go with the phone unless somebody said otherwise', () {
      List<bool> nights(String paper, {bool? isAlwaysNight}) {
        final look = _fileOf(paper, isAlwaysNight: isAlwaysNight)['looks'][0];
        return [look['light']['isNight'], look['dark']['isNight']];
      }

      final sea = PixelScene.sea.code;
      expect(nights(sea), [false, true]);
      expect(nights(sea, isAlwaysNight: true), [true, true]);
      expect(nights(sea, isAlwaysNight: false), [false, false]);
      // That was asked of scenes alone, and a sky full of stars has no day.
      expect(nights(PlainPaper.grid.code, isAlwaysNight: true), [false, true]);
      expect(nights(PlainPaper.night.code), [true, true]);
    });

    test('is one without a paper for a plain calendar, and for a paper of a '
        'later version', () {
      expect(WidgetPaper.of(null), {'version': 1});
      expect(_fileOf(null), {'version': 1});
      expect(_fileOf('origami'), {'version': 1});
    });
  });

  group('the ground under a month', () {
    for (final Map<String, dynamic> shared in _shared['grounds']) {
      final {'weeks': int weeks, 'width': num width, 'height': num height} =
          shared;
      test('of $weeks weeks in $width × $height', () {
        final ground = WidgetGround.under(
          weeks: weeks,
          width: width.toDouble(),
          height: height.toDouble(),
        );
        expect(ground?.name, shared['ground']);
        expect(ground?.heightAt(width.toDouble()) ?? 0, shared['leaves']);
      });
    }

    test('never takes the names’ room from the weeks', () {
      for (var height = 150.0; height < 900; height += 7) {
        for (final weeks in [4, 5, 6]) {
          final ground = WidgetGround.under(
            weeks: weeks,
            width: 364,
            height: height,
          );
          if (ground == null) continue;
          expect(
            (height - ground.heightAt(364)) / weeks,
            greaterThanOrEqualTo(43),
          );
        }
      }
    });

    test('shows 콩이 whole, and leaves nothing out of the picture that is not '
        'there', () {
      const strip = WidgetGround.strip;
      for (final scene in PixelScene.values) {
        expect(
          scene.underfoot + strip.gone,
          lessThanOrEqualTo(PixelScene.groundHeight),
          reason: scene.label,
        );
      }
      expect(WidgetGround.whole.gone, PixelScene.groundHeight);
      // The weeks end above what is quite there.
      for (final ground in WidgetGround.values) {
        expect(ground.solid, lessThan(ground.gone));
      }
    });
  });
}
