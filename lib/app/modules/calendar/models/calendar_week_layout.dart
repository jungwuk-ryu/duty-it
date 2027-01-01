import 'dart:math' as math;

import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';

/// A mark in the month: one entry, or the job postings of one kind on one day
/// counted together, since a day can have dozens.
class CalendarChip {
  CalendarChip({
    required this.type,
    required this.label,
    required this.firstDay,
    required this.lastDay,
    required this.time,
    this.count = 1,
    this.isOwn = false,
  });

  final CalendarEntryType type;
  final String label;
  final DateTime firstDay;
  final DateTime lastDay;

  /// When it starts, which orders marks of one kind.
  final DateTime time;

  /// How many entries it stands for.
  final int count;

  /// Whether the person bookmarked it or has it for themself, rather than
  /// finding it among everything there is.
  final bool isOwn;

  int get dayCount => lastDay.difference(firstDay).inDays + 1;

  /// The month's marks for [entries]. A single posting goes by its company,
  /// which is shorter and better known than its title; several are counted
  /// as deadlines or as new postings. What follows from an application goes by
  /// what it is, and by the place as well where it runs over several days.
  /// A bookmarked posting is not counted among the others.
  static List<CalendarChip> forEntries(Iterable<CalendarEntry> entries) {
    final chips = <CalendarChip>[];
    final jobs = <(DateTime, CalendarEntryType, bool), List<CalendarEntry>>{};
    for (final entry in entries) {
      final isOwn = entry.type.isOwn || entry.isBookmarked;
      if (entry.type.isJob) {
        jobs
            .putIfAbsent((entry.startDay, entry.type, isOwn), () => [])
            .add(entry);
        continue;
      }
      chips.add(
        CalendarChip(
          type: entry.type,
          label: switch (entry.application) {
            (:final step, :final place, posting: _) => [
              step?.shortLabel ?? '마감',
              if (entry.dayCount > 1 && place.isNotEmpty) place,
            ].join(' '),
            null => entry.title,
          },
          firstDay: entry.startDay,
          lastDay: entry.lastDrawnDay,
          time: entry.startDate,
          isOwn: isOwn,
        ),
      );
    }
    for (final MapEntry(key: (day, type, isOwn), value: postings)
        in jobs.entries) {
      final company = postings.first.job?.companyName ?? '';
      chips.add(
        CalendarChip(
          type: type,
          label: postings.length > 1
              ? '${type == CalendarEntryType.jobDeadline ? '마감' : '신규'} '
                    '${postings.length}'
              : (company.isEmpty ? postings.first.title : company),
          firstDay: day,
          lastDay: day,
          time: postings.first.startDate,
          count: postings.length,
          isOwn: isOwn,
        ),
      );
    }
    return chips;
  }
}

/// A run in one row of a week: a mark over some of its days, or the count of
/// marks a day has no room for.
class CalendarSegment {
  const CalendarSegment.chip(
    CalendarChip this.chip, {
    required this.first,
    required this.last,
    required this.startsHere,
    required this.endsHere,
  }) : more = 0;

  const CalendarSegment.more(int column, this.more)
    : chip = null,
      first = column,
      last = column,
      startsHere = true,
      endsHere = true;

  final CalendarChip? chip;

  /// The columns it covers, from Sunday at 0.
  final int first;
  final int last;

  /// Whether the mark begins or ends within it, rather than going on into the
  /// days before or after.
  final bool startsHere;
  final bool endsHere;

  /// How many marks the day has beyond those shown.
  final int more;
}

/// Lays the [chips] of the week from [weekStart] into [rows] rows. The
/// person's own go first, then longer runs so that they stay on one row, then
/// the kinds that matter most: deadlines, then events. Only the columns from
/// [firstColumn] to [lastColumn], the days of the month, get marks. Where a day
/// has more than fits, the last row shows how many more marks instead: postings
/// counted together are one mark, as they would be drawn.
List<List<CalendarSegment>> layOutCalendarWeek(
  Iterable<CalendarChip> chips, {
  required DateTime weekStart,
  required int rows,
  int firstColumn = 0,
  int lastColumn = 6,
}) {
  if (rows <= 0) return const [];
  int columnOf(DateTime day) => day.difference(weekStart).inDays;

  final grid = List.generate(rows, (_) => List<CalendarChip?>.filled(7, null));
  final hidden = List.filled(7, 0);
  final ordered = [
    for (final chip in chips)
      if (columnOf(chip.lastDay) >= firstColumn &&
          columnOf(chip.firstDay) <= lastColumn)
        chip,
  ];
  ordered.sort((a, b) {
    if (a.isOwn != b.isOwn) return a.isOwn ? -1 : 1;
    final byLength = b.dayCount.compareTo(a.dayCount);
    if (byLength != 0) return byLength;
    final byType = a.type.index.compareTo(b.type.index);
    if (byType != 0) return byType;
    return a.time.compareTo(b.time);
  });
  for (final chip in ordered) {
    final first = math.max(firstColumn, columnOf(chip.firstDay));
    final last = math.min(lastColumn, columnOf(chip.lastDay));
    if (first > last) continue;
    final row = grid.indexWhere(
      (cells) => cells.sublist(first, last + 1).every((cell) => cell == null),
    );
    if (row < 0) {
      for (var column = first; column <= last; column++) {
        hidden[column]++;
      }
      continue;
    }
    for (var column = first; column <= last; column++) {
      grid[row][column] = chip;
    }
  }

  final more = List.filled(7, 0);
  final lastRow = grid[rows - 1];
  for (var column = 0; column < 7; column++) {
    if (hidden[column] == 0) continue;
    more[column] = hidden[column] + (lastRow[column] == null ? 0 : 1);
    lastRow[column] = null;
  }

  List<CalendarSegment> segments(List<CalendarChip?> cells, bool last) {
    final result = <CalendarSegment>[];
    var column = 0;
    while (column < 7) {
      if (last && more[column] > 0) {
        result.add(CalendarSegment.more(column, more[column]));
        column++;
        continue;
      }
      final chip = cells[column];
      if (chip == null) {
        column++;
        continue;
      }
      var end = column;
      while (end < 6 && identical(cells[end + 1], chip)) {
        end++;
      }
      result.add(
        CalendarSegment.chip(
          chip,
          first: column,
          last: end,
          startsHere: columnOf(chip.firstDay) == column,
          endsHere: columnOf(chip.lastDay) == end,
        ),
      );
      column = end + 1;
    }
    return result;
  }

  return [
    for (var row = 0; row < rows; row++) segments(grid[row], row == rows - 1),
  ];
}

/// The same for a week of [month], whose neighbours' days get no marks.
List<List<CalendarSegment>> layOutWeekOf(
  DateTime month,
  Iterable<CalendarChip> chips, {
  required DateTime weekStart,
  required int rows,
}) {
  bool isIn(int column) {
    final day = weekStart.add(Duration(days: column));
    return day.year == month.year && day.month == month.month;
  }

  final columns = [
    for (var column = 0; column < 7; column++)
      if (isIn(column)) column,
  ];
  if (columns.isEmpty) return const [];
  return layOutCalendarWeek(
    chips,
    weekStart: weekStart,
    rows: rows,
    firstColumn: columns.first,
    lastColumn: columns.last,
  );
}
