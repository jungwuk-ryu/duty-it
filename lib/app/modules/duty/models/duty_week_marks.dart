import 'dart:math' as math;

import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';

/// A name written under the duties of a week: one entry over its days.
typedef DutyWeekMark = ({
  CalendarChip chip,

  /// The columns it covers, from Sunday at 0.
  int first,
  int last,

  /// Whether it goes on from the week before, or into the one after.
  bool fromBefore,
  bool goesOn,
});

/// The names a week has room for under its duties, and how many it leaves out.
class DutyWeekMarks {
  const DutyWeekMarks._(this.rows, this.hidden);

  /// Lays the [chips] of the week from [weekStart] into [rows] lines: first
  /// what the person wrote down themself, then what they bookmarked, and of
  /// each the longest, so that they stay on one line. Whatever finds no room is
  /// counted on its day: the name that fits stays readable, with the count after
  /// it.
  factory DutyWeekMarks.of(
    Iterable<CalendarChip> chips, {
    required DateTime weekStart,
    required int rows,
    int firstColumn = 0,
    int lastColumn = 6,
  }) {
    int columnOf(DateTime day) => day.difference(weekStart).inDays;
    final grid = List.generate(
      rows,
      (_) => List<CalendarChip?>.filled(7, null),
    );
    final hidden = List.filled(7, 0);
    final ordered = [
      for (final chip in chips)
        if (columnOf(chip.lastDay) >= firstColumn &&
            columnOf(chip.firstDay) <= lastColumn)
          chip,
    ]..sort(byWeight);
    for (final chip in ordered) {
      final first = math.max(firstColumn, columnOf(chip.firstDay));
      final last = math.min(lastColumn, columnOf(chip.lastDay));
      if (first > last) continue;
      final row = grid.indexWhere(
        (cells) => cells.sublist(first, last + 1).every((cell) => cell == null),
      );
      for (var column = first; column <= last; column++) {
        if (row < 0) {
          hidden[column] += chip.count;
        } else {
          grid[row][column] = chip;
        }
      }
    }
    return DutyWeekMarks._([
      for (final cells in grid)
        [
          for (var column = 0; column < 7; column++)
            if (cells[column] case final chip?
                when column == 0 || !identical(cells[column - 1], chip))
              (
                chip: chip,
                first: column,
                last: _lastOf(cells, column),
                fromBefore: columnOf(chip.firstDay) < column,
                goesOn: columnOf(chip.lastDay) > _lastOf(cells, column),
              ),
        ],
    ], hidden);
  }

  static int _lastOf(List<CalendarChip?> cells, int column) {
    var last = column;
    while (last < 6 && identical(cells[last + 1], cells[column])) {
      last++;
    }
    return last;
  }

  /// The order in which names get their room.
  static int byWeight(CalendarChip a, CalendarChip b) {
    final byOwner = _rank(a.type).compareTo(_rank(b.type));
    if (byOwner != 0) return byOwner;
    if (a.isOwn != b.isOwn) return a.isOwn ? -1 : 1;
    final byLength = b.dayCount.compareTo(a.dayCount);
    if (byLength != 0) return byLength;
    final byType = a.type.index.compareTo(b.type.index);
    if (byType != 0) return byType;
    final byTime = a.time.compareTo(b.time);
    return byTime != 0 ? byTime : a.label.compareTo(b.label);
  }

  static int _rank(CalendarEntryType type) => switch (type) {
    CalendarEntryType.firstDay || CalendarEntryType.application => 0,
    CalendarEntryType.device => 1,
    _ => 2,
  };

  /// The names of each line, from left to right.
  final List<List<DutyWeekMark>> rows;

  /// How many entries of each day found no room.
  final List<int> hidden;

  /// How many lines down the days from [first] to [last] have names.
  int linesOver(int first, int last) =>
      1 +
      rows.lastIndexWhere(
        (marks) =>
            marks.any((mark) => mark.first <= last && mark.last >= first),
      );
}

/// What may stand for [text] where that is too long, the best first. The word
/// that matters comes last in Korean, so words leave from the front (대학 동기
/// 송년회 → 송년회), once what ends many titles without saying anything is gone
/// (3기 신입회원 모집 → 신입회원), and the year, which the calendar tells. The
/// last of them is one word.
Iterable<String> shorterNames(String text) sync* {
  final whole = text.trim();
  yield whole;
  // Brackets and what follows a dash say where or when.
  final name = whole
      .replaceAll(_brackets, ' ')
      .split(_dash)
      .firstWhere((part) => part.trim().isNotEmpty, orElse: () => whole)
      .trim();
  final words = name.split(RegExp(r'\s+'));
  while (words.length > 1 && _filler.hasMatch(words.last)) {
    words.removeLast();
  }
  while (words.length > 1 && _year.hasMatch(words.first)) {
    words.removeAt(0);
  }
  bool saysEnough(String rest) => rest.runes.length > 1;
  for (var i = 0; i < words.length; i++) {
    final rest = words.sublist(i).join(' ');
    if (saysEnough(rest)) yield rest;
  }
  for (var i = words.length - 1; i > 0; i--) {
    final rest = words.sublist(0, i).join(' ');
    if (saysEnough(rest) && !_filler.hasMatch(rest)) yield rest;
  }
  yield words.last;
}

/// Makes [text] fit where [fits] says how much does: the first of its
/// [shorterNames] that does stands for it, or as much as there is room for of
/// the last one.
String shortenToFit(String text, bool Function(String text) fits) {
  var last = '';
  for (final name in shorterNames(text)) {
    if (fits(name)) return name;
    last = name;
  }
  final letters = last.runes.toList();
  while (letters.length > 1 && !fits(String.fromCharCodes(letters))) {
    letters.removeLast();
  }
  return String.fromCharCodes(letters);
}

final _brackets = RegExp(r'[\[(<【][^\])>】]*[\])>】]');
final _dash = RegExp(r'\s[-–—|/:]\s');

/// Says nothing on its own: 모집공고, 참가 신청, 2026, 제3회.
final _filler = RegExp(
  r'^(제?\d+\S{0,2}|(모집|참가자?|신청|접수|개최|채용|선발|추가|마지막|공고|공지|안내|알림|일정)+)$',
);

final _year = RegExp(r'^20\d\d(년도?|학년도)?$');
