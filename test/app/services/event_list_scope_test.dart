import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/services/search_filter/event_list_scope.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  final calls = <List<Object?>>[];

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
    calls.add([
      cursor,
      finished,
      bookmarked,
      size,
      field,
      types,
      hostId,
      searchKeyword,
      withoutClosed,
      eventDateFrom,
      eventDateTo,
      recruitmentDateFrom,
      recruitmentDateTo,
    ]);
    return RequestFail(null);
  }
}

void main() {
  tearDown(Get.reset);

  test('the tab asks for every type but volunteering', () {
    const tab = EventListScope();
    final all = tab.typesOf(const SearchFilter());
    expect(all.codes, hasLength(EventType.values.length - 1));
    expect(all.codes, isNot(contains('VOLUNTEER')));

    const picked = SearchFilter(typeCodes: {'VOLUNTEER', 'WEBINAR'});
    expect(
      tab.typesOf(picked),
      const EventTypeQuery(['WEBINAR'], exact: false),
    );
  });

  test('bookmarks keep the volunteering saved before it had a list', () {
    const bookmarks = EventListScope(isBookmarks: true);
    expect(bookmarks.typesOf(const SearchFilter()).codes, isEmpty);
    expect(
      bookmarks.typesOf(const SearchFilter(typeCodes: {'WEBINAR'})).codes,
      ['WEBINAR'],
    );
  });

  test('asks for what the filter leaves of the list', () async {
    final api = Get.put<ApiClient>(_Api()) as _Api;
    final [first, second, third, fourth] = [
      for (var day = 1; day <= 4; day++) DateTime(2027, 1, day),
    ];
    final filter = SearchFilter(
      typeCodes: const {'SEMINAR'},
      host: const Host(id: 7),
      eventDateFrom: first,
      eventDateTo: second,
      recruitment: RecruitmentFilter.dateRange,
      recruitmentDateFrom: third,
      recruitmentDateTo: fourth,
    );
    const types = EventTypeQuery(['SEMINAR'], exact: false);
    const list = EventListScope(
      sort: EventSortingType.closingSoon,
      searchKeyword: '통증',
      isBookmarks: true,
    );
    await list.load(filter, hasEnded: true, cursor: 'next', size: 5);
    // Days left over from a period for applications are not asked for.
    await const EventListScope().load(
      filter.copyWith(recruitment: RecruitmentFilter.withoutClosed),
      size: 100,
    );
    expect(api.calls, [
      [
        'next',
        true,
        true,
        5,
        'RECRUITMENT_DEADLINE',
        types,
        7,
        '통증',
        false,
        first,
        second,
        third,
        fourth,
      ],
      [
        null,
        false,
        false,
        100,
        'CREATED_AT',
        types,
        7,
        null,
        true,
        first,
        second,
        null,
        null,
      ],
    ]);
  });
}
