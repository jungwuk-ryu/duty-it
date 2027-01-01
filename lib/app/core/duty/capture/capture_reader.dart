import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_digits.dart';
import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_grid.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/capture/capture_months.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_patches.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/capture_title.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';

/// Reads a month off a picture of a calendar: which month it is, and which
/// mark each day has. It works on the pixels alone, on the phone, and knows no
/// app: the dates are found first, then the seven columns they stand in, then
/// what repeats in the cells.
class CaptureReader {
  const CaptureReader(this.glyphs, this.meanings);

  final CaptureGlyphs glyphs;

  /// What a mark may stand for.
  final List<CaptureMeaning> meanings;

  /// Everything whose look has to be known to read a calendar with
  /// [meanings] on it.
  static Set<String> wordsFor(List<CaptureMeaning> meanings) => {
    for (var digit = 0; digit < 10; digit++) '$digit',
    for (final names in CaptureTitle.weekdays) ...names,
    ...CaptureTitle.shortMonths,
    for (final month in CaptureTitle.shortMonths) month.toUpperCase(),
    ...CaptureTitle.fullMonths,
    for (final meaning in meanings) ...meaning.words,
  };

  /// Null where no calendar is found. [now] helps to choose between the years
  /// whose months look the same.
  CaptureReading? read(CaptureImage image, {required DateTime now}) {
    if (image.height < CaptureImage.leastHeight ||
        image.height > CaptureImage.mostHeight) {
      return null;
    }
    final ink = CaptureInk.of(image);
    final found = _find(image, ink);
    if (found == null) return null;
    final (digits, numbers, grid) = found;

    final left = _leftEdge(grid, image.width);
    final title = CaptureTitle.read(ink, digits, numbers, grid, glyphs);
    final length = _length(grid, digits, numbers, title, image);
    final startsOnMonday =
        CaptureTitle.startsOnMonday(image, grid, left, glyphs) ??
        _redSunday(ink, grid, length);
    final cells = _cells(grid, left, length, image.height);
    final marks = CaptureMarks.read(image, grid, cells);
    final months = _months(grid, length, title, startsOnMonday, now);
    final h = grid.dateHeight;
    return CaptureReading(
      area: CaptureBox(
        math.max(0, left.round()),
        math.max(0, (grid.baselines.first - h * 1.7).round()),
        math.min(image.width, (left + grid.columnWidth * 7).round()),
        math.min(
          image.height,
          (grid.baselines.last + grid.rowHeight - h * 1.3).round(),
        ),
      ),
      length: length,
      months: months,
      isMonthWritten: months.isNotEmpty && title.names(months.first.month),
      days: marks.days,
      marks: marks.marks,
      guesses: CaptureNames(
        glyphs,
        meanings,
      ).ofMonth([for (final mark in marks.marks) mark.look.shape]),
      ground: marks.ground,
    );
  }

  /// The dates and where they stand. Somebody may have chosen a font for the
  /// whole phone that is unlike those known here: then what only just looks like
  /// a digit counts as well, and where the dates stand tells which are.
  (List<CaptureDigit>, CaptureNumbers, CaptureGrid)? _find(
    CaptureImage image,
    CaptureInk ink,
  ) {
    (List<CaptureDigit>, CaptureNumbers, CaptureGrid)? best;
    for (final surely in const [.55, .36]) {
      final digits = CaptureDigit.read(ink, glyphs, surely: surely);
      final numbers = CaptureNumbers.of(digits);
      final grid = CaptureGrid.fit(numbers.dates, image.width);
      if (grid == null || !_isCalendar(grid, digits, image)) continue;
      if (grid.dates.length > (best?.$3.dates.length ?? 0)) {
        best = (digits, numbers, grid);
      }
      if (grid.dates.length >= _plenty) break;
    }
    return best;
  }

  /// With this many dates read there is no need to look any closer.
  static const _plenty = 18;

  /// Nine dates that fit are enough. Six are, if the others are there too but
  /// hard to read.
  bool _isCalendar(
    CaptureGrid grid,
    List<CaptureDigit> digits,
    CaptureImage image,
  ) {
    final fitting = grid.dates.length;
    if (fitting >= 9) return true;
    if (fitting < 6) return false;
    if (grid.presence(digits) >= .78) return true;
    var read = 0;
    for (var day = 1; day <= 28; day++) {
      if (grid.peek(image, glyphs, day) == '$day') read++;
    }
    return read >= 9;
  }

  static double _leftEdge(CaptureGrid grid, int width) {
    final column = grid.columnWidth;
    final anchor = grid.anchor;
    final even = (width - 7 * column) / 2;
    final left = switch (grid.side) {
      DateSide.center => anchor - column / 2,
      DateSide.left when anchor - even >= 0 && anchor - even < column * .34 =>
        even,
      DateSide.left => anchor - math.min(column * .06, anchor),
      DateSide.right
          when anchor - column <= even &&
              even - (anchor - column) < column * .34 =>
        even,
      DateSide.right => anchor - column + column * .05,
    };
    return math.max(
      -column * .04,
      math.min(left, width - 7 * column + column * .04),
    );
  }

  /// How many days the month has, 28 to 31.
  int _length(
    CaptureGrid grid,
    List<CaptureDigit> digits,
    CaptureNumbers numbers,
    CaptureTitle title,
    CaptureImage image,
  ) {
    var length = 28;
    var isSure = false;
    for (final day in [29, 30, 31]) {
      final x = grid.anchorOf(day);
      final y = grid.baselineOf(day);
      final there = y == null || y > image.height
          ? const <int>[]
          : [
              for (final number in numbers.dates)
                if ((grid.anchorIn(number.left, number.right) - x).abs() <
                        grid.columnWidth * .16 &&
                    (number.bottom - y).abs() < grid.rowHeight * .12 &&
                    (number.height - grid.dateHeight).abs() <
                        grid.dateHeight * .3)
                  number.value,
            ];
      if (there.contains(day)) {
        length = day;
        continue;
      }
      final seen = grid.peek(image, glyphs, day);
      if (seen == '$day' ||
          seen.length == 2 &&
              (seen[0] == '${day ~/ 10}' || seen[1] == '${day % 10}')) {
        length = day;
        continue;
      }
      // The first days of the next month stand where these would.
      final next = day - length;
      if (seen == '$next' || next < 4 && there.contains(next)) {
        isSure = true;
        break;
      }
      // Not clear: two digits, or one?
      final parts = digits.where(
        (digit) =>
            digit.score > .3 &&
            y != null &&
            (digit.bottom - y).abs() < grid.rowHeight * .1 &&
            (digit.height - grid.dateHeight).abs() < grid.dateHeight * .25 &&
            digit.left > x - grid.columnWidth * .3 &&
            digit.right < x + grid.columnWidth * .3,
      );
      if (parts.length < 2) break;
      length = day;
    }
    final CaptureTitle(:year, :month) = title;
    if (isSure || year == null || month == null) return length;
    final first = DateTime.utc(year, month).weekday % 7;
    final own = DateTime.utc(year, month + 1, 0).day;
    final fits =
        first == grid.firstColumn || (first + 6) % 7 == grid.firstColumn;
    return own > length && fits ? own : length;
  }

  /// Tells by red Sundays, or blue Saturdays, whether the weeks start on
  /// Monday. Null where the days have no colours.
  static bool? _redSunday(CaptureInk ink, CaptureGrid grid, int length) {
    final CaptureInk(:image, :owners) = ink;
    final red = List.filled(7, 0.0);
    final blue = List.filled(7, 0.0);
    final counts = List.filled(7, 0);
    for (final (:number, :column, row: _) in grid.dates) {
      if (number.value > length) continue;
      var r = 0, g = 0, b = 0, n = 0;
      for (var y = number.top; y < number.bottom; y++) {
        for (var x = number.left; x < number.right; x++) {
          if (!number.blobs.contains(owners[y * image.width + x])) continue;
          final at = (y * image.width + x) * 4;
          r += image.bytes[at];
          g += image.bytes[at + 1];
          b += image.bytes[at + 2];
          n++;
        }
      }
      if (n == 0) continue;
      red[column] += (r - (g + b) / 2) / n;
      blue[column] += (b - (r + g) / 2) / n;
      counts[column]++;
    }
    for (var i = 0; i < 7; i++) {
      if (counts[i] == 0) continue;
      red[i] /= counts[i];
      blue[i] /= counts[i];
    }
    final usualRed = medianOf(red.sublist(1, 6));
    final usualBlue = medianOf(blue.sublist(1, 5));
    if (red[0] - usualRed > 26 && red[0] > red[6] + 18) return false;
    if (red[6] - usualRed > 26 && red[6] > red[0] + 18) return true;
    if (blue[6] - usualBlue > 26 && blue[5] - usualBlue < 14) return false;
    if (blue[5] - usualBlue > 26) return true;
    return null;
  }

  /// The months that start on that day of the week and are that long, the
  /// likeliest first.
  static List<DateTime> _months(
    CaptureGrid grid,
    int length,
    CaptureTitle title,
    bool? startsOnMonday,
    DateTime now,
  ) => likelyMonths(
    title,
    now: now,
    usual: -1,
    fit: (first, {required isNamed}) {
      if (daysOf(first) != length) return null;
      final weekday = first.weekday % 7;
      double? best;
      for (final monday in [false, true]) {
        // The picture names it, so the days of the week cannot be against it.
        final isAgainst = startsOnMonday != null && startsOnMonday != monday;
        if (isAgainst && !isNamed) continue;
        final column = monday ? (weekday + 6) % 7 : weekday;
        if (column != grid.firstColumn) continue;
        best = math.max(
          best ?? -100,
          monday && startsOnMonday == null ? -1.2 : 0,
        );
      }
      return best;
    },
  );

  static List<CaptureCell> _cells(
    CaptureGrid grid,
    double left,
    int length,
    int height,
  ) {
    final h = grid.dateHeight;
    return [
      for (var day = 1; day <= length; day++)
        () {
          final column = grid.columnOf(day);
          final row = grid.rowOf(day);
          final baseline = grid.baselines[row];
          final top = baseline - h;
          final next = row + 1 < grid.baselines.length
              ? grid.baselines[row + 1] - h
              : top + grid.rowHeight;
          return CaptureCell(
            day,
            CaptureBox(
              (left + column * grid.columnWidth).round(),
              (top - h * .45).round(),
              (left + (column + 1) * grid.columnWidth).round(),
              math.min(
                height,
                (math.min(next, top + grid.rowHeight * 1.3) - h * .45).round(),
              ),
            ),
            baseline: baseline,
          );
        }(),
    ];
  }
}

/// What a picture of a calendar says.
class CaptureReading {
  const CaptureReading({
    required this.area,
    required this.length,
    required this.months,
    required this.isMonthWritten,
    required this.days,
    required this.marks,
    required this.guesses,
    required this.ground,
  });

  /// The part of the picture that is the calendar.
  final CaptureBox area;

  /// How many days the month has, or the longest of [months] where the picture
  /// does not show its end.
  final int length;

  /// The months it may be, by their first days, the likeliest first.
  final List<DateTime> months;

  /// Whether the picture itself says which month it is.
  final bool isMonthWritten;
  final List<CaptureDay> days;
  final List<CaptureMark> marks;

  /// What each of [marks] most likely stands for. Null for one without
  /// writing.
  final List<CaptureGuess?> guesses;
  final CaptureColor ground;

  /// Whether something is written on a mark of several days that could not be
  /// told for sure.
  bool get hasRiddles => [
    for (final (index, mark) in marks.indexed)
      if (mark.days.length > 1) guesses[index]?.isSure ?? true,
  ].contains(false);

  /// With what the phone itself read on the picture, [scale] times as large as
  /// this one, for the marks that could not be told for sure. It knows more
  /// fonts, but says of a letter it cannot read that it is another. So most of
  /// the days have to say the same, and that has to be a duty.
  CaptureReading explainedBy(
    List<FoundText> texts,
    List<CaptureMeaning> meanings, {
    required double scale,
  }) {
    String? on(CaptureDay day) {
      final box = day.box;
      if (box == null) return null;
      final here = [
        for (final FoundText(:text, box: its) in texts)
          if (its.centerX / scale case final x
              when x > box.left && x < box.right)
            if (its.centerY / scale case final y
                when y > box.top && y < box.bottom)
              _plain(text),
      ];
      return here.length == 1 ? here.single : null;
    }

    CaptureGuess? told(CaptureMark mark) {
      final said = <String, int>{};
      for (final day in mark.days) {
        final word = on(days[day - 1]);
        if (word != null) said.update(word, (n) => n + 1, ifAbsent: () => 1);
      }
      for (final MapEntry(key: word, value: count) in said.entries) {
        if (count < 2 || count * 3 < mark.days.length * 2) continue;
        final own = [
          for (final meaning in meanings)
            for (final its in meaning.words)
              if (_plain(its) == word) (meaning, its),
        ];
        if ({for (final (meaning, _) in own) meaning}.length != 1) continue;
        final (meaning, its) = own.first;
        return CaptureGuess(meaning, its, score: 1, isSure: true);
      }
      return null;
    }

    return CaptureReading(
      area: area,
      length: length,
      months: months,
      isMonthWritten: isMonthWritten,
      days: days,
      marks: marks,
      guesses: [
        for (final (index, mark) in marks.indexed)
          switch (guesses[index]) {
            final guess? when !guess.isSure => told(mark) ?? guess,
            final guess => guess,
          },
      ],
      ground: ground,
    );
  }

  /// [text] without what is easily taken for something else.
  static String _plain(String text) =>
      text.replaceAll(RegExp(r'\s'), '').toUpperCase().replaceAll('0', 'O');
}
