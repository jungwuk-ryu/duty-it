import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';

/// A seminar on a Sunday in January, with times as the server writes them.
Event event(
  int id, {
  String? title,
  Host host = const Host(id: 1, name: '별빛학회'),
  String type = 'SEMINAR',
  String? start = '2027-01-10T10:00:00',
  String? end,
  String? opens,
  String? closes,
  bool isBookmarked = false,
}) => Event(
  id: id,
  title: title ?? '행사 $id',
  host: host,
  eventTypeCode: type,
  startAt: parseEventTimestamp(start),
  endAt: parseEventTimestamp(end),
  recruitmentStartAt: parseEventTimestamp(opens),
  recruitmentEndAt: parseEventTimestamp(closes),
  isBookmarked: isBookmarked,
);

typedef EventCall = ({
  bool hasEnded,
  bool isBookmarks,
  String? cursor,
  String field,
  List<String> types,
});

/// Gives the [events] that the server would, by the days it compares.
class FakeEventServer extends ApiClient {
  FakeEventServer([this.events = const []])
    : super(currentFirebaseUser: () => null);

  List<Event> events;

  /// Noon in Korea, on a Monday.
  DateTime now = DateTime.utc(2026, 12, 28, 3);

  /// Fewer at a time than asked for, for a test of its pages.
  int? pageSize;

  /// How many of a page come again on the next one, as events of the same
  /// moment do.
  int repeated = 0;

  /// Whether it answers a call.
  bool Function(EventCall call) isUp = (_) => true;

  /// Holds back every answer until it completes.
  Completer<void>? held;
  final calls = <EventCall>[];

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<EventsResponse>> getEvents({
    String? cursor,
    bool finished = false,
    bool bookmarked = false,
    int size = 10,
    String field = 'CREATED_AT',
    EventTypeQuery types = EventTypeQuery.all,
    int? hostId,
    String? searchKeyword,
    bool withoutClosed = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    final call = (
      hasEnded: finished,
      isBookmarks: bookmarked,
      cursor: cursor,
      field: field,
      types: types.codes,
    );
    calls.add(call);
    final isUp = this.isUp(call);
    await held?.future;
    if (!isUp) return RequestFail(null);

    final found = [
      for (final event in events)
        if (_hasEnded(event) == finished &&
            (!bookmarked || event.isBookmarked) &&
            (types.codes.isEmpty ||
                types.codes.contains(event.eventTypeCode)) &&
            (hostId == null || event.host.id == hostId) &&
            (searchKeyword == null || event.title.contains(searchKeyword)) &&
            (!withoutClosed || !event.isClosed(now: now)) &&
            _isHeld(event, eventDateFrom, eventDateTo) &&
            _isOpen(event, recruitmentDateFrom, recruitmentDateTo))
          event,
    ];
    final from = int.parse(cursor ?? '0');
    final to = (from + (pageSize ?? size)).clamp(0, found.length);
    final hasNext = to < found.length;
    return RequestSuccess(
      EventsResponse(
        events: found.sublist(from, to),
        pageInfo: EventsPageInfo(
          hasNext: hasNext,
          nextCursor: hasNext ? '${to - repeated}' : null,
          pageSize: size,
        ),
      ),
    );
  }

  bool _hasEnded(Event event) => switch (event.finishesAt) {
    final end? => kstDaysUntil(end, now: now) < 0,
    null => false,
  };

  static bool _isHeld(Event event, DateTime? from, DateTime? to) {
    final Event(startAt: start, endAt: end) = event;
    if (from == null && to == null) return true;
    return start != null &&
        (to == null || !_isAfter(start, to)) &&
        (from == null || !_isBefore(end ?? start, from));
  }

  static bool _isOpen(Event event, DateTime? from, DateTime? to) {
    final Event(recruitmentStartAt: opens, recruitmentEndAt: closes) = event;
    final last = closes ?? event.startAt;
    return (to == null || opens == null || !_isAfter(opens, to)) &&
        (from == null || last != null && !_isBefore(last, from));
  }

  static bool _isAfter(DateTime time, DateTime day) =>
      AppUtils.calendarDay(time.seoulWallTime)
          .isAfter(AppUtils.calendarDay(day));

  static bool _isBefore(DateTime time, DateTime day) =>
      AppUtils.calendarDay(time.seoulWallTime)
          .isBefore(AppUtils.calendarDay(day));

  @override
  Future<EventTypeListAnswer> getEventTypes({String? etag}) async =>
      const EventTypesUnavailable();

  @override
  Future<RequestResult<List<Host>>> getHosts({
    int page = 0,
    int size = 10,
    SortDirection? sortDirection,
    String? field,
  }) async => RequestSuccess([
    if (page == 0) ...{for (final event in events) event.host},
  ]);
}
