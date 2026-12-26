import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_counter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/fake_volunteer_server.dart';

void main() {
  late FakeVolunteerServer server;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    // Noon in Korea, on a Sunday.
    VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3);
    server = Get.put<ApiClient>(FakeVolunteerServer()) as FakeVolunteerServer;
  });
  tearDown(() {
    VolunteerListing.clock = DateTime.now;
    Get.reset();
  });

  const seoul = VolunteerFilter(regions: {WorkRegion.seoul});
  const saturdays = VolunteerFreeTime(weekdays: {Weekday.saturday});

  Future<VolunteerFilterCount?> count(
    VolunteerFilter filter, {
    VolunteerFilterCounter? counter,
    bool Function()? isCurrent,
  }) => (counter ?? VolunteerFilterCounter()).count(
    filter,
    isCurrent: isCurrent ?? () => true,
  );

  test('counts what the list would show', () async {
    server.programs = [
      for (var id = 1; id <= 12; id++) volunteerProgram(id),
      volunteerProgram(13, region: WorkRegion.busan),
    ];
    final counted = await count(seoul);
    expect(counted?.certain, 12);
    expect(counted?.isAtLeast, isFalse);
  });

  test('says at least where there are more than it asks for', () async {
    server.programs = [for (var id = 1; id <= 60; id++) volunteerProgram(id)];
    final counted = await count(seoul);
    expect(counted?.certain, 50);
    expect(counted?.isAtLeast, isTrue);
    expect(server.calls, hasLength(1));
  });

  test('leaves out the unsure ones while there are any that fit', () async {
    server.programs = [
      volunteerProgram(1, weekdays: {Weekday.saturday}),
      volunteerProgram(2),
      volunteerProgram(3),
    ];
    final counted = await count(const VolunteerFilter(freeTime: saturdays));
    expect((counted?.certain, counted?.unsure), (1, 0));
    expect(counted?.isAtLeast, isFalse);
  });

  test('tells the unsure ones apart where they are all there is', () async {
    server.programs = [
      volunteerProgram(1),
      volunteerProgram(2),
      volunteerProgram(3, weekdays: {Weekday.monday}),
    ];
    final counted = await count(const VolunteerFilter(freeTime: saturdays));
    expect((counted?.certain, counted?.unsure), (0, 2));
  });

  test('one held on a single day is known to fit', () async {
    // The server does not have the day of the week that it is.
    final saturday = DateTime.utc(2027, 1, 2);
    server.programs = [
      volunteerProgram(1),
      volunteerProgram(2, start: saturday, end: saturday),
    ];
    final counted = await count(const VolunteerFilter(freeTime: saturdays));
    expect((counted?.certain, counted?.unsure), (1, 0));
    expect(counted?.isAtLeast, isFalse);
  });

  test('does not read the whole list for a number', () async {
    server
      ..programs = [
        for (var id = 1; id <= 40; id++)
          volunteerProgram(id, weekdays: {Weekday.monday}),
      ]
      ..pageSize = 1;
    expect(await count(const VolunteerFilter(freeTime: saturdays)), isNull);
    expect(server.calls, hasLength(12));
  });

  test('names the one condition without which there are the most', () async {
    server.programs = [
      volunteerProgram(1, region: WorkRegion.busan),
      volunteerProgram(2, region: WorkRegion.busan),
      volunteerProgram(3, category: VolunteerCategory.care),
    ];
    final counted = await count(
      const VolunteerFilter(
        regions: {WorkRegion.seoul},
        categories: {VolunteerCategory.medicalSite},
        eligibility: VolunteerEligibility.nurse,
      ),
    );
    expect(counted?.total, 0);
    expect(counted?.wayOut?.part, VolunteerFilterPart.regions);
    expect(counted?.wayOut?.count.certain, 2);
  });

  test('has no way out where no single condition is in the way', () async {
    server.programs = [volunteerProgram(1, region: WorkRegion.busan)];
    final counted = await count(
      const VolunteerFilter(
        regions: {WorkRegion.seoul},
        categories: {VolunteerCategory.nursing},
      ),
    );
    expect(counted?.total, 0);
    expect(counted?.wayOut, isNull);
  });

  test('asks once for the same conditions', () async {
    server.programs = [volunteerProgram(1)];
    final counter = VolunteerFilterCounter();
    await count(seoul, counter: counter);
    await count(seoul, counter: counter);
    expect(server.calls, hasLength(1));
  });

  test('goes by the search the list was opened from', () async {
    server.programs = [
      volunteerProgram(1, title: '헌혈 캠페인'),
      volunteerProgram(2),
    ];
    final counted = await count(
      seoul,
      counter: VolunteerFilterCounter(keyword: '헌혈'),
    );
    expect(counted?.certain, 1);
  });

  test('has no number while the server is out of reach', () async {
    server
      ..programs = [volunteerProgram(1)]
      ..isUp = () => false;
    final counter = VolunteerFilterCounter();
    expect(await count(seoul, counter: counter), isNull);

    server.isUp = () => true;
    expect((await count(seoul, counter: counter))?.certain, 1);
  });

  test('asks nothing for conditions that changed meanwhile', () async {
    expect(await count(seoul, isCurrent: () => false), isNull);
    expect(server.calls, isEmpty);
  });
}
