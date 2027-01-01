import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ApiClient {
  _Api([this.answers = const []]);

  /// What the server answers, in order, and with an empty list after that.
  final List<RequestResult<EventsResponse>> answers;
  final uris = <Uri>[];
  Uri get recordedUri => uris.last;

  @override
  Future<RequestResult<EventsResponse>> getEventsByUrl(String url) async {
    uris.add(Uri.parse(url));
    return uris.length > answers.length ? _page([]) : answers[uris.length - 1];
  }
}

RequestSuccess<EventsResponse> _page(
  List<Event> events, {
  String? next,
  bool guestFallback = false,
}) => RequestSuccess(
  EventsResponse(
    events: events,
    pageInfo: EventsPageInfo(
      hasNext: next != null,
      nextCursor: next,
      pageSize: events.length,
    ),
  ),
  guestFallback: guestFallback,
);

void main() {
  test('event and recruitment bounds use inclusive calendar dates without converting time zones', () async {
    final api = _Api();
    await api.getEvents(
      eventDateFrom: DateTime(2026, 11, 1, 23, 59),
      eventDateTo: DateTime.utc(2026, 11, 30),
      recruitmentDateFrom: DateTime(2026, 10, 1),
      recruitmentDateTo: DateTime(2026, 10, 31),
    );
    expect(
      api.recordedUri.queryParameters,
      containsPair('eventDateFrom', '2026-11-01'),
    );
    expect(
      api.recordedUri.queryParameters,
      containsPair('eventDateTo', '2026-11-30'),
    );
    expect(
      api.recordedUri.queryParameters,
      containsPair('recruitmentDateFrom', '2026-10-01'),
    );
    expect(
      api.recordedUri.queryParameters,
      containsPair('recruitmentDateTo', '2026-10-31'),
    );
    expect(api.recordedUri.queryParameters['statusGroup'], 'ACTIVE');
  });

  group('without the events that closed', () {
    final today = kstToday();
    final closed = Event(
      id: 1,
      recruitmentEndAt: today.subtract(const Duration(days: 2)),
      startAt: today.add(const Duration(days: 9)),
    );
    final begun = Event(
      id: 2,
      startAt: today.subtract(const Duration(days: 2)),
      endAt: today.add(const Duration(days: 9)),
    );
    final open = Event(
      id: 3,
      recruitmentEndAt: today.add(const Duration(days: 3)),
    );
    final notYetOpen = Event(
      id: 4,
      recruitmentStartAt: today.add(const Duration(days: 3)),
    );
    final unknown = Event(id: 5, startAt: today.add(const Duration(days: 9)));

    Future<EventsResponse> ask(_Api api, {String? cursor}) async =>
        (await api.getEvents(
          withoutClosed: true,
          cursor: cursor,
        ) as RequestSuccess<EventsResponse>).data;

    test('asks for those taking applications on some day from today', () async {
      final api = _Api();
      final before = AppUtils.formatIsoDate(kstToday());
      await api.getEvents(withoutClosed: true, bookmarked: true);
      final query = api.recordedUri.queryParameters;
      expect(
        query['recruitmentDateFrom'],
        // The day may turn in between.
        anyOf(before, AppUtils.formatIsoDate(kstToday())),
      );
      expect(query['statusGroup'], 'ACTIVE');
      expect(query['bookmarked'], 'true');
      // Either would leave out those that open later, and those whose dates
      // nobody knows.
      expect(query, isNot(contains('recruitmentDateTo')));
      expect(query, isNot(contains('status')));
    });

    test('drops what the server still counts as open today', () async {
      final answer = _page(
        [closed, open, begun, notYetOpen, unknown],
        next: 'next',
        guestFallback: true,
      );
      final api = _Api([answer]);
      final result = await api.getEvents(
        withoutClosed: true,
      ) as RequestSuccess<EventsResponse>;
      expect(result.data.events, [open, notYetOpen, unknown]);
      expect(result.data.pageInfo, answer.data.pageInfo);
      expect(result.guestFallback, isTrue);

      expect(
        (await _Api([answer]).getEvents() as RequestSuccess<EventsResponse>)
            .data
            .events,
        hasLength(5),
      );
    });

    test('goes on from a page on which all closed', () async {
      final api = _Api([
        _page([closed], next: 'second'),
        _page([begun], next: 'third'),
        _page([closed, open], next: 'fourth'),
      ]);
      final response = await ask(api, cursor: 'first');
      expect(response.events, [open]);
      expect(response.pageInfo.nextCursor, 'fourth');
      expect(
        [for (final uri in api.uris) uri.queryParameters['cursor']],
        ['first', 'second', 'third'],
      );
    });

    test('ends where the list does', () async {
      final api = _Api([
        _page([closed], next: 'second'),
        _page([begun]),
      ]);
      final response = await ask(api);
      expect(response.events, isEmpty);
      expect(response.pageInfo.hasNext, isFalse);
      expect(api.uris, hasLength(2));
    });

    test('does not go round in circles', () async {
      final api = _Api([
        _page([closed], next: 'second'),
        _page([closed], next: 'second'),
      ]);
      // An empty page that goes on is what the lists take for a failure.
      final response = await ask(api);
      expect(response.events, isEmpty);
      expect(response.pageInfo.hasNext, isTrue);
      expect(api.uris, hasLength(2));
    });

    test('tells of a failure on the way', () async {
      final api = _Api([
        _page([closed], next: 'second'),
        RequestFail(null),
      ]);
      expect(await api.getEvents(withoutClosed: true), isA<RequestFail>());
    });
  });

  test(
    'a single date boundary is sent without manufacturing its other end',
    () async {
      final api = _Api();
      await api.getEvents(
        recruitmentDateTo: DateTime(2026, 11, 10),
        finished: true,
      );
      expect(
        api.recordedUri.queryParameters['recruitmentDateTo'],
        '2026-11-10',
      );
      expect(
        api.recordedUri.queryParameters,
        isNot(contains('recruitmentDateFrom')),
      );
      expect(api.recordedUri.queryParameters, isNot(contains('eventDateFrom')));
      expect(api.recordedUri.queryParameters, isNot(contains('eventDateTo')));
      expect(api.recordedUri.queryParameters['statusGroup'], 'FINISHED');
    },
  );

  test('types go as exact codes to a server that lists them, else by the built-in names', () async {
    final api = _Api();
    await api.getEvents(
      types: const EventTypeQuery(['INTERNSHIP', 'TRAINING'], exact: true),
    );
    expect(api.recordedUri.queryParametersAll['typeCodes'], [
      'INTERNSHIP',
      'TRAINING',
    ]);
    expect(api.recordedUri.queryParameters, isNot(contains('types')));

    await api.getEvents(
      types: const EventTypeQuery(['TRAINING'], exact: false),
    );
    expect(api.recordedUri.queryParametersAll['types'], ['TRAINING']);
    expect(api.recordedUri.queryParameters, isNot(contains('typeCodes')));

    await api.getEvents();
    expect(api.recordedUri.queryParameters, isNot(contains('types')));
    expect(api.recordedUri.queryParameters, isNot(contains('typeCodes')));
  });
}
