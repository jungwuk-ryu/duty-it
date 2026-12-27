import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/services/search_filter/event_filter_counter.dart';
import 'package:duty_it/app/services/search_filter/event_list_scope.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/fake_event_server.dart';

void main() {
  late FakeEventServer server;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    server = Get.put<ApiClient>(FakeEventServer()) as FakeEventServer;
  });
  tearDown(Get.reset);

  const seminars = SearchFilter(typeCodes: {'SEMINAR'});
  final january = SearchFilter(
    eventDateFrom: DateTime(2027),
    eventDateTo: DateTime(2027, 1, 31),
  );

  Future<EventFilterCount?> count(
    SearchFilter filter, {
    EventFilterCounter? counter,
    EventListScope list = const EventListScope(),
    bool Function()? isCurrent,
  }) => (counter ?? EventFilterCounter(list)).count(
    filter,
    isCurrent: isCurrent ?? () => true,
  );

  test('counts what the list would show', () async {
    server.events = [
      event(1),
      event(2, start: '2026-12-30T09:00:00', end: '2027-01-01T18:00:00'),
      event(3, start: '2027-01-31T23:00:00'),
      event(4, start: '2027-02-01T00:00:00'),
      event(5, start: null, closes: '2027-01-15'),
    ];
    final counted = await count(january);
    expect(counted?.current, 3);
    expect(counted?.isAtLeast, isFalse);
    expect(server.calls, hasLength(1));
  });

  test('says at least where there are more than it asks for', () async {
    server.events = [for (var id = 1; id <= 100; id++) event(id)];
    var counted = await count(seminars);
    expect((counted?.current, counted?.isAtLeast), (100, false));

    server.events = [for (var id = 1; id <= 101; id++) event(id)];
    counted = await count(seminars);
    expect((counted?.current, counted?.isAtLeast), (100, true));
    expect(server.calls, hasLength(2));
  });

  test('reads on where a page has less than it asked for', () async {
    server
      ..events = [for (var id = 1; id <= 90; id++) event(id)]
      ..pageSize = 40;
    final counted = await count(seminars);
    expect((counted?.current, counted?.isAtLeast), (90, false));
    expect(server.calls, hasLength(3));
  });

  test('counts one that comes again on the next page once', () async {
    server
      ..events = [for (var id = 1; id <= 10; id++) event(id)]
      ..pageSize = 6
      ..repeated = 2;
    expect((await count(seminars))?.current, 10);
  });

  test('does not read the whole list for a number', () async {
    server
      ..events = [for (var id = 1; id <= 90; id++) event(id)]
      ..pageSize = 10;
    final counted = await count(seminars);
    expect((counted?.current, counted?.isAtLeast), (50, true));
    expect(server.calls, hasLength(5));
  });

  test('stops at a page that leads back to itself', () async {
    server
      ..events = [for (var id = 1; id <= 4; id++) event(id)]
      ..pageSize = 2
      ..repeated = 2;
    final counted = await count(seminars);
    expect((counted?.current, counted?.isAtLeast), (2, true));
    expect(server.calls, hasLength(2));
  });

  test('tells those that ended where they are all there is', () async {
    server.events = [
      event(1, start: '2026-11-10'),
      event(2, start: '2026-11-20'),
      event(3, type: 'WEBINAR'),
    ];
    var counted = await count(seminars);
    expect((counted?.current, counted?.ended), (0, 2));

    // They are not in the list then.
    counted = await count(seminars.copyWith(showEnded: false));
    expect((counted?.current, counted?.ended), (0, 0));
    expect(counted?.wayOut?.part, EventFilterPart.types);
  });

  test('leaves out those that ended while there are others', () async {
    server.events = [event(1), event(2, start: '2026-11-20')];
    final counted = await count(seminars);
    expect((counted?.current, counted?.ended), (1, 0));
    expect(server.calls, hasLength(1));
  });

  test('names the one condition without which there are the most', () async {
    const other = Host(id: 2, name: '달빛병원');
    server.events = [
      event(1, type: 'WEBINAR'),
      event(2, start: '2027-03-01', type: 'WEBINAR', host: other),
      event(3, start: '2027-03-02', type: 'WEBINAR'),
      event(4, start: '2027-04-02', type: 'WEBINAR'),
    ];
    final counted = await count(
      january.copyWith(
        host: const Host(id: 1),
        typeCodes: {'WEBINAR'},
        recruitment: RecruitmentFilter.dateRange,
        recruitmentDateFrom: DateTime(2027, 2),
      ),
    );
    expect(counted?.total, 0);
    expect(counted?.wayOut?.part, EventFilterPart.dates);
    expect(counted?.wayOut?.count.current, 2);
  });

  test('has no way out where no single condition is in the way', () async {
    server.events = [event(1, start: '2027-03-01', type: 'WEBINAR')];
    final counted = await count(january.copyWith(typeCodes: {'SEMINAR'}));
    expect(counted?.total, 0);
    expect(counted?.wayOut, isNull);
  });

  test('asks once for the same conditions', () async {
    server.events = [event(1)];
    final counter = EventFilterCounter(const EventListScope());
    await count(seminars, counter: counter);
    await count(seminars, counter: counter);
    expect(server.calls, hasLength(1));
  });

  test('goes by the list it was opened from', () async {
    server.events = [
      event(1, title: '통증 간호', isBookmarked: true),
      event(2, title: '통증 관리'),
      event(3, isBookmarked: true),
    ];
    const list = EventListScope(
      sort: EventSortingType.closingSoon,
      searchKeyword: '통증',
      isBookmarks: true,
    );
    expect((await count(seminars, list: list))?.current, 1);
    // The server leaves out what lacks the date a list is sorted by.
    expect(server.calls.single.field, EventSortingType.closingSoon.field);
  });

  test('has no number while the server is out of reach', () async {
    server
      ..events = [event(1, start: '2026-11-10')]
      ..isUp = (_) => false;
    final counter = EventFilterCounter(const EventListScope());
    expect(await count(seminars, counter: counter), isNull);

    // Nor while nobody can tell whether any that ended are left.
    server.isUp = (call) => !call.hasEnded;
    expect(await count(seminars, counter: counter), isNull);

    server.isUp = (_) => true;
    expect((await count(seminars, counter: counter))?.ended, 1);
  });

  test('asks nothing for conditions that changed meanwhile', () async {
    expect(await count(seminars, isCurrent: () => false), isNull);
    expect(server.calls, isEmpty);
  });
}
