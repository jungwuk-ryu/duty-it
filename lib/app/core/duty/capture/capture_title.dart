import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_digits.dart';
import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_grid.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_patches.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// What stands above the days: the year and the month, and the days of the
/// week.
class CaptureTitle {
  const CaptureTitle({this.year, this.month, this.likeness});

  final int? year;
  final int? month;

  /// How much the word beside the year looks like each month, where it does
  /// look like one but not clearly like a single one.
  final List<double>? likeness;

  /// Whether the picture itself says that it is [month].
  bool names(int month) {
    final likeness = this.likeness;
    return this.month == month ||
        likeness != null &&
            likeness[month - 1] > likeness.reduce(math.max) - .06;
  }

  static const shortMonths = [
    ...['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun'],
    ...['Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'],
  ];
  static const fullMonths = [
    ...['January', 'February', 'March', 'April', 'May', 'June', 'July'],
    ...['August', 'September', 'October', 'November', 'December'],
  ];

  /// From Sunday on, in the ways calendars write them.
  static const weekdays = [
    ['일', '월', '화', '수', '목', '금', '토'],
    ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
    ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'],
    ['S', 'M', 'T', 'W', 'T', 'F', 'S'],
    ['일요일', '월요일', '화요일', '수요일', '목요일', '금요일', '토요일'],
  ];

  factory CaptureTitle.read(
    CaptureInk ink,
    List<CaptureDigit> digits,
    CaptureNumbers numbers,
    CaptureGrid grid,
    CaptureGlyphs glyphs,
  ) {
    final top = grid.baselines.first - grid.dateHeight * .9;
    final clock = _clockOf(digits, ink);
    final year = sortedBy(
      numbers.years.where((year) => year.bottom < top),
      (year) => -year.height,
    ).firstOrNull;
    final all = [
      for (final number in [...numbers.dates, ...numbers.padded])
        if (clock == null ||
            (number.bottom - clock.bottom).abs() > clock.height)
          number,
    ];
    if (year == null) {
      // A month on its own is larger than the dates under it.
      final month = sortedBy(
        all.where(
          (number) =>
              number.bottom < top &&
              number.height > grid.dateHeight * 1.12 &&
              number.value < 13 &&
              number.score > .7,
        ),
        (number) => -number.height,
      ).firstOrNull;
      return CaptureTitle(month: month?.value);
    }

    final joined = int.tryParse(year.rest);
    if (joined != null && joined >= 1 && joined < 13) {
      return CaptureTitle(year: year.value, month: joined);
    }
    final word = _wordBefore(ink, year, glyphs);
    if (word?.month case final month? when word!.score > .8) {
      return CaptureTitle(year: year.value, month: month);
    }
    int gapTo(CaptureNumber number) => number.left > year.right
        ? number.left - year.right
        : year.left - number.right;
    final beside = sortedBy(
      all.where(
        (number) =>
            number.value < 13 &&
            number.score > .7 &&
            (number.bottom - year.bottom).abs() < year.height * .28 &&
            (number.height - year.height).abs() < year.height * .2 &&
            gapTo(number) > -2 &&
            gapTo(number) < year.height * 2.6,
      ),
      gapTo,
    ).firstOrNull;
    // Some set the month large and the year small next to it.
    final large = sortedBy(
      all.where(
        (number) =>
            number.value < 13 &&
            number.score > .7 &&
            number.bottom < top &&
            number.height > year.height * 1.15 &&
            (number.bottom - year.bottom).abs() < number.height * 2 &&
            gapTo(number) < number.height * 5,
      ),
      (number) => -number.height,
    ).firstOrNull;
    final month = beside?.value ?? large?.value ?? word?.month;
    return CaptureTitle(
      year: year.value,
      month: month,
      likeness: month == null ? word?.likeness : null,
    );
  }

  /// The phone's own clock, `9:41` at the very top of a capture. The numbers
  /// in its line are the battery's and the network's, and no month.
  static CaptureDigit? _clockOf(List<CaptureDigit> digits, CaptureInk ink) {
    final high = [
      for (final digit in digits)
        if (digit.value != null &&
            digit.second == null &&
            digit.bottom < ink.image.width * .15)
          digit,
    ];
    CaptureDigit? after(CaptureDigit digit, double from, double to) => high
        .where(
          (other) =>
              other.left - digit.right >= digit.height * from &&
              other.left - digit.right < digit.height * to &&
              (other.bottom - digit.bottom).abs() < digit.height * .16 &&
              (other.height - digit.height).abs() < digit.height * .16,
        )
        .firstOrNull;
    for (final hour in high) {
      final ten = after(hour, .15, .8);
      if (ten == null || after(ten, -.12, .42) == null) continue;
      // Two dots, or it is a date.
      final dots = ink.blobs.where(
        (blob) =>
            blob.box.left >= hour.right - 1 &&
            blob.box.right <= ten.left + 1 &&
            blob.box.top >= hour.top &&
            blob.box.bottom <= hour.bottom + 1 &&
            blob.box.height < hour.height * .4,
      );
      if (dots.length == 2) return hour;
    }
    return null;
  }

  /// The month of `Oct 2026`. Null where the word looks like none.
  static ({int? month, double score, List<double> likeness})? _wordBefore(
    CaptureInk ink,
    CaptureYear year,
    CaptureGlyphs glyphs,
  ) {
    final h = year.height;
    final letters = sortedBy(
      ink.blobs
          .map((blob) => blob.box)
          .where(
            (box) =>
                box.bottom > year.top + h * .3 &&
                box.top < year.bottom &&
                box.height < h * 1.7 &&
                box.height > h * .45 &&
                box.right <= year.left + 1 &&
                box.left > year.left - h * 9,
          ),
      (box) => -box.right,
    );
    var edge = year.left;
    int? left, right;
    for (final letter in letters) {
      if (edge - letter.right > h * (left == null ? 1.3 : .5)) break;
      right ??= letter.right;
      left = math.min(left ?? letter.left, letter.left);
      edge = math.min(edge, letter.left);
    }
    if (left == null || right == null) return null;
    final word = wordIn(
      ink.image,
      left - 1.0,
      year.top - h * .4,
      right + 1.0,
      year.bottom + h * .4,
    );
    if (word == null) return null;
    final scores = [
      for (var i = 0; i < 12; i++)
        math.max(
          glyphs.wordScore(word, fullMonths[i]),
          math.max(
            glyphs.wordScore(word, shortMonths[i]),
            glyphs.wordScore(word, shortMonths[i].toUpperCase()),
          ),
        ),
    ];
    final order = sortedBy([for (var i = 0; i < 12; i++) i], (i) => -scores[i]);
    final best = scores[order[0]];
    if (best <= .6) return null;
    return (
      month: best - scores[order[1]] > .05 ? order[0] + 1 : null,
      score: best,
      likeness: scores,
    );
  }

  /// Whether the weeks start on Monday, told by the row above the dates. Null
  /// where that cannot be read. The first column starts at [left].
  static bool? startsOnMonday(
    CaptureImage image,
    CaptureGrid grid,
    double left,
    CaptureGlyphs glyphs,
  ) {
    final h = grid.dateHeight;
    final column = grid.columnWidth;
    final foot = grid.baselines.first - h * 1.12;
    final top = math.max(0, (foot - h * 4.2).round());
    final bottom = math.max(0, foot.round());
    if (bottom - top < h * .8) return null;
    final spans = [
      for (var i = 0; i < 7; i++)
        (
          math.max(0.0, left + i * column + column * .04),
          math.min(
            image.width.toDouble(),
            left + (i + 1) * column - column * .04,
          ),
        ),
    ];
    final ground = image
        .commonColor(CaptureBox(0, top, image.width, bottom), step: 2)
        .color;
    // In how many columns something stands, line by line.
    final filled = [
      for (var y = top; y < bottom; y++)
        spans.where((span) {
          for (var x = span.$1.round(); x < span.$2; x++) {
            if (image.contrast(x, y, ground) > 44) return true;
          }
          return false;
        }).length,
    ];
    var end = filled.length - 1;
    while (end > 0 && filled[end] < 5) {
      end--;
    }
    if (end <= 2) return null;
    var start = end;
    while (start > 0 && filled[start - 1] >= 1) {
      start--;
    }
    if (end - start < h * .4 || end - start > h * 2) return null;

    final words = [
      for (final (from, to) in spans)
        wordIn(image, from, top + start - 1.0, to, top + end + 2.0),
    ];
    final read = words.nonNulls.length;
    if (read < 6) return null;
    var sunday = 0.0, monday = 0.0;
    for (final names in weekdays) {
      double score(int first) {
        var sum = 0.0;
        for (final (i, word) in words.indexed) {
          if (word == null) continue;
          sum += glyphs.wordScore(word, names[(i + first) % 7]);
        }
        return sum / read;
      }

      sunday = math.max(sunday, score(0));
      monday = math.max(monday, score(1));
    }
    if (math.max(sunday, monday) <= .6) return null;
    if ((sunday - monday).abs() <= .06) return null;
    return monday > sunday;
  }

  /// The one word somewhere between the edges. Null where nothing is written.
  static CaptureShape? wordIn(
    CaptureImage image,
    double left,
    double top,
    double right,
    double bottom,
  ) {
    final x0 = math.max(0, left.round());
    final y0 = math.max(0, top.round());
    final x1 = math.min(image.width, right.round());
    final y1 = math.min(image.height, bottom.round());
    if (x1 - x0 < 4 || y1 - y0 < 5) return null;
    final ground = image.commonColor(CaptureBox(x0, y0, x1, y1)).color;
    var strongest = 0.0;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        strongest = math.max(strongest, image.contrast(x, y, ground));
      }
    }
    if (strongest < 40) return null;
    var l = x1, t = y1, r = -1, b = -1;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        if (image.contrast(x, y, ground) <= strongest * .42) continue;
        if (x < l) l = x;
        if (x > r) r = x;
        if (y < t) t = y;
        if (y > b) b = y;
      }
    }
    if (r - l < 2 || b - t < 4) return null;
    return PatchWriting.on(image, CaptureBox(l, t, r + 1, b + 1), ground).shape;
  }
}
