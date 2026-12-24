import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/services/job_filter/job_filter_counter.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

/// Answers with [postings] page by page, however few a page is asked to hold.
class _Api extends ApiClient {
  List<JobPosting> postings = const [];
  int pageSize = 100;
  RequestResult<JobPostingsResponse>? failure;
  bool isBroken = false;

  /// Holds back every answer until it completes.
  Completer<void>? held;

  /// What each request asked for besides the size of a page.
  final calls = <Map<String, Object?>>[];

  @override
  void onInit() {}

  @override
  Future<RequestResult<JobPostingsResponse>> getJobPostings({
    String? cursor,
    required bool bookmarked,
    int size = 10,
    String field = 'CREATED_AT',
    required List<WorkRegion> workRegions,
    required List<JobEmploymentType> employmentTypes,
    String? searchKeyword,
    int? companyId,
    NearbyOrigin? origin,
    int? radiusKm,
  }) async {
    calls.add({
      'cursor': cursor,
      'bookmarked': bookmarked,
      'regions': {...workRegions},
      'types': {...employmentTypes},
      'keyword': searchKeyword,
      'origin': origin,
      'radius': radiusKm,
    });
    await held?.future;
    if (isBroken) throw StateError('no network');
    if (failure case final failure?) return failure;
    final from = int.parse(cursor ?? '0');
    final to = (from + pageSize).clamp(0, postings.length);
    return RequestSuccess(
      JobPostingsResponse(
        jobs: postings.sublist(from, to),
        pageInfo: CursorPageInfo(
          hasNext: to < postings.length,
          nextCursor: to < postings.length ? '$to' : null,
          pageSize: pageSize,
        ),
      ),
    );
  }
}

int _lastId = 0;

JobPosting _posting(String company, {String hours = ''}) =>
    JobPosting.fromJson({
      'id': ++_lastId,
      'wantedTitle': '간호사 모집',
      'workdayWorkhrCont': hours,
      'company': {'corpNm': company},
    });

List<JobPosting> _several(int count, String company, {String hours = ''}) => [
  for (var i = 0; i < count; i++) _posting(company, hours: hours),
];

void main() {
  late _Api api;
  late JobFilterCounter counter;

  setUp(() {
    api = Get.put<ApiClient>(_Api()) as _Api;
    counter = JobFilterCounter();
  });
  tearDown(Get.reset);

  /// Each wait's number so far, and the outcome.
  Future<(List<int?>, JobFilterCount?)> count(
    JobFilter filter, {
    int? radiusKm,
    JobFilterCounter? by,
  }) async {
    final waits = <int?>[];
    final outcome = await (by ?? counter).count(
      filter,
      radiusKm: radiusKm,
      onWait: (soFar) {
        waits.add(soFar?.postings);
        if (soFar != null) {
          expect((soFar.isAtLeast, soFar.isCounting), (true, true));
        }
      },
      isCurrent: () => true,
    );
    return (waits, outcome);
  }

  const hospitals = JobFilter(facilityTypes: {FacilityType.hospital});

  test('counts what is left of the whole list, page by page', () async {
    api
      ..pageSize = 5
      ..postings = [
        ..._several(4, '무지개병원'),
        ..._several(4, '고래요양원'),
        ..._several(3, '하늘병원'),
      ];

    final (waits, outcome) = await count(hospitals);

    expect(api.calls.map((call) => call['cursor']), [null, '5', '10']);
    expect(waits, [null, 4, 6]);
    expect(outcome?.postings, 7);
    expect((outcome?.isAtLeast, outcome?.isCounting), (false, false));
    expect(outcome?.wayOut, isNull);
  });

  test('stops where there are plenty', () async {
    api.postings = _several(320, '무지개병원');

    final (_, outcome) = await count(hospitals);

    expect(api.calls, hasLength(1));
    expect((outcome?.postings, outcome?.isAtLeast), (100, true));

    // With nothing more to come, it is no guess.
    api.postings = _several(100, '무지개병원');
    final (_, exact) = await count(hospitals, by: JobFilterCounter());
    expect((exact?.postings, exact?.isAtLeast), (100, false));
  });

  test('gives up on a long list, and says there may be more', () async {
    api
      ..pageSize = 2
      ..postings = [_posting('무지개병원'), ..._several(60, '고래요양원')];

    final (_, outcome) = await count(hospitals);
    expect(api.calls, hasLength(10));
    expect((outcome?.postings, outcome?.isAtLeast), (1, true));

    // Nothing found so far is not nothing to find.
    api.postings = _several(60, '고래요양원');
    final (_, unknown) = await count(hospitals, by: JobFilterCounter());
    expect(unknown, isNull);
  });

  test('asks the server for what the list asks for', () async {
    final origin = NearbyOrigin(
      latitude: 37.5,
      longitude: 127,
      approximate: false,
      foundAt: DateTime(2026),
    );
    const filter = JobFilter(
      workRegions: {WorkRegion.seoul, WorkRegion.gyeonggi},
      employmentTypes: {JobEmploymentType.fullTime},
      facilityTypes: {FacilityType.hospital},
    );
    await count(
      filter,
      radiusKm: 5,
      by: JobFilterCounter(searchKeyword: '수술실', origin: origin),
    );
    expect(api.calls.single, {
      'cursor': null,
      'bookmarked': false,
      'regions': filter.workRegions,
      'types': filter.employmentTypes,
      'keyword': '수술실',
      'origin': origin,
      'radius': 5,
    });

    // Without a place there is nothing to measure from.
    await count(filter, radiusKm: 5, by: JobFilterCounter(isBookmarks: true));
    expect(api.calls.last['bookmarked'], isTrue);
    expect(api.calls.last['radius'], isNull);
  });

  test('asks again only for what the server goes by', () async {
    api.postings = [..._several(3, '무지개병원'), ..._several(2, '온요양병원')];
    const seoul = JobFilter(workRegions: {WorkRegion.seoul});

    expect((await count(seoul)).$2?.postings, 5);
    final (waits, outcome) = await count(
      seoul.copyWith(facilityTypes: {FacilityType.careHospital}),
    );
    expect(waits, isEmpty);
    expect(outcome?.postings, 2);
    expect(api.calls, hasLength(1));

    await count(
      seoul.copyWith(workRegions: {WorkRegion.seoul, WorkRegion.jeju}),
    );
    expect(api.calls, hasLength(2));
    await count(
      seoul.copyWith(workRegions: {WorkRegion.jeju, WorkRegion.seoul}),
    );
    expect(api.calls, hasLength(2));
  });

  group('picks one after another', () {
    var current = 0;

    /// Counts for [filter] until the next pick.
    Future<JobFilterCount?> pick(JobFilter filter) {
      final revision = ++current;
      return counter.count(
        filter,
        onWait: (_) {},
        isCurrent: () => revision == current,
      );
    }

    test('pass as one while they are quick', () async {
      api.postings = _several(3, '무지개병원');

      final first = pick(const JobFilter(workRegions: {WorkRegion.seoul}));
      final second = pick(
        const JobFilter(workRegions: {WorkRegion.seoul, WorkRegion.incheon}),
      );

      expect(await first, isNull);
      expect((await second)?.postings, 3);
      expect(api.calls.single['regions'], {
        WorkRegion.seoul,
        WorkRegion.incheon,
      });
    });

    test('count each posting once, whenever the page comes', () async {
      api
        ..postings = [..._several(3, '무지개병원'), _posting('고래요양원')]
        ..held = Completer();

      final first = pick(const JobFilter());
      while (api.calls.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      // The page comes while the next pick still waits for another.
      final second = pick(hospitals);
      api.held!.complete();

      expect(await first, isNull);
      expect((await second)?.postings, 3);
      expect(api.calls, hasLength(1));
    });
  });

  test('has no number when the server gives none', () async {
    api.failure = RequestFail(null);
    expect((await count(hospitals)).$2, isNull);

    api
      ..failure = null
      ..isBroken = true;
    expect((await count(hospitals)).$2, isNull);

    // The next pick tries again.
    api
      ..isBroken = false
      ..postings = _several(2, '무지개병원');
    expect((await count(hospitals)).$2?.postings, 2);
  });

  test('names the condition that leaves the most out', () async {
    api.postings = [
      _posting('무지개병원', hours: '3교대'),
      ..._several(3, '고래요양원', hours: '09:00 ~ 18:00'),
    ];
    const none = JobFilter(
      shifts: {ShiftTime.day},
      facilityTypes: {FacilityType.hospital},
    );

    final (_, outcome) = await count(none);
    expect(outcome?.postings, 0);
    expect(outcome?.wayOut, (part: JobFilterPart.facilities, postings: 3));
    expect(
      JobFilterPart.facilities.liftedFrom(none),
      const JobFilter(shifts: {ShiftTime.day}),
    );

    // An empty list is not for any one condition to answer for.
    api.postings = const [];
    final (_, empty) = await count(
      none.copyWith(workRegions: {WorkRegion.jeju}),
    );
    expect((empty?.postings, empty?.wayOut), (0, null));
  });
}
