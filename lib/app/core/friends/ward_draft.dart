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
  WardSign._(TableSign sign) : super(DrawnSign(sign.look), guess: sign.guess);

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
       _off = dayOffAmong(types),
       _signs = [for (final sign in table.signs) WardSign._(sign)] {
    for (final (row, name) in read.names.indexed) {
      _names[row] = name?.name ?? '';
      if (name != null && !name.isSure) _doubtful.add(row);
    }
    _count();
    known.explain(_signs, usable: {for (final type in types) type.id});
    month = switch (months) {
      // What is written there counts, whatever was asked for.
      _ when table.isMonthWritten => months.firstOrNull,
      _ when months.contains(asked) => asked,
      [final only] => only,
      _ => null,
    };
  }

  final WardTable table;

  // ---------- The month ----------

  /// The months it may be, the likeliest first. Empty where it is one that
  /// rosters are not kept of any more, or not yet.
  final List<DateTime> months;

  /// The one it is. Null as long as nobody knows.
  DateTime? month;

  static const _reach = 12;

  /// Whether a ward keeps the roster of [month], as of [today].
  static bool isInReach(DateTime month, DateTime today) =>
      ((month.year - today.year) * 12 + month.month - today.month).abs() <=
      _reach;

  // ---------- Whose the rows are ----------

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
      _names.where((name) => _isSame(name, _names[row])).length > 1;

  bool get areNamesClear => !people.any(isDouble);

  bool has(String name) => _names.any((own) => _isSame(own, name));

  static bool _isSame(String one, String other) => _plain(one) == _plain(other);

  static String _plain(String name) =>
      name.replaceAll(RegExp(r'\s'), '').toUpperCase();

  // ---------- What the signs stand for ----------

  final List<WardSign> _signs;

  /// Those somebody has, the most common first.
  late List<WardSign> signs;

  /// Counts the signs again once a row became somebody's, or nobody's.
  void _count() {
    final nearest = <WardSign, double>{};
    for (final sign in _signs) {
      sign.count = 0;
    }
    for (final row in people) {
      for (final (index, entry) in _entries[row].indexed) {
        if (entry == null) continue;
        final sign = _signs[entry.sign]..count += 1;
        final distance = entry.distance + (entry.isUnsure ? 1 : 0);
        if (nearest[sign] case final least? when distance >= least) continue;
        nearest[sign] = distance;
        sign._sample = (row: row, day: index + 1);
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

  int get length => table.length;

  /// The days beyond the edge of the photo.
  List<int> get hiddenDays => [
    for (var day = table.shown + 1; day <= length; day++) day,
  ];

  late final _entries = [for (final row in table.rows) table.entriesOf(row)];

  /// What cells were set to by hand. Null is one left empty.
  final _corrections = <RosterCell, String?>{};

  /// The duty days off get.
  final String? _off;

  TableEntry? _entryAt(RosterCell cell) =>
      _entries[cell.row].elementAtOrNull(cell.day - 1);

  WardSign? signAt(RosterCell cell) => switch (_entryAt(cell)) {
    final entry? => _signs[entry.sign],
    null => null,
  };

  bool isCorrected(RosterCell cell) => _corrections.containsKey(cell);

  void correct(RosterCell cell, String? typeId) => _corrections[cell] = typeId;

  /// The duty [cell] gets. Null for none, and for one that is not [open] to
  /// doubt no longer.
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
    if (cell.day > table.shown) return false;
    final sign = signAt(cell);
    return sign == null || sign.answer == const SignAnswer.none();
  }

  int _bareIn(int row) {
    var bare = 0;
    for (var day = 1; day <= table.shown; day++) {
      if (_isBare((row: row, day: day))) bare++;
    }
    return bare;
  }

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
    if (isCorrected(cell) || cell.day > table.shown) return null;
    if (_entryAt(cell)?.isUnsure ?? false) return CellDoubt.unclear;
    if (_isBare(cell)) {
      return !fillsRest && _isNearlyFull(cell.row) ? CellDoubt.bare : null;
    }
    return signAt(cell)!.answer == null ? CellDoubt.unknown : null;
  }

  /// The cells somebody should look at, one person after the other.
  List<RosterCell> get open => [
    for (final row in people)
      for (var day = 1; day <= table.shown; day++)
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
