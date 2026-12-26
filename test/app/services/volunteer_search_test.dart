import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_search.dart';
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

  final saturday = DateTime.utc(2027, 1, 2);
  final onSaturday = VolunteerFilter(
    freeTime: VolunteerFreeTime(days: {saturday}),
  );

  Future<RequestResult<VolunteerStretch>> load(
    VolunteerFilter filter,
    VolunteerSearchStart from, {
    Set<int> shown = const {},
    bool Function()? isCurrent,
  }) => VolunteerSearch(filter)
      .load(from, isCurrent: isCurrent ?? () => true, isShown: shown.contains);

  /// Every stretch of the search to its end, as the list shows them.
  Future<List<List<int>>> all(VolunteerFilter filter) async {
    final stretches = <List<int>>[];
    VolunteerSearchStart? from = VolunteerSearch.beginning;
    while (from != null) {
      final result = await load(
        filter,
        from,
        shown: {for (final stretch in stretches) ...stretch},
      );
      final (:programs, :next) =
          (result as RequestSuccess<VolunteerStretch>).data;
      stretches.add([for (final program in programs) program.id]);
      from = next;
    }
    return stretches;
  }

  List<VolunteerProgram> programs(
    Iterable<int> ids, {
    Set<Weekday> weekdays = const {},
    Set<VolunteerTimeSlot> timeSlots = const {},
  }) => [
    for (final id in ids)
      volunteerProgram(id, weekdays: weekdays, timeSlots: timeSlots),
  ];

  test('without days or hours it is the pages as they come', () async {
    server
      ..programs = programs([1, 2, 3])
      ..pageSize = 2;
    expect(await all(const VolunteerFilter()), [
      [1, 2, 3],
    ]);
    expect(server.calls.map((call) => call.cursor), [null, '2']);
    expect(server.calls.first.weekdays, isEmpty);
    expect(server.calls.first.dates, isEmpty);
  });

  test('those known to fit come first, then those nobody can tell', () async {
    server.programs = [
      ...programs([1, 2]),
      ...programs([3], weekdays: {Weekday.saturday}),
      ...programs([4], weekdays: {Weekday.monday}),
      ...programs([5]),
      ...programs([6], weekdays: {Weekday.saturday, Weekday.monday}),
    ];
    expect(await all(onSaturday), [
      [3, 6],
      [1, 2, 5],
    ]);

    // The day of the week makes the server leave out the ones it knows none
    // of, and without it they come with the others.
    final [certain, unsure] = server.calls;
    expect(certain.dates, {saturday});
    expect(certain.weekdays, {Weekday.saturday});
    expect(unsure.dates, {saturday});
    expect(unsure.weekdays, isEmpty);
    expect(unsure.size, VolunteerSearch.mostAtOnce);
  });

  test('one held on a single day comes before the unsure ones', () async {
    // The server has its date, but not the day of the week that it is.
    server.programs = [
      ...programs([1]),
      volunteerProgram(2, start: saturday, end: saturday),
      ...programs([3]),
    ];
    expect(await all(onSaturday), [
      [2, 1, 3],
    ]);
  });

  test('what only a title tells is heeded too', () async {
    server.programs = [
      volunteerProgram(1),
      volunteerProgram(2, title: '[비대면] 점자책 만들기'),
      volunteerProgram(3, title: '[모집완료] 급식 보조'),
    ];
    expect(await all(const VolunteerFilter()), [
      [1, 2],
    ]);
    expect(await all(const VolunteerFilter(online: false)), [
      [1],
    ]);
  });

  test('a part of the day is asked for the same way', () async {
    const evening = {VolunteerTimeSlot.evening};
    server.programs = [
      ...programs([1]),
      ...programs([2], timeSlots: {VolunteerTimeSlot.morning}),
      ...programs([3], timeSlots: evening),
    ];
    expect(
      await all(
        const VolunteerFilter(freeTime: VolunteerFreeTime(timeSlots: evening)),
      ),
      [
        [3],
        [1],
      ],
    );
    expect(server.calls.first.timeSlots, evening);
    expect(server.calls.last.timeSlots, isEmpty);
  });

  test('what the server lets through that does not fit is left out', () async {
    // On Saturdays, but over by then.
    server.programs = [
      volunteerProgram(
        1,
        end: DateTime.utc(2026, 12, 31),
        weekdays: {Weekday.saturday, Weekday.monday},
      ),
      volunteerProgram(2, end: DateTime.utc(2026, 12, 31)),
    ];
    expect(
      await all(
        const VolunteerFilter(
          freeTime: VolunteerFreeTime(weekdays: {Weekday.saturday}),
        ),
      ),
      [<int>[]],
    );
  });

  test('with none that fit it goes on to the unsure ones by itself', () async {
    server.programs = programs([1, 2]);
    expect(await all(onSaturday), [
      [1, 2],
    ]);
  });

  test('it does not look for what is over', () async {
    server.programs = programs([1, 2]);
    // It is noon.
    VolunteerFilter today(VolunteerTimeSlot slot) => VolunteerFilter(
      freeTime: VolunteerFreeTime(
        days: {DateTime.utc(2026, 12, 27)},
        timeSlots: {slot},
      ),
    );
    expect(await all(today(VolunteerTimeSlot.morning)), [<int>[]]);
    expect(server.calls, isEmpty);
    expect(await all(today(VolunteerTimeSlot.afternoon)), [
      [1, 2],
    ]);
  });

  test('a long part comes in stretches', () async {
    server
      ..programs = programs([for (var id = 1; id <= 25; id++) id])
      ..pageSize = 6;
    final stretches = await all(const VolunteerFilter());
    expect(stretches.first, hasLength(12), reason: 'enough to show');
    expect(stretches.expand((ids) => ids), [
      for (var id = 1; id <= 25; id++) id,
    ]);
  });

  test('after a long search one is enough to show', () async {
    const evening = {VolunteerTimeSlot.evening};
    const morning = {VolunteerTimeSlot.morning};
    server
      ..programs = [
        ...programs([1, 2, 3, 4, 5, 6, 7], timeSlots: morning),
        ...programs([8]),
        ...programs([9, 10, 11], timeSlots: morning),
        ...programs([12]),
      ]
      ..pageSize = 1;
    const filter = VolunteerFilter(
      freeTime: VolunteerFreeTime(timeSlots: evening),
    );
    final result = await load(filter, VolunteerSearch.beginning);
    final (programs: found, :next) =
        (result as RequestSuccess<VolunteerStretch>).data;
    expect(found.map((program) => program.id), [8]);
    expect(next?.part, VolunteerSearchPart.unsure);
    // One for those known to fit, and one for each up to the eighth.
    expect(server.calls, hasLength(9));
  });

  test('it gives what it has when the server goes away halfway', () async {
    server
      ..programs = programs([1, 2, 3])
      ..pageSize = 2
      ..isUp = () => server.calls.isEmpty;
    final result = await load(
      const VolunteerFilter(),
      VolunteerSearch.beginning,
    );
    final (programs: found, :next) =
        (result as RequestSuccess<VolunteerStretch>).data;
    expect(found.map((program) => program.id), [1, 2]);
    expect(next, (part: VolunteerSearchPart.certain, cursor: '2'));

    expect(await load(const VolunteerFilter(), next!), isA<RequestFail>());
  });

  test('it asks for no more once nobody waits for it', () async {
    server
      ..programs = programs([1, 2, 3])
      ..pageSize = 1;
    final result = await load(
      const VolunteerFilter(),
      VolunteerSearch.beginning,
      isCurrent: () => false,
    );
    expect(result, isA<RequestFail>());
    expect(server.calls, hasLength(1));
  });
}
