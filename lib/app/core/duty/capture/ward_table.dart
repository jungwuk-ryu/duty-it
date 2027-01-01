import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/capture/capture_months.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_patches.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/capture_title.dart';
import 'package:duty_it/app/core/duty/capture/table_header.dart';
import 'package:duty_it/app/core/duty/capture/table_lattice.dart';
import 'package:duty_it/app/core/duty/capture/table_lines.dart';
import 'package:duty_it/app/core/duty/capture/table_marks.dart';
import 'package:duty_it/app/core/duty/capture/table_tiles.dart';
import 'package:duty_it/app/core/duty/capture/table_title.dart';
import 'package:duty_it/app/core/duty/capture/table_writing.dart';

/// The row of one person in the roster of a ward.
class WardRow {
  const WardRow(this.index, this.box, this._cells);

  /// Which row of the table it is.
  final int index;

  /// Where it is on [WardTable.picture].
  final CaptureBox box;

  /// What is written on each day. Null for nothing.
  final List<TableCell?> _cells;
}

/// A day of a row: whether something is written on it, and what that stands for
/// where nobody has to be asked.
typedef RowDay = ({bool isWritten, CaptureMeaning? meaning});

/// The month of one row, with a picture of nothing but that.
typedef RowMonth = ({CaptureReading reading, CaptureImage picture});

/// A sign of the table: what it looks like, and what that most likely stands
/// for.
typedef TableSign = ({MarkLook look, CaptureGuess? guess});

/// What is written in a cell: the place of its sign in [WardTable.signs], how
/// far it is from what that mostly looks like, and whether it may as well be
/// another one.
typedef TableEntry = ({int sign, double distance, bool isUnsure});

/// The roster of a ward on a photo: a row for everyone, a column for each day.
/// Somebody takes the row that is theirs out of it, or all of them for the
/// whole ward.
class WardTable {
  WardTable._(
    this._photo,
    this._lattice,
    this._header,
    this.picture,
    this.namesWidth,
    this.rows,
    this._marks,
    this.signs, {
    required this.months,
    required this.isMonthWritten,
    required this.length,
    required this.shown,
  });

  final CaptureImage _photo;
  final TableLattice _lattice;
  final TableHeader _header;

  /// The rows laid flat, with the names on the left.
  final CaptureImage picture;

  /// How much of it the names take.
  final int namesWidth;

  /// How much of it each day takes.
  double get dayWidth => (picture.width - namesWidth) / shown;

  /// Those with something in them.
  final List<WardRow> rows;

  final Map<TableMark, int> _marks;

  /// Everything that is written in it, no two of which are the same.
  final List<TableSign> signs;

  /// The months it may be, by their first days, the likeliest first.
  final List<DateTime> months;

  /// Whether that can be told for sure.
  final bool isMonthWritten;

  /// How many days the month has, and how many of them are on the photo.
  final int length;
  final int shown;

  /// How wide a photo has to be to be read.
  static const photoWidth = 2000;

  /// Everything whose look has to be known to read a roster with [meanings] in
  /// it.
  static Set<String> wordsFor(List<CaptureMeaning> meanings) => {
    for (var digit = 0; digit < 10; digit++) '$digit',
    for (final names in CaptureTitle.weekdays) ...names,
    ...TableHeader.words,
    ...TableTitle.words,
    for (final meaning in meanings) ...meaning.words,
  };

  /// How wide a column is made to be read.
  static const _unit = 48;

  /// The roster on [photo], whichever way up that is. Null where there is none.
  /// [now] helps to tell which month it is.
  static WardTable? find(
    CaptureImage photo,
    CaptureGlyphs glyphs,
    List<CaptureMeaning> meanings, {
    required DateTime now,
  }) {
    WardTable? best;
    // Most are ruled, but one on a screen may have tiles instead. And a phone
    // that lay flat over the paper may have taken it from the side.
    for (final (quarters, onTiles) in [
      (0, false),
      (0, true),
      for (final onTiles in [false, true])
        for (final quarters in [1, 3, 2]) (quarters, onTiles),
    ]) {
      final turned = photo.turned(quarters);
      final table = read(
        turned.width == photoWidth
            ? turned
            : CaptureImage.fit(
                turned.bytes,
                width: turned.width,
                height: turned.height,
                columns: photoWidth,
              ),
        glyphs,
        meanings,
        now: now,
        onTiles: onTiles,
      );
      if (table == null) continue;
      // Numbers that stand on their heads still look a little like dates.
      if (table._header.score >= _upright) return table;
      if (table._header.score > (best?._header.score ?? 0)) best = table;
    }
    return best;
  }

  /// How much its dates look like dates when a photo surely is the right way
  /// up.
  static const _upright = .66;

  /// The roster on [photo], which is [photoWidth] wide and the right way up.
  /// Those of a screen may be [onTiles], with hardly a line between them.
  static WardTable? read(
    CaptureImage photo,
    CaptureGlyphs glyphs,
    List<CaptureMeaning> meanings, {
    required DateTime now,
    bool onTiles = false,
  }) {
    final lattice = onTiles ? TableTiles.latticeOf(photo) : _latticeOf(photo);
    if (lattice == null) return null;
    final header = TableHeader.find(
      lattice.flatten(
        photo,
        from: 0,
        to: lattice.columns,
        top: 0,
        bottom: math.min(5, lattice.rows),
        unit: _unit,
      ),
      glyphs,
    );
    if (header == null || header.firstRow >= lattice.rows) return null;

    final (:months, :isSure) = _monthsOf(photo, lattice, header, glyphs, now);
    if (months.isEmpty) return null;
    final length = daysOf(months.first);
    final shown = math.min(length, lattice.columns - header.firstColumn);
    final flat = lattice.flatten(
      photo,
      from: header.firstColumn,
      to: header.firstColumn + shown,
      top: header.firstRow,
      bottom: lattice.rows,
      unit: _unit,
      beside: true,
    );
    final rows = <WardRow>[];
    for (var row = 0; row + 1 < flat.rows.length; row++) {
      final cells = [
        for (var day = 0; day < shown; day++)
          switch (TableWriting.inCell(
            flat.image,
            flat.cell(day, row),
            onTiles: onTiles,
          )) {
            final writing? => TableCell(row, day, writing),
            null => null,
          },
      ];
      if (cells.nonNulls.length < _leastWritten) continue;
      rows.add(
        WardRow(
          header.firstRow + row,
          CaptureBox(0, flat.rows[row], flat.image.width, flat.rows[row + 1]),
          cells,
        ),
      );
    }
    if (rows.isEmpty) return null;

    final marks = TableMarks.of([
      for (final row in rows) ...row._cells.nonNulls,
    ]);
    // Specks of a photo are like nothing else in the table.
    rows.removeWhere((row) {
      final written = row._cells.nonNulls;
      return written.length < _surelyWritten &&
          written.where((cell) => !cell.mark.isRare && !cell.isUnsure).length <
              _leastWritten;
    });
    // Sums stand on the table itself.
    if (onTiles) {
      double tiled(WardRow row) {
        final written = row._cells.nonNulls;
        return written.where((cell) => cell.writing.tile != null).length /
            written.length;
      }

      if (rows.where((row) => tiled(row) > .8).length > rows.length * .6) {
        rows.removeWhere((row) => tiled(row) < .2);
      }
    }
    if (!onTiles) _clean(rows);
    rows.removeWhere((row) => row._cells.nonNulls.length < _leastWritten);
    if (rows.isEmpty) return null;
    final (places, signs) = _named(
      marks.marks,
      CaptureNames(
        onTiles ? glyphs.alsoNarrow : glyphs,
        meanings,
        isClear: onTiles,
      ),
    );
    return WardTable._(
      photo,
      lattice,
      header,
      flat.image,
      flat.columns.first,
      rows,
      places,
      signs,
      months: months,
      isMonthWritten: isSure,
      length: length,
      shown: shown,
    );
  }

  /// A row with less than this is a gap between two teams.
  static const _leastWritten = 4;

  /// Nor are there ever as many specks in one as this.
  static const _surelyWritten = 12;

  /// Empties the cells of [rows] with nothing in them but what a screen looks
  /// like on a photo. That is far paler than any writing.
  static void _clean(List<WardRow> rows) {
    final written = sortedBy([
      for (final row in rows)
        for (final cell in row._cells.nonNulls) cell.writing.strength,
    ], (strength) => strength);
    if (written.isEmpty) return;
    final least = written[written.length * 3 ~/ 4] * .22;
    for (final WardRow(_cells: cells) in rows) {
      for (final (i, cell) in cells.indexed) {
        if (cell != null && cell.writing.strength < least) cells[i] = null;
      }
    }
  }

  static TableLattice? _latticeOf(CaptureImage photo) {
    final CaptureImage(:bytes, :width, :height) = photo;
    final luma = Uint8List(width * height);
    final turned = Uint8List(width * height);
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        final at = i * 4;
        turned[x * height + y] = luma[i] =
            (bytes[at] * 77 + bytes[at + 1] * 150 + bytes[at + 2] * 29) >> 8;
      }
    }
    return TableLattice.fit(
      TableLine.find(luma, width, height),
      TableLine.find(turned, height, width),
      height: height,
    );
  }

  /// Which month it is, by the days of the week and by what is written above.
  /// That is sure only where the two agree: a roster of last spring begins on
  /// the same day of the week as another one that is just out.
  static ({List<DateTime> months, bool isSure}) _monthsOf(
    CaptureImage photo,
    TableLattice lattice,
    TableHeader header,
    CaptureGlyphs glyphs,
    DateTime now,
  ) {
    final TableHeader(:row, :firstColumn, :length, firstWeekday: weekday) =
        header;
    // The last days may be beyond the edge of the photo, or their lines were
    // not seen.
    final isCut =
        length < 31 &&
        (firstColumn + length >= lattice.columns ||
            !lattice.shows(photo, column: firstColumn + length, row: row));
    List<DateTime> monthsFor(CaptureTitle title, {bool isAnyWeekday = false}) =>
        likelyMonths(
          title,
          now: now,
          usual: .6,
          fit: (first, {required isNamed}) {
            final isOther = weekday != null && first.weekday % 7 != weekday;
            if (isOther && !isAnyWeekday) return null;
            final days = daysOf(first);
            if (days == length) return 0;
            return isCut && days > length ? -.5 : -2;
          },
        );
    final current = now.year * 12 + now.month - 1;
    bool isRecent(DateTime first) =>
        first.year * 12 + first.month - 1 >= current - _oldest;

    final above = lattice.above(
      photo,
      row: row,
      width: TableTitle.width,
      height: TableTitle.height,
    );
    for (final title
        in above == null
            ? const <CaptureTitle>[]
            : TableTitle.read(above, glyphs)) {
      final months = monthsFor(title);
      if (months.isEmpty || months.first.month != title.month) continue;
      if (title.year ?? months.first.year case final year
          when year != months.first.year) {
        continue;
      }
      if (title.year == null && !isRecent(months.first)) continue;
      return (months: _asLong(months), isSure: true);
    }
    final months = monthsFor(const CaptureTitle());
    return (
      months: _asLong(
        // Rather that day of the week was misread than that it is so old.
        months.any(isRecent)
            ? months
            : monthsFor(const CaptureTitle(), isAnyWeekday: true),
      ),
      isSure: false,
    );
  }

  /// Hardly anybody brings in a roster that is older than this, by months.
  static const _oldest = 14;

  /// Those of [months] that have as many days as the first.
  static List<DateTime> _asLong(List<DateTime> months) => [
    for (final month in months)
      if (daysOf(month) == daysOf(months.first)) month,
  ];

  /// What each of [marks] looks like and most likely stands for. Two that
  /// surely say the same are one.
  static (Map<TableMark, int>, List<TableSign>) _named(
    List<TableMark> marks,
    CaptureNames names,
  ) {
    final guesses = names.ofRoster([
      for (final mark in marks) (mark.shape, mark.cells.length),
    ]);
    // One that is a little hard to read is known by the colour of its tile.
    for (final (i, mark) in marks.indexed) {
      final guess = guesses[i];
      if (guess == null || guess.isSure || guess.score < .6) continue;
      final isKnown = marks.indexed.any((other) {
        final (j, its) = other;
        return guesses[j] != null &&
            guesses[j]!.isSure &&
            guesses[j]!.meaning == guess.meaning &&
            its.isOnSameTile(mark);
      });
      if (isKnown) guesses[i] = guess.surely();
    }
    // A photo that is less sharp on one side makes two of a longer word nobody
    // knows. But `D1` and `D2` are as much alike.
    final inTeams = guesses.nonNulls.any(
      (guess) => guess.isSure && CaptureNames.isOfTeam(guess.word),
    );
    bool isWord(TableMark mark, CaptureGuess? guess) =>
        !inTeams && !(guess?.isSure ?? false) && mark.shape.aspect > 1.3;
    final places = <TableMark, int>{};
    final known = <TableSign>[];
    for (final (i, mark) in marks.indexed) {
      final guess = mark.isSmall ? guesses[i]?.unsure() : guesses[i];
      final same = known.indexWhere((other) {
        final its = other.guess;
        if (guess == null || its == null || its.meaning != guess.meaning) {
          return false;
        }
        if (guess.isSure && its.isSure) return true;
        // Letters may be as alike as D and O, longer words are not.
        return guess.word == its.word &&
            mark.shape.likeness(other.look.shape!) >
                (guess.word.length > 1 ? .9 : .99);
      });
      final twin = same >= 0 || !isWord(mark, guess)
          ? null
          : places.keys
                .where(
                  (other) =>
                      isWord(other, known[places[other]!].guess) &&
                      other.shape.likeness(mark.shape) > .965,
                )
                .firstOrNull;
      if (twin != null || same >= 0) {
        places[mark] = twin == null ? same : places[twin]!;
        continue;
      }
      places[mark] = known.length;
      known.add((
        look: MarkLook(
          kind: MarkKind.print,
          color: mark.cells.first.writing.ink,
          shape: mark.shape,
        ),
        guess: guess,
      ));
    }
    return (places, known);
  }

  /// Whether [cell] may as well have a mark that stands for something else.
  bool _isUnsure(TableCell cell) {
    final own = _guessOf(cell.mark);
    if (cell.isUnsure || cell.mark.isLarge && !(own?.isSure ?? false)) {
      return true;
    }
    return cell.rivals.any((rival) {
      if (_marks[rival] == _marks[cell.mark]) return false;
      final its = _guessOf(rival);
      if (own?.meaning != its?.meaning) return true;
      // The two are not known to be the same, so they have to look so.
      return rival.shape.likeness(cell.mark.shape) < .972;
    });
  }

  CaptureGuess? _guessOf(TableMark mark) => signs[_marks[mark]!].guess;

  // ---------- All rows ----------

  /// What is written on each day of [row] that is on the photo. Null for
  /// nothing.
  List<TableEntry?> entriesOf(WardRow row) => [
    for (final cell in row._cells)
      if (cell == null)
        null
      else
        (
          sign: _marks[cell.mark]!,
          distance: cell.distance,
          isUnsure: _isUnsure(cell),
        ),
  ];

  /// Where [day] of [row] is on the [picture].
  CaptureBox cellOf(WardRow row, int day) => CaptureBox(
    (namesWidth + (day - 1) * dayWidth).round(),
    row.box.top,
    (namesWidth + day * dayWidth).round(),
    row.box.bottom,
  );

  /// Nothing but what stands beside the days, to look for names in.
  CaptureImage get names =>
      picture.cut(CaptureBox(0, 0, namesWidth, picture.height));

  /// The days of [row] in short, to know it by.
  List<RowDay> previewOf(WardRow row) => [
    for (final cell in row._cells)
      (
        isWritten: cell != null,
        meaning: switch (cell) {
          final cell? when !_isUnsure(cell) => switch (_guessOf(cell.mark)) {
            final guess? when guess.isSure => guess.meaning,
            _ => null,
          },
          _ => null,
        },
      ),
  ];

  // ---------- One row ----------

  /// The month of [row], and a picture of it laid out in weeks. Nobody else's
  /// duties are on that.
  RowMonth monthOf(WardRow row) {
    final page = _Page(
      length: length,
      firstWeekday: _header.firstWeekday ?? months.first.weekday % 7,
      ground: picture.commonColor(row.box, step: 3).color,
    );
    final from = _header.firstColumn;
    final wide = row.box.height / _unit;
    FlatTable strip(int row, int unit) => _lattice.flatten(
      _photo,
      from: from,
      to: from + shown,
      top: row,
      bottom: row + 1,
      unit: unit,
    );
    page
      ..drawDates(strip(_header.row, _Page.dateUnit))
      ..drawDuties(strip(row.index, _Page.dutyUnit(wide)));

    // The marks of this row, the most common first.
    final daysOf = <int, List<int>>{};
    for (final (day, cell) in row._cells.indexed) {
      if (cell != null) (daysOf[_marks[cell.mark]!] ??= []).add(day + 1);
    }
    final used = sortedBy(daysOf.keys, (mark) => -daysOf[mark]!.length);
    bool isClear(int day) => !_isUnsure(row._cells[day - 1]!);
    return (
      reading: CaptureReading(
        area: page.area,
        length: length,
        months: months,
        isMonthWritten: isMonthWritten,
        days: [
          for (var day = 1; day <= length; day++)
            CaptureDay(
              CaptureCell(day, page.cellOf(day), baseline: 0),
              mark: switch (row._cells.elementAtOrNull(day - 1)) {
                final cell? => used.indexOf(_marks[cell.mark]!),
                null => null,
              },
              box: page.dutyOf(day),
              // Nobody knows about a day that is not on the photo.
              isUnsure:
                  day > shown || row._cells[day - 1] != null && !isClear(day),
            ),
        ],
        marks: [
          for (final mark in used)
            () {
              final days = daysOf[mark]!;
              // It is shown to ask what all of them stand for, so it is the
              // one that looks most like the others.
              final sample = sortedBy(
                days,
                (day) => row._cells[day - 1]!.distance + (isClear(day) ? 0 : 1),
              ).first;
              return CaptureMark(
                days: days,
                look: signs[mark].look,
                box: page.dutyOf(sample),
                sample: sample,
              );
            }(),
        ],
        guesses: [for (final mark in used) signs[mark].guess],
        ground: page.ground,
      ),
      picture: page.finish(),
    );
  }
}

/// A month laid out in weeks, with what a table says on each day.
class _Page {
  _Page({
    required this.length,
    required this.firstWeekday,
    required this.ground,
  }) : _weeks = ((firstWeekday + length) / 7).ceil() {
    _bytes = Uint8List(width * height * 4);
    for (var at = 0; at < _bytes.length; at += 4) {
      _bytes[at] = ground.red.round();
      _bytes[at + 1] = ground.green.round();
      _bytes[at + 2] = ground.blue.round();
      _bytes[at + 3] = 255;
    }
  }

  final int length;
  final int firstWeekday;
  final CaptureColor ground;
  final int _weeks;
  late final Uint8List _bytes;

  static const width = CaptureImage.captureWidth;
  static const _cellWidth = width ~/ 7;
  static const _dateHeight = 40;
  static const _dutyHeight = 96;
  static const _gap = 8;
  static const _cellHeight = _dateHeight + _dutyHeight + _gap * 2;

  int get height => _weeks * _cellHeight;

  /// How wide a column is drawn for its date, and for a duty in a row that is
  /// [high] for its width.
  static const dateUnit = 44;
  static int dutyUnit(double high) =>
      math.min(_cellWidth - _gap, _dutyHeight / high).floor();

  CaptureBox get area => CaptureBox(0, 0, width, height);

  CaptureBox cellOf(int day) {
    final place = firstWeekday + day - 1;
    final left = place % 7 * _cellWidth;
    final top = place ~/ 7 * _cellHeight;
    return CaptureBox(left, top, left + _cellWidth, top + _cellHeight);
  }

  CaptureBox dutyOf(int day) {
    final cell = cellOf(day);
    return CaptureBox(
      cell.left + _gap ~/ 2,
      cell.top + _dateHeight + _gap,
      cell.right - _gap ~/ 2,
      cell.bottom - _gap,
    );
  }

  void drawDates(FlatTable strip) {
    for (var day = 1; day < strip.columns.length; day++) {
      final cell = cellOf(day);
      _draw(
        strip,
        day,
        CaptureBox(
          cell.left,
          cell.top + _gap ~/ 2,
          cell.right,
          cell.top + _gap ~/ 2 + _dateHeight,
        ),
      );
    }
  }

  void drawDuties(FlatTable strip) {
    for (var day = 1; day < strip.columns.length; day++) {
      _draw(strip, day, dutyOf(day));
    }
  }

  /// Puts the cell of [day] in the middle of [box], without the lines around
  /// it.
  void _draw(FlatTable strip, int day, CaptureBox box) {
    final cell = strip.cell(day - 1, 0);
    const line = 2;
    final w = math.min(cell.width - line * 2, box.width);
    final h = math.min(cell.height - line * 2, box.height);
    final fromLeft = cell.left + (cell.width - w) ~/ 2;
    final fromTop = cell.top + (cell.height - h) ~/ 2;
    final left = box.left + (box.width - w) ~/ 2;
    final top = box.top + (box.height - h) ~/ 2;
    for (var y = 0; y < h; y++) {
      final from = ((fromTop + y) * strip.image.width + fromLeft) * 4;
      final to = ((top + y) * width + left) * 4;
      _bytes.setRange(to, to + w * 4, strip.image.bytes, from);
    }
  }

  CaptureImage finish() => CaptureImage(_bytes, width: width, height: height);
}
