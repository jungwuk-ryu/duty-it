import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_digits.dart';
import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/capture_title.dart';

/// What is written above the table of a roster.
abstract final class TableTitle {
  /// How large what is above the table has to be for its writing to be read.
  static const width = 2100;
  static const height = 340;

  /// What follows a number in the name of a ward, or in that of a day.
  static const _others = ['병', '일'];

  static Set<String> get words => {
    for (var month = 1; month <= 12; month++) ...{
      '$month월',
      for (final other in _others) '$month$other',
    },
  };

  /// The months it names, the clearest first. A roster names its ward as well,
  /// and the day it was printed, so a number is a month only with the word for
  /// it or next to a year.
  static List<CaptureTitle> read(CaptureImage above, CaptureGlyphs glyphs) {
    final ink = CaptureInk.of(above);
    final numbers = CaptureNumbers.of(
      CaptureDigit.read(ink, glyphs, least: 11),
    );
    final years = numbers.years;
    // One that goes on with something nobody can read may be any.
    bool isWhole(CaptureNumber number) => !ink.blobs.any(
      (blob) =>
          !number.blobs.contains(blob.id) &&
          blob.box.height > number.height * .7 &&
          blob.box.height < number.height * 1.3 &&
          (blob.box.bottom - number.bottom).abs() < number.height * .2 &&
          blob.box.left >= number.right - 2 &&
          blob.box.left < number.right + number.height * .4,
    );
    final found = <(CaptureTitle, double)>[];
    for (final (:box, :month, :score) in _monthsIn(ink, numbers, glyphs)) {
      final beside = years
          .where(
            (year) =>
                year.left < box.left &&
                (year.bottom - box.bottom).abs() < box.height * .5,
          )
          .lastOrNull;
      found.add((
        CaptureTitle(
          year: (beside ?? (years.length == 1 ? years.single : null))?.value,
          month: month,
        ),
        score,
      ));
    }
    for (final year in years) {
      final joined = int.tryParse(year.rest);
      final beside = sortedBy(
        [...numbers.dates, ...numbers.padded].where(
          (number) =>
              number.value < 13 &&
              number.score > .5 &&
              number.left > year.right - 2 &&
              number.left - year.right < year.height * .9 &&
              (number.bottom - year.bottom).abs() < year.height * .28 &&
              (number.height - year.height).abs() < year.height * .25 &&
              isWhole(number),
        ),
        (number) => number.left,
      ).firstOrNull;
      final month = joined != null && joined >= 1 && joined < 13
          ? joined
          : beside?.value;
      if (month == null) continue;
      found.add((CaptureTitle(year: year.value, month: month), .7));
    }
    return [
      for (final (title, _) in sortedBy(found, (title) => -title.$2)) title,
    ];
  }

  /// The words like `12월` on a picture.
  static List<({CaptureBox box, int month, double score})> _monthsIn(
    CaptureInk ink,
    CaptureNumbers numbers,
    CaptureGlyphs glyphs,
  ) {
    final blobs = [
      for (final InkBlob(:box, :isDark) in ink.blobs)
        if (isDark) box,
    ];
    final found = <({CaptureBox box, int month, double score})>[];
    for (final number in [...numbers.dates, ...numbers.padded]) {
      if (number.value > 12) continue;
      final h = number.height;
      // The 2 of a 12 whose 1 nobody can read says nothing.
      final isBegun = blobs.any(
        (box) =>
            box.right <= number.left + 1 &&
            number.left - box.right < h * .4 &&
            (box.bottom - number.bottom).abs() < h * .15 &&
            box.height > h * .7 &&
            box.height < h * 1.15,
      );
      if (isBegun) continue;
      final parts = sortedBy(
        blobs.where(
          (box) =>
              box.left > number.right - 2 &&
              box.right < number.right + h * 1.8 &&
              box.centerY > number.top - h * .1 &&
              box.centerY < number.bottom + h * .2 &&
              box.height < h * 1.6,
        ),
        (box) => box.left,
      );
      var (top, right, bottom) = (number.top, number.right, number.bottom);
      double? best;
      for (final (i, part) in parts.indexed) {
        if (part.left - right > h * .5) break;
        top = math.min(top, part.top);
        right = math.max(right, part.right);
        bottom = math.max(bottom, part.bottom);
        final next = parts.elementAtOrNull(i + 1);
        if (next != null && next.left <= right) continue;
        if (right - number.right < h * .6) continue;
        final word = CaptureTitle.wordIn(
          ink.image,
          number.left - 1,
          top - 1,
          right + 1,
          bottom + 1,
        );
        if (word == null) continue;
        double like(String kind) =>
            glyphs.wordScore(word, '${number.value}$kind');
        final score = like('월');
        if (score < _leastLike || score <= (best ?? 0)) continue;
        if (_others.any((other) => like(other) > score)) continue;
        best = score;
      }
      if (best == null) continue;
      found.add((
        box: CaptureBox(number.left, number.top, right, number.bottom),
        month: number.value,
        score: best,
      ));
    }
    return found;
  }

  static const _leastLike = .66;
}
