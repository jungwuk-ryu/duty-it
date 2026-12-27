import 'dart:math' as math;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/services/search_filter/event_list_scope.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';

/// A condition that can be the one that leaves nothing.
enum EventFilterPart {
  dates,
  types,
  recruitment,
  host;

  SearchFilter liftedFrom(SearchFilter filter) => switch (this) {
    dates => filter.copyWith(eventDateFrom: null, eventDateTo: null),
    types => filter.copyWith(typeCodes: const {}),
    recruitment => filter.copyWith(
      recruitment: RecruitmentFilter.all,
      recruitmentDateFrom: null,
      recruitmentDateTo: null,
    ),
    host => filter.copyWith(host: null),
  };
}

/// How many events a filter leaves in a list.
class EventFilterCount {
  const EventFilterCount({
    this.current = 0,
    this.ended = 0,
    this.isAtLeast = false,
    this.wayOut,
  });

  /// Those that have not ended, which a list has first.
  final int current;

  /// Where there are none of those: the ones that ended, if the list goes on
  /// with them.
  final int ended;

  /// There are more, not counted.
  final bool isAtLeast;

  /// Where none are left that have not ended: the one condition without which
  /// there would be the most.
  final ({EventFilterPart part, EventFilterCount count})? wayOut;

  int get total => current + ended;
}

/// Counts the events a filter leaves in the list it was opened from, by the
/// same requests the list makes, since the server gives no count.
class EventFilterCounter {
  EventFilterCounter(this.list);

  final EventListScope list;

  /// So many are plenty to look through, and it stops there.
  static const int plenty = 100;

  /// Where a page has less than was asked for, for those that closed today.
  static const int _mostPages = 5;

  /// Lets a few quick picks pass as one before asking the server.
  static const Duration _settling = Duration(milliseconds: 300);

  final _known = <(SearchFilter, EventTypeQuery), EventFilterCount>{};

  /// Null when nobody can tell, or once [isCurrent] says it no longer
  /// matters.
  Future<EventFilterCount?> count(
    SearchFilter filter, {
    required bool Function() isCurrent,
  }) async {
    final asked = (filter, list.typesOf(filter));
    if (_known[asked] case final count?) return count;
    await Future<void>.delayed(_settling);
    if (!isCurrent()) return null;
    var count = await _countOf(filter, isCurrent);
    if (count == null) return null;
    if (count.current == 0) {
      final (ended, wayOut) = await (
        filter.includeFinished
            ? _countOf(filter, isCurrent, hasEnded: true)
            : Future.value(count),
        _wayOutOf(filter, isCurrent),
      ).wait;
      if (ended == null || !isCurrent()) return null;
      count = EventFilterCount(
        ended: ended.ended,
        isAtLeast: ended.isAtLeast,
        wayOut: wayOut,
      );
    }
    return _known[asked] = count;
  }

  Future<EventFilterCount?> _countOf(
    SearchFilter filter,
    bool Function() isCurrent, {
    bool hasEnded = false,
  }) async {
    final found = <int>{};
    final cursors = <String?>{null};
    while (true) {
      final RequestResult<EventsResponse> result;
      try {
        result = await list.load(
          filter,
          hasEnded: hasEnded,
          cursor: cursors.last,
          size: plenty,
        );
      } catch (_) {
        // The list shows what went wrong. Here only the number is missing.
        return null;
      }
      if (result is! RequestSuccess<EventsResponse> || !isCurrent()) {
        return null;
      }
      final EventsResponse(:events, :pageInfo) = result.data;
      found.addAll([for (final event in events) event.id]);
      final isDone =
          !pageInfo.hasNext ||
          found.length >= plenty ||
          cursors.length == _mostPages ||
          !cursors.add(pageInfo.nextCursor);
      if (!isDone) continue;
      final number = math.min(found.length, plenty);
      final isAtLeast = pageInfo.hasNext || found.length > plenty;
      if (number == 0 && isAtLeast) return null;
      return EventFilterCount(
        current: hasEnded ? 0 : number,
        ended: hasEnded ? number : 0,
        isAtLeast: isAtLeast,
      );
    }
  }

  Future<({EventFilterPart part, EventFilterCount count})?> _wayOutOf(
    SearchFilter filter,
    bool Function() isCurrent,
  ) async {
    final eased = [
      for (final part in EventFilterPart.values)
        if (part.liftedFrom(filter) case final eased when eased != filter)
          (part: part, filter: eased),
    ];
    final counts = await Future.wait([
      for (final way in eased) _countOf(way.filter, isCurrent),
    ]);
    ({EventFilterPart part, EventFilterCount count})? best;
    for (final (index, count) in counts.indexed) {
      if (count != null && count.current > (best?.count.current ?? 0)) {
        best = (part: eased[index].part, count: count);
      }
    }
    return best;
  }
}
