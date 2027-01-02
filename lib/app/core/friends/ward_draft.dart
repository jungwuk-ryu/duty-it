import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_months.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/friends/ward.dart';

/// A day in somebody's row: the rows are counted from 0, the days from 1.
typedef RosterCell = ({int row, int day});

/// Why nobody could tell yet what is in a cell.
enum CellDoubt {
  /// It may as well be another sign.
  unclear,

  /// Its sign is nowhere else, and nobody knows it.
  unknown,

  /// Nothing is written there, though the row is full otherwise.
  bare,
}

/// A sign of the roster, and a cell to show it by.
class WardSign extends SeenSign {
  WardSign._(this._draft, TableSign sign)
    : super(DrawnSign(sign.look), guess: sign.guess);

  final WardDraft _draft;

  @override
  void settle(SignAnswer answer) {
    super.settle(answer);
    _draft._bare = null;
  }

  /// The one that looks most like all the others.
  RosterCell get sample => _sample!;
  RosterCell? _sample;
}

/// The roster of a whole ward as it was read from a photo, before anybody else
/// sees it: whose the rows are, what the signs stand for, and what was put
/// right by hand.
class WardDraft {
  WardDraft(
    this.table, {
    required TableNames read,
    required KnownSigns known,
    required Iterable<DutyType> types,
    required DateTime asked,
    required DateTime today,
  }) : months = [
         for (final month in table.months)
           if (isInReach(month, today)) month,
       ],
       isTooFar = !(table.isMonthWritten ? table.months.take(1) : table.months)
           .any((month) => isInReach(month, today)),
       wereNamesRead = read.column != null,
       _column = read.column,
       _off = dayOffAmong(types) {
    for (final (row, name) in read.names.indexed) {
      _names[row] = name?.name ?? '';
      if (name != null && !name.isSure) _doubtful.add(row);
    }
    _count();
    known.explain(_signs, usable: {for (final type in types) type.id});
    month = switch (months) {
      // It must not be taken for one that begins on the same day.
      _ when isTooFar => null,
      // What is written there counts, whatever was asked for.
      _ when table.isMonthWritten => months.first,
      _ when months.contains(asked) => asked,
      [final only] => only,
      _ => null,
    };
  }

  final WardTable table;

  // ---------- The month ----------

  /// The months it may be, the likeliest first.
  final List<DateTime> months;

  /// Whether it is one that rosters are not kept of any more, or not yet.
  final bool isTooFar;

  /// The one it is. Null as long as nobody knows.
  DateTime? month;

  /// How far from this month a ward keeps rosters, by months.
  static const reach = 12;

  /// Whether a ward keeps the roster of [month], as of [today].
  static bool isInReach(DateTime month, DateTime today) =>
      ((month.year - today.year) * 12 + month.month - today.month).abs() <=
      reach;

  // ---------- Whose the rows are ----------

  /// Whether the phone could read any names.
  final bool wereNamesRead;
  final ({int left, int right})? _column;

  /// Where the name of [row] is written on the table's picture. Without a name
  /// that was read it is somewhere in all that stands beside the days.
  CaptureBox nameBoxOf(int row) {
    final CaptureBox(:top, :bottom, :height) = table.rows[row].box;
    final (:left, :right) = _column ?? (left: 0, right: table.namesWidth);
    // Without any on the photo somebody is known by their first duties.
    if (right == 0) {
      final wide = (table.dayWidth * _knownBy).round();
      return CaptureBox(0, top, math.min(table.picture.width, wide), bottom);
    }
    final margin = height ~/ 4;
    return CaptureBox(
      math.max(0, left - margin),
      top,
      math.min(table.namesWidth, right + margin),
      bottom,
    );
  }

  static const _knownBy = 4;

  late final _names = List.filled(table.rows.length, '');
  final _doubtful = <int>{};

  /// How the person in [row] is called. Empty for a row that is left out, as
  /// that of the sums.
  String nameOf(int row) => _names[row];

  /// Whether that was hard to read, and nobody has looked at it since.
  bool isDoubtful(int row) => _doubtful.contains(row);

  void rename(int row, String name) {
    final next = name.trim();
    final isOther = next.isEmpty != _names[row].isEmpty;
    _names[row] = next;
    if (isOther) _count();
  }

  /// Somebody has seen what is written there.
  void confirm(int row) => _doubtful.remove(row);

  /// The rows of somebody.
  List<int> get people => [
    for (final (row, name) in _names.indexed)
      if (name.isNotEmpty) row,
  ];

  /// Whether another row has the same name, which would mix the two up.
  bool isDouble(int row) =>
      _names[row].isNotEmpty &&
      _names.where((name) => areSame(name, _names[row])).length > 1;

  bool get areNamesClear => !people.any(isDouble);

  bool has(String name) => _names.any((own) => areSame(own, name));

  /// Whether a ward takes the two for the same person.
  static bool areSame(String one, String other) => _plain(one) == _plain(other);

  static String _plain(String name) =>
      name.replaceAll(RegExp(r'\s'), '').toUpperCase();

  // ---------- What the signs stand for ----------

  late final _signs = [for (final sign in table.signs) WardSign._(this, sign)];

  /// Those somebody has, the most common first.
  late List<WardSign> signs;

  /// Counts the signs again once a row became somebody's, or nobody's.
  void _count() {
    final nearest = <WardSign, double>{};
    for (final sign in _signs) {
      sign.count = 0;
    }
    for (final row in people) {
      for (final MapEntry(key: day, value: entry) in _entries[row].entries) {
        final sign = _signs[entry.sign]..count += 1;
        final distance = entry.distance + (entry.isUnsure ? 1 : 0);
        if (nearest[sign] case final least? when distance >= least) continue;
        nearest[sign] = distance;
        sign._sample = (row: row, day: day);
      }
    }
    signs = [...nearest.keys]..sort((a, b) => b.count.compareTo(a.count));
  }

  /// The signs somebody has to explain.
  List<WardSign> get questions => [
    for (final sign in signs)
      if (sign.isAsked) sign,
  ];

  /// Those that explained themselves.
  List<WardSign> get recognized => [
    for (final sign in signs)
      if (!sign.isAsked && sign.answer != null) sign,
  ];

  bool get isAnswered => questions.every((sign) => sign.answer != null);

  /// What was learned about the signs, to be kept for the next time.
  Iterable<(DutySign, SignAnswer)> get lessons sync* {
    for (final sign in signs) {
      if (sign.answer case final answer?) {
        yield (sign.sign, answer);
      } else if (_corrections[sign.sample] case final id?) {
        // One in a single cell was explained by setting that.
        yield (sign.sign, SignAnswer.duty(id));
      }
    }
  }

  // ---------- The days ----------

  /// How many the month has. A photo that does not show its end may be of a
  /// longer one as well.
  int get length => switch (month) {
    final month? => daysOf(month),
    null => table.length,
  };

  /// The days beyond the edge of the photo.
  List<int> get hiddenDays {
    final shown = table.days;
    return [
      for (var day = 1; day <= length; day++)
        if (!shown.contains(day)) day,
    ];
  }

  /// Whether the photo shows what is in [cell].
  bool isShown(RosterCell cell) => table.shows(table.rows[cell.row], cell.day);

  /// How many cells the edge of the photo cuts off besides the [hiddenDays]. It
  /// does so where the photo was taken at an angle.
  int get cutCells => [
    for (final row in people)
      for (final day in table.days)
        if (!isShown((row: row, day: day))) day,
  ].length;

  /// What is written on each day of a row. There is none for an empty one.
  late final _entries = <Map<int, TableEntry>>[
    for (final row in table.rows)
      {
        for (final (index, entry) in table.entriesOf(row).indexed)
          table.firstDay + index: ?entry,
      },
  ];

  /// What cells were set to by hand. Null is one left empty.
  final _corrections = <RosterCell, String?>{};

  /// The duty days off get.
  final String? _off;

  TableEntry? _entryAt(RosterCell cell) => _entries[cell.row][cell.day];

  WardSign? signAt(RosterCell cell) => switch (_entryAt(cell)) {
    final entry? => _signs[entry.sign],
    null => null,
  };

  bool isCorrected(RosterCell cell) => _corrections.containsKey(cell);

  void correct(RosterCell cell, String? typeId) => _corrections[cell] = typeId;

  /// The duty [cell] gets. None where it is empty, and where nobody could tell
  /// what is in it.
  String? dutyAt(RosterCell cell) {
    if (isCorrected(cell)) return _corrections[cell];
    if (_entryAt(cell)?.isUnsure ?? false) return null;
    if (!_isBare(cell)) return signAt(cell)?.typeId;
    return fillsRest ? _off : null;
  }

  /// What the sign in [cell] stands for, however hard it was to read.
  String? guessAt(RosterCell cell) => signAt(cell)?.typeId;

  /// Whether nothing in [cell] stands for a duty.
  bool _isBare(RosterCell cell) {
    if (!isShown(cell)) return false;
    final sign = signAt(cell);
    return sign == null || sign.answer == const SignAnswer.none();
  }

  int _bareIn(int row) => (_bare ??= [
    for (var row = 0; row < table.rows.length; row++)
      [
        for (final day in table.days)
          if (_isBare((row: row, day: day))) day,
      ].length,
  ])[row];

  /// How many bare cells each row has, until a sign gets to stand for something
  /// else.
  List<int>? _bare;

  static const _few = 4;

  bool _isNearlyFull(int row) {
    final bare = _bareIn(row);
    return bare <= _few && bare <= table.shown * .4;
  }

  /// How many cells have no duty.
  int get bareCells => people.fold(0, (sum, row) => sum + _bareIn(row));

  /// Whether cells without a duty become days off. Some wards leave those
  /// empty; it shows where many are and no sign stands for a day off.
  bool get fillsRest =>
      canFillRest &&
      (_fillsRest ??
          (isAnswered && signs.every((sign) => sign.typeId != _off)));
  bool? _fillsRest;

  /// Whether that is worth asking: a day or two in a row are looked at one by
  /// one.
  bool get canFillRest =>
      _off != null && people.any((row) => !_isNearlyFull(row));

  void fillRest({required bool fills}) => _fillsRest = fills;

  /// Why somebody should look at [cell]. Null for one that is clear.
  CellDoubt? doubtAt(RosterCell cell) {
    if (isCorrected(cell) || !isShown(cell)) return null;
    if (_entryAt(cell)?.isUnsure ?? false) return CellDoubt.unclear;
    if (_isBare(cell)) {
      return !fillsRest && _isNearlyFull(cell.row) ? CellDoubt.bare : null;
    }
    return signAt(cell)!.answer == null ? CellDoubt.unknown : null;
  }

  /// The cells somebody should look at, one person after the other.
  List<RosterCell> get open => [
    for (final row in people)
      for (final day in table.days)
        if (doubtAt((row: row, day: day)) != null) (row: row, day: day),
  ];

  // ---------- For the ward ----------

  /// All of it, written with [types]. What nobody could tell stays empty.
  WardSheet toSheet(Map<String, DutyType> types) {
    final used = <String>{};
    String? dutyOf(int row, int day) {
      final id = dutyAt((row: row, day: day));
      // It may have been deleted since.
      if (id == null || !types.containsKey(id)) return null;
      used.add(id);
      return id;
    }

    final rows = [
      for (final row in people)
        (
          name: nameOf(row),
          duties: [for (var day = 1; day <= length; day++) dutyOf(row, day)],
        ),
    ];
    return WardSheet(
      month: month!,
      types: [for (final id in used) types[id]!],
      rows: rows,
    );
  }
}
