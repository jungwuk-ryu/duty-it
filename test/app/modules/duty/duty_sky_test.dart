import 'package:duty_it/app/core/utils/perceived_color.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every line on the card reads at every minute of the day', () {
    for (var minute = 0; minute < 24 * 60; minute++) {
      final sky = DutySky.atMinute(minute);
      for (final color in sky.colors) {
        // The quietest letters on it.
        final ink = Color.alphaBlend(sky.ink.withValues(alpha: .84), color);
        expect(
          PerceivedColor.contrast(ink, color),
          greaterThanOrEqualTo(4.5),
          reason: 'at minute $minute over $color',
        );
      }
      expect(sky.progress, inInclusiveRange(0, 1));
    }
  });

  test('buttons in the ink turned around read as well', () {
    for (var minute = 0; minute < 24 * 60; minute += 5) {
      final sky = DutySky.atMinute(minute);
      expect(PerceivedColor.contrast(sky.ink, sky.inverse), greaterThan(12));
    }
  });

  test('is dark at midnight and light at noon', () {
    expect(DutySky.at(DateTime.utc(2026, 12, 8)).isLight, isFalse);
    expect(DutySky.at(DateTime.utc(2026, 12, 8)).stars, 1);
    final noon = DutySky.at(DateTime.utc(2026, 12, 8, 12));
    expect(noon.isLight, isTrue);
    expect(noon.isSunUp, isTrue);
    expect(noon.stars, 0);
  });

  test('changes a little from one minute to the next', () {
    var before = DutySky.atMinute(0);
    for (var minute = 1; minute < 24 * 60; minute++) {
      final sky = DutySky.atMinute(minute);
      // Letters turn from white to dark twice a day; the sky takes a step then.
      if (sky.isLight == before.isLight) {
        for (var i = 0; i < 3; i++) {
          final step =
              (sky.colors[i].computeLuminance() -
                      before.colors[i].computeLuminance())
                  .abs();
          expect(step, lessThan(.04), reason: 'at minute $minute');
        }
      }
      before = sky;
    }
  });
}
