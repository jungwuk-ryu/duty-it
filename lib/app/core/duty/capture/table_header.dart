import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/capture_title.dart';
import 'package:duty_it/app/core/duty/capture/table_lattice.dart';
import 'package:duty_it/app/core/duty/capture/table_writing.dart';

/// The row of a table that says which column is which day.
class TableHeader {
  const TableHeader({
    required this.row,
    required this.firstColumn,
    required this.firstDay,
    required this.lastDay,
    required this.firstRow,
    required this.score,
    this.firstWeekday,
    this._weekdays,
  });

  /// The row with the dates.
  final int row;

  /// The column of the [firstDay].
  final int firstColumn;

  /// The days there are. All of a month begin with the 1st and end with the
  /// 28th at least. What is missing was cut off by the edge of the photo.
  final int firstDay;
  final int lastDay;

  /// Whether none of a month is missing, but perhaps some of its last days.
  bool get isWhole => firstDay == 1 && lastDay >= _leastMonth;

  /// The first row under it.
  final int firstRow;

  /// How much it looks like a row of dates.
  final double score;

  /// The day of the week of the 1st, 0 for Sunday. Null where that cannot be
  /// read.
  final int? firstWeekday;

  /// What the days of the week are called, from Sunday on.
  final List<String>? _weekdays;

  /// Whether [written], the cells of another row from the [firstColumn] on, are
  /// the dates again, or the days of the week.
  bool isRepeatedBy(List<CaptureShape?> written, CaptureGlyphs glyphs) {
    double score(String Function(int day) word) {
      var sum = 0.0;
      var count = 0;
      for (final (i, shape) in written.indexed) {
        if (shape == null) continue;
        sum += glyphs.wordScore(shape, word(firstDay + i));
        count++;
        // Hopeless already.
        if (count == 6 && sum < 6 * .3) return 0;
      }
      return count == 0 ? 0 : sum / count;
    }

    // Duties look a little like the days of the week, but as much like those of
    // the next day.
    bool says(String Function(int day) word) {
      final own = score(word);
      return own >= _leastScore &&
          own - score((day) => word(day + 1)) > _leastLead;
    }

    final (names, first) = (_weekdays, firstWeekday);
    return says(_plain) ||
        says(_padded) ||
        names != null &&
            first != null &&
            says((day) => names[(first + day - 1) % 7]);
  }

  /// How dates may be written.
  static String _plain(int day) => '$day';
  static String _padded(int day) => day < 10 ? '0$day' : '$day';

  static Set<String> get words => {
    for (var day = 1; day <= 31; day++) ...{_plain(day), _padded(day)},
  };

  /// Looks for it in [table], whose rows are the first ones of the lattice.
  /// Null where no row counts days.
  static TableHeader? find(FlatTable table, CaptureGlyphs glyphs) {
    final columns = table.columns.length - 1;
    final rows = [
      for (var row = 0; row + 1 < table.rows.length; row++)
        [
          for (var column = 0; column < columns; column++)
            TableWriting.linesIn(table.image, table.cell(column, row)),
        ],
    ];
    final dates = _datesIn(rows, columns, glyphs);
    if (dates == null) return null;
    final (:row, :line, :column, :day, :score, :form) = dates;

    // The last days one by one, as beside them there may be sums.
    var lastDay = math.min(_leastMonth, day + columns - column - 1);
    var most = 0.0;
    var sum = 0.0;
    for (var next = _leastMonth + 1; next <= 31; next++) {
      final at = column + next - day;
      if (at >= columns) break;
      final shape = rows[row][at].elementAtOrNull(line)?.shape;
      final own = shape == null ? 0.0 : glyphs.wordScore(shape, form(next));
      sum += math.max(0, own) / score - _leastShare;
      if (sum <= most) continue;
      most = sum;
      lastDay = next;
    }

    // The days of the week are in the same cells, or in the row above or
    // below.
    final length = lastDay - day + 1;
    ({int row, int first, double lead, List<String> names})? week;
    for (final (at, other) in [
      (row, line == 0 ? 1 : 0),
      (row + 1, 0),
      (row - 1, 0),
    ]) {
      if (at < 0 || at >= rows.length) continue;
      final written = [
        for (var i = 0; i < length; i++)
          rows[at][column + i].elementAtOrNull(other)?.shape,
      ];
      if (written.nonNulls.length < length * .8) continue;
      for (final names in CaptureTitle.weekdays) {
        final scores = [
          for (var first = 0; first < 7; first++)
            [
                  for (final (i, shape) in written.indexed)
                    shape == null
                        ? 0.0
                        : glyphs.wordScore(shape, names[(first + i) % 7]),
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
        week = (row: at, first: first, lead: highest - next, names: names);
      }
    }
    return TableHeader(
      row: row,
      firstColumn: column,
      firstDay: day,
      lastDay: lastDay,
      firstRow: math.max(row, week?.row ?? row) + 1,
      score: score,
      firstWeekday: week == null ? null : (week.first - day + 1) % 7,
      weekdays: week?.names,
    );
  }

  /// Where [rows] count days. Null where none does.
  static _Dates? _datesIn(
    List<List<List<TableWriting>>> rows,
    int columns,
    CaptureGlyphs glyphs,
  ) {
    final lines = [
      for (final (row, cells) in rows.indexed)
        for (final line in [0, 1])
          (
            row: row,
            line: line,
            written: [
              for (final lines in cells) lines.elementAtOrNull(line)?.shape,
            ],
          ),
    ];
    // All days beginning with the 1st in some column, or some of them: a photo
    // that cuts off the others still has each one between its edges, so they go
    // on from the first column to the last. The second is how much any others
    // look like days.
    (_Dates?, double) among(Iterable<int> ahead, {required int least}) {
      _Dates? best;
      var next = 0.0;
      for (final (:row, :line, :written) in lines) {
        if (written.nonNulls.length < least * .85) continue;
        for (final form in [_plain, _padded]) {
          for (final ahead in ahead) {
            final column = math.max(0, -ahead);
            final day = column + ahead + 1;
            final length = math.min(columns - column, _leastMonth - day + 1);
            if (length < least) continue;
            var sum = 0.0;
            for (var i = 0; i < length; i++) {
              final shape = written[column + i];
              if (shape != null) sum += glyphs.wordScore(shape, form(day + i));
              // Hopeless already.
              if (i == 8 && sum < 9 * .3) break;
            }
            final score = sum / length;
            final isOther = best != null && best.day - best.column != ahead + 1;
            if (score <= (best?.score ?? 0)) {
              if (isOther) next = math.max(next, score);
              continue;
            }
            if (isOther) next = best.score;
            best = (
              row: row,
              line: line,
              column: column,
              day: day,
              score: score,
              form: form,
            );
          }
        }
      }
      return (best, next);
    }

    final (whole, _) = among([
      for (var column = 0; column + _leastMonth <= columns; column++) -column,
    ], least: _leastMonth);
    final least = whole?.score ?? 0;
    if (least >= _surely) return whole;
    final (part, next) = among([
      for (var ahead = _leastDays - columns; ahead < _leastMonth; ahead++)
        ahead,
    ], least: _leastDays);
    // From the 4th to the 31st there are as many as in a whole month, and one
    // blurred number looks a little like any other.
    if (part != null &&
        part.score >= math.max(_leastPart, least + _leastLead) &&
        part.score - next >= _leastLead) {
      return part;
    }
    return least >= _leastScore ? whole : null;
  }

  static const _leastScore = .5;
  static const _surely = .75;

  /// How many days a month has at least, and how many a photo has to show that
  /// cuts some off.
  static const _leastMonth = 28;
  static const _leastDays = 10;

  /// Fewer days are easier to take for others, so they have to look more like
  /// themselves, and clearly more than like those before and after them.
  static const _leastPart = .56;
  static const _leastLead = .1;

  /// How much a date looks like itself, for what the others do.
  static const _leastShare = .56;
}

/// A row of days: the first of them, and the column it is in.
typedef _Dates = ({
  int row,
  int line,
  int column,
  int day,
  double score,
  String Function(int) form,
});
