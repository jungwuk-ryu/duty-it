import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api(this.body) : super(currentFirebaseUser: () => null);

  final String body;
  final requests = <(String, Map<String, dynamic>?)>[];

  @override
  Future<Response<T>> get<T>(
    String url, {
    Map<String, String>? headers,
    String? contentType,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
  }) async {
    requests.add((url, query));
    return Response<T>(statusCode: 200, bodyString: body);
  }
}

void main() {
  test('an invalid row ID never addresses a different bookmark', () async {
    for (final body in ['[{"id":1.5}]', '[{"id":0}]', '[{"id":4},{"id":4}]']) {
      final api = _Api(body);
      expect(
        await api.getEventsForCalendar(year: 2026, month: 12),
        isA<RequestFail>(),
      );
      expect(
        await api.getJobPostingsForCalendar(year: 2026, month: 12),
        isA<RequestFail>(),
      );
      expect(await api.getBookmarkedCompanies(), isA<RequestFail>());
    }
  });

  test('an incompatible list is not a successful empty snapshot', () async {
    final api = _Api('{"items":[]}');
    expect(await api.getBookmarkedCompanies(), isA<RequestFail>());
    expect(await api.getNotificationList(0), isA<RequestFail>());
    expect(await api.getVolunteerBookmarks(), isA<RequestFail>());
    expect(await _Api('[]').getBookmarkedCompanies(), isA<RequestSuccess>());
  });

  test('the event calendar asks for every event or only bookmarks', () async {
    final api = _Api(
      '[{"id":1,"title":"세미나","startAt":"2026-12-12T15:00:00"}]',
    );

    final all = await api.getEventsForCalendar(
      year: 2026,
      month: 12,
      bookmarked: false,
    );
    await api.getEventsForCalendar(year: 2026, month: 12);

    expect((all as RequestSuccess<List<Event>>).data.single.title, '세미나');
    expect(api.requests.map((request) => request.$1).toSet(), {
      '/v1/events/calendar',
    });
    expect(api.requests.map((request) => request.$2), [
      {'year': '2026', 'month': '12', 'bookmarked': 'false'},
      {'year': '2026', 'month': '12', 'bookmarked': 'true'},
    ]);
  });

  test('the job calendar reads a month of postings', () async {
    final api = _Api(
      '[{"id":7,"wantedTitle":"병동 간호사","corpNm":"듀잇병원",'
      '"sourceType":"ALIO","receiptCloseDt":"채용시까지",'
      '"postedAt":"2026-12-01T00:00:00","expiresAt":null,'
      '"isBookmarked":false}]',
    );

    final result = await api.getJobPostingsForCalendar(year: 2026, month: 12);

    final job = (result as RequestSuccess<List<JobPosting>>).data.single;
    expect(job.title, '병동 간호사');
    expect(job.companyName, '듀잇병원');
    expect(job.expiresAt, isNull);
    final (path, query) = api.requests.single;
    expect(path, '/v1/job-postings/calendar');
    expect(query, {'year': '2026', 'month': '12', 'bookmarked': 'false'});
  });
}
