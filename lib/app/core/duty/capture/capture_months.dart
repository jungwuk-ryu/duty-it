import 'dart:math' as math;

import 'package:duty_it/app/core/duty/capture/capture_shape.dart';
import 'package:duty_it/app/core/duty/capture/capture_title.dart';

/// The months a picture may show, the likeliest first: those that [fit], by
/// what the picture's [title] says of them and how far they are from [now].
///
/// [usual] is the month people mostly bring in, counted from this one: rosters
/// come out before a month begins, and what is in another calendar is of
/// months that are over.
///
/// [fit] is null for a month that lies on another day of the week or is not as
/// long, 0 for one that lies as it should, and less where that is not certain.
/// It is told whether the picture names that month.
List<DateTime> likelyMonths(
  CaptureTitle title, {
  required DateTime now,
  required double usual,
  required double? Function(DateTime first, {required bool isNamed}) fit,
}) {
  final CaptureTitle(:year, :month, :likeness) = title;
  final current = now.year * 12 + now.month - 1;
  final scores = <DateTime, double>{};
  final earliest = current - 60;
  final named = year == null || month == null ? null : year * 12 + month - 1;
  for (final index in [
    for (var index = current + 12; index >= earliest; index--) index,
    // Whoever has an older one has it with its name on it.
    if (named != null && named < earliest) named,
  ]) {
    final first = DateTime.utc(index ~/ 12, index % 12 + 1);
    final isNamed = first.year == year && title.names(first.month);
    if (index > current + 6 && !isNamed) continue;
    final own = fit(first, isNamed: isNamed);
    if (own == null) continue;
    final away = (index - current - usual).abs();
    // However long ago it was, its own name counts for more.
    var score = own - (isNamed ? math.min(away, 24) : away) * .12;
    if (index > current + 2) score -= 1.5;
    if (year != null) score += year == first.year ? 6 : -2;
    if (month != null) score += month == first.month ? 5 : -1.5;
    if (likeness != null) score += 20 * likeness[first.month - 1] - 10;
    scores[first] = math.max(scores[first] ?? -100, score);
  }
  return sortedBy(scores.keys, (first) => -scores[first]!);
}

/// How many days the month has that begins on [first].
int daysOf(DateTime first) => DateTime.utc(first.year, first.month + 1, 0).day;
