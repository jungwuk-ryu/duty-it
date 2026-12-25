import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ApiClient {
  late Uri recordedUri;
  @override
  Future<RequestResult<EventsResponse>> getEventsByUrl(String url) async {
    recordedUri = Uri.parse(url);
    return RequestSuccess(
      const EventsResponse(
        events: [],
        pageInfo: EventsPageInfo(hasNext: false, nextCursor: null, pageSize: 0),
      ),
    );
  }
}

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

  test('open applications use the current recruiting status instead of a today range', () async {
    final api = _Api();
    await api.getEvents(recruitingOnly: true, bookmarked: true);
    expect(api.recordedUri.queryParameters['status'], 'RECRUITING');
    expect(api.recordedUri.queryParameters, isNot(contains('statusGroup')));
    expect(
      api.recordedUri.queryParameters,
      isNot(contains('recruitmentDateFrom')),
    );
    expect(
      api.recordedUri.queryParameters,
      isNot(contains('recruitmentDateTo')),
    );
    expect(api.recordedUri.queryParameters['bookmarked'], 'true');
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
