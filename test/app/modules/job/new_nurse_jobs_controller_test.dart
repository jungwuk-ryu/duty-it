import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:duty_it/app/modules/job/controllers/new_nurse_jobs_controller.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_firebase_auth.dart';

/// Finds postings by their titles.
class _Api extends ApiClient {
  List<JobPosting> postings = const [];
  int perPage = 100;
  bool isDown = false;
  final calls = <String>[];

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
    calls.add('$searchKeyword ${cursor ?? 0}');
    if (isDown) return RequestFail(null);
    final found = [
      for (final job in postings)
        if (job.title.contains(searchKeyword!)) job,
    ];
    final from = int.parse(cursor ?? '0');
    final page = found.skip(from).take(perPage).toList();
    final hasNext = from + perPage < found.length;
    return RequestSuccess(
      JobPostingsResponse(
        jobs: page,
        pageInfo: CursorPageInfo(
          hasNext: hasNext,
          nextCursor: hasNext ? '${from + perPage}' : null,
          pageSize: size,
        ),
      ),
    );
  }
}

JobPosting _job(
  int id,
  String title, {
  String closes = '20270105',
  WorkRegion region = WorkRegion.seoul,
  String duties = '',
  bool isActive = true,
}) => JobPosting(
  id: id,
  title: title,
  companyName: '한빛병원',
  receiptCloseDt: closes,
  workRegion: region,
  jobCont: duties,
  isActive: isActive,
);

void main() {
  late _Api api;
  late FakeFirebaseAuth auth;
  late NewNurseJobsController jobs;

  setUp(() {
    // One in the afternoon in Korea.
    JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4);
    Get.testMode = true;
    api = _Api();
    auth = FakeFirebaseAuth();
    Get.put<ApiClient>(api);
    jobs = Get.put(NewNurseJobsController(auth: auth));
  });

  tearDown(() async {
    JobPostingX.clock = DateTime.now;
    Get.reset();
    await auth.changes.close();
  });

  List<int>? shown() => jobs.jobs?.map((job) => job.value.id).toList();

  test('takes in hospitals after the new nurses of now', () async {
    api.postings = [
      _job(1, '2027년 신규 간호사 모집'),
      _job(2, '2026년 신규 간호사 모집'),
      _job(3, '2027년 신규 간호사 상시 모집', closes: '채용시까지'),
      _job(4, '신규 간호사 상시 모집', closes: '채용시까지'),
      _job(5, '병동 신규 및 경력 간호사 모집'),
      _job(6, '신규 개원 병원 간호사 모집'),
      _job(7, '2027년 신입 간호사 모집', closes: '20261221'),
      _job(8, '2027년 신입 간호사 모집', isActive: false),
      _job(9, '신규 병동 간호사 채용', duties: '2027년 2월 졸업예정자 지원 가능'),
    ];
    await jobs.load();
    expect(
      shown(),
      unorderedEquals([1, 3, 5, 9]),
      reason:
          '2 is for last year, 4 may have been up for years, 6 is not after '
          'new nurses, 7 and 8 are over',
    );
  });

  test('come in the order they close, those without a day last', () async {
    api.postings = [
      for (final (index, closes) in [
        '',
        '채용시까지',
        '상시채용',
        '',
        '채용시까지',
        '20270131',
        '20270104',
        '20270131',
      ].indexed)
        _job(index + 1, '2027년 신규 간호사 모집', closes: closes),
    ];
    await jobs.load();
    expect(shown(), [7, 8, 6, 5, 2, 3, 4, 1]);
  });

  test('goes on to the end of both searches and counts none twice', () async {
    api
      ..perPage = 2
      ..postings = [
        _job(1, '2027년 신규(신입) 간호사 모집', closes: '20270103'),
        _job(2, '2027년 신규 간호사 모집', closes: '20270102'),
        _job(3, '2027년 신규 간호사 모집', closes: '20270101'),
      ];
    await jobs.load();
    expect(api.calls, unorderedEquals(['신규 0', '신규 2', '신입 0']));
    expect(shown(), [3, 2, 1]);
  });

  test('the first to close come first, those without a day last', () async {
    api.postings = [
      _job(1, '2027년 신규 간호사 모집', closes: '채용시까지'),
      _job(2, '2027년 신규 간호사 모집', closes: '20270131'),
      _job(3, '2027년 신규 간호사 모집', closes: '20261222'),
      _job(4, '2027년 신규 간호사 모집', closes: '20270131'),
    ];
    await jobs.load();
    expect(shown(), [3, 4, 2, 1]);
  });

  test('follows the place and the kind of employer, not the rest', () async {
    api.postings = [
      _job(1, '2027년 신규 간호사 모집'),
      _job(2, '2027년 신규 간호사 모집', region: WorkRegion.jeju),
    ];
    await jobs.load();
    List<int> under(JobFilter filter) => [
      for (final job in jobs.matching(filter)) job.value.id,
    ];
    expect(under(const JobFilter()), hasLength(2));
    expect(under(const JobFilter(workRegions: {WorkRegion.jeju})), [2]);
    expect(
      under(
        const JobFilter(
          careerFilters: {JobCareerFilter.graduate},
          shifts: {ShiftTime.day},
        ),
      ),
      hasLength(2),
      reason: 'they are for new nurses, and seldom tell their shifts',
    );
  });

  test('one that closes while the app is open leaves', () async {
    api.postings = [_job(1, '2027년 신규 간호사 모집', closes: '20261222')];
    await jobs.load();
    expect(jobs.matching(const JobFilter()), hasLength(1));
    // Past midnight in Korea.
    JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 15, 1);
    expect(jobs.matching(const JobFilter()), isEmpty);
  });

  test('is asked for once, and after a failure only when told to', () async {
    api
      ..postings = [_job(1, '2027년 신규 간호사 모집')]
      ..isDown = true;
    jobs.loadOnce();
    await pumpEventQueue();
    expect(jobs.hasFailed, isTrue);
    expect(shown(), isNull);

    api.calls.clear();
    jobs.loadOnce();
    await pumpEventQueue();
    expect(api.calls, isEmpty);

    api.isDown = false;
    await jobs.load();
    expect(jobs.hasFailed, isFalse);
    expect(shown(), [1]);

    api.isDown = true;
    await jobs.load();
    expect(shown(), [1], reason: 'what it had is better than nothing');
  });

  test('comes again for another account, whose bookmarks differ', () async {
    api.postings = [_job(1, '2027년 신규 간호사 모집')];
    auth.signInAs('nurse');
    expect(api.calls, isEmpty, reason: 'nobody has looked at them yet');

    jobs.loadOnce();
    auth.signInAs('other');
    await pumpEventQueue();
    expect(api.calls.where((call) => call == '신규 0'), hasLength(2));
    expect(shown(), [1]);
  });

  test('leaves no bookmarks of the account before', () async {
    auth.signInAs('nurse');
    await pumpEventQueue();
    api.postings = [_job(1, '2027년 신규 간호사 모집').copyWith(isBookmarked: true)];
    await jobs.load();
    expect(jobs.jobs!.single.value.isBookmarked, isTrue);

    api.isDown = true;
    auth.signInAs(null);
    await pumpEventQueue();
    expect(shown(), isNull);
    expect(jobs.hasFailed, isTrue);
  });

  test('a bookmark set elsewhere shows here', () async {
    api.postings = [_job(1, '2027년 신규 간호사 모집')];
    await jobs.load();
    BookmarkSync.job(1, true);
    expect(jobs.jobs!.single.value.isBookmarked, isTrue);

    // One set while they load again is not lost to an answer from before it.
    final load = jobs.load();
    BookmarkSync.job(1, false);
    BookmarkSync.job(1, true);
    await load;
    expect(jobs.jobs!.single.value.isBookmarked, isTrue);
  });
}
