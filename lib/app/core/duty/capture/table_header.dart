import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_title.dart';
import 'package:duty_it/app/core/duty/capture/table_lattice.dart';
import 'package:duty_it/app/core/duty/capture/table_writing.dart';

/// The row of a table that says which column is which day.
class TableHeader {
  const TableHeader({
    required this.row,
    required this.firstColumn,
    required this.length,
    required this.firstRow,
    required this.score,
    this.firstWeekday,
  });

  /// The row with the dates.
  final int row;

  /// The column of the 1st.
  final int firstColumn;

  /// How many days there are, 28 to 31.
  final int length;

  /// The first row under it.
  final int firstRow;

  /// How much it looks like a row of dates.
  final double score;

  /// The day of the week of the 1st, 0 for Sunday. Null where that cannot be
  /// read.
  final int? firstWeekday;

  /// How dates may be written.
  static String _plain(int day) => '$day';
  static String _padded(int day) => day < 10 ? '0$day' : '$day';

  static Set<String> get words => {
    for (var day = 1; day <= 31; day++) ...{_plain(day), _padded(day)},
  };

  /// Looks for it in [table], whose rows are the first ones of the lattice.
  /// Null where no row counts from 1 on.
  static TableHeader? find(FlatTable table, CaptureGlyphs glyphs) {
    final columns = table.columns.length - 1;
    if (columns < 28) return null;
    final rows = [
      for (var row = 0; row + 1 < table.rows.length; row++)
        [
          for (var column = 0; column < columns; column++)
            TableWriting.linesIn(table.image, table.cell(column, row)),
        ],
    ];

    ({int row, int line, int column, double score, String Function(int) form})?
    best;
    for (final (row, cells) in rows.indexed) {
      for (final line in [0, 1]) {
        final written = [
          for (final lines in cells) lines.elementAtOrNull(line),
        ];
        if (written.nonNulls.length < 24) continue;
        for (final form in [_plain, _padded]) {
          for (var column = 0; column + 28 <= columns; column++) {
            var sum = 0.0;
            for (var day = 1; day <= 28; day++) {
              final shape = written[column + day - 1]?.shape;
              if (shape != null) sum += glyphs.wordScore(shape, form(day));
              // Hopeless already.
              if (day == 9 && sum < 9 * .3) break;
            }
            final score = sum / 28;
            if (score <= (best?.score ?? 0)) continue;
            best = (
              row: row,
              line: line,
              column: column,
              score: score,
              form: form,
            );
          }
        }
      }
    }
    if (best == null || best.score < _leastScore) return null;
    final (:row, :line, :column, :score, :form) = best;

    // The last days one by one, as beside them there may be sums.
    var length = 28;
    var most = 0.0;
    var sum = 0.0;
    for (var day = 29; day <= 31 && column + day <= columns; day++) {
      final shape = rows[row][column + day - 1].elementAtOrNull(line)?.shape;
      final own = shape == null ? 0.0 : glyphs.wordScore(shape, form(day));
      sum += math.max(0, own) / score - _leastShare;
      if (sum <= most) continue;
      most = sum;
      length = day;
    }

    // The days of the week are in the same cells, or in the row above or
    // below.
    ({int row, int first, double lead})? week;
    for (final (at, other) in [
      (row, line == 0 ? 1 : 0),
      (row + 1, 0),
      (row - 1, 0),
    ]) {
      if (at < 0 || at >= rows.length) continue;
      final written = [
        for (var day = 0; day < length; day++)
          rows[at][column + day].elementAtOrNull(other)?.shape,
      ];
      if (written.nonNulls.length < length * .8) continue;
      for (final names in CaptureTitle.weekdays) {
        final scores = [
          for (var first = 0; first < 7; first++)
            [
                  for (final (day, shape) in written.indexed)
                    shape == null
                        ? 0.0
                        : glyphs.wordScore(shape, names[(first + day) % 7]),
                ].reduce((a, b) => a + b) /
                length,
        ];
        final highest = scores.reduce(math.max);
        final first = scores.indexOf(highest);
        final next = [
          for (final (i, score) in scores.indexed)
            if (i != first) score,
        ].reduce(math.max);
        if (highest < .5 || highest - next <= (week?.lead ?? .06)) continue;
        week = (row: at, first: first, lead: highest - next);
      }
    }
    return TableHeader(
      row: row,
      firstColumn: column,
      length: length,
      firstRow: math.max(row, week?.row ?? row) + 1,
      score: score,
      firstWeekday: week?.first,
    );
  }

  static const _leastScore = .5;

  /// How much a date looks like itself, for what the others do.
  static const _leastShare = .56;
}
