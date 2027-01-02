import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/duty_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  double contrast(Color a, Color b) {
    final (x, y) = (a.computeLuminance(), b.computeLuminance());
    return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
  }

  for (final isDark in [false, true]) {
    test('every letter can be read on its color, ${isDark ? '밤' : '낮'}', () {
      for (final MapEntry(key: name, value: label)
          in DutyPalette.names.entries) {
        final tone = DutyPalette.toneOf(name, isDark: isDark);
        expect(tone, isNotNull, reason: label);
        for (final ground in [tone!.top, tone.bottom]) {
          expect(
            contrast(tone.ink, ground),
            greaterThanOrEqualTo(4),
            reason: label,
          );
        }
        // A bar of it stands out on the page.
        expect(
          contrast(tone.chart, isDark ? const Color(0xFF17181B) : Colors.white),
          greaterThanOrEqualTo(1.9),
          reason: label,
        );
      }
    });
  }

  test('a color only a newer app knows is the one of the kind', () {
    final type = DutyType.builtInById['D']!.wearing('glitter');
    expect(DutyColors.light.toneFor(type), DutyColors.light.day);
  });
}
