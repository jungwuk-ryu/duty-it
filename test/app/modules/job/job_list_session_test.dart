import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

import '../../../helpers/fake_firebase_auth.dart';

class _PendingJobs extends ApiClient {
  final requests = <Completer<RequestResult<JobPostingsResponse>>>[];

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
  }) {
    final request = Completer<RequestResult<JobPostingsResponse>>();
    requests.add(request);
    return request.future;
  }
}

class _Filters extends JobFilterService {
  @override
  // The storage-backed production lifecycle is intentionally bypassed here.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _PendingJobs api;
  late FakeFirebaseAuth auth;

  setUp(() {
    Get.testMode = true;
    Get.reset();
    api = Get.put<ApiClient>(_PendingJobs()) as _PendingJobs;
    Get.put<JobFilterService>(_Filters());
    auth = FakeFirebaseAuth()..signInAs('A');
  });

  tearDown(() async {
    Get.reset();
    await auth.changes.close();
  });

  // Logging out resets the app, closing the list while the reload its
  // sign-out started is still pending, and ends the session it was sent in.
  test(
    'a page still loading when the list closes is dropped quietly',
    () async {
      final controller = JobViewController(auth: auth);
      final page = controller.fetchNextPage(clearPage: true);
      await Future<void>.delayed(Duration.zero);
      expect(api.requests, hasLength(1));

      controller.onDelete();
      api.requests.single.complete(RequestFail(null));
      await page;
      expect(controller.pagingState.error, isNull);
    },
  );

  test('a page asked for by an account that signed out is dropped', () async {
    final controller = JobViewController(auth: auth);
    addTearDown(() => controller.onDelete());
    final page = controller.fetchNextPage(clearPage: true);
    await Future<void>.delayed(Duration.zero);

    auth.signInAs(null);
    api.requests.single.complete(RequestFail(null));
    await page;
    expect(controller.pagingState.error, isNull);

    // The signed-out list then loads as usual.
    final guestPage = controller.fetchNextPage(clearPage: true);
    await Future<void>.delayed(Duration.zero);
    api.requests.last.complete(
      RequestSuccess(
        const JobPostingsResponse(
          jobs: [],
          pageInfo: CursorPageInfo(
            hasNext: false,
            nextCursor: null,
            pageSize: 0,
          ),
        ),
      ),
    );
    await guestPage;
    expect(controller.pagingState.isLoading, isFalse);
    expect(controller.pagingState.error, isNull);
  });

  test('a page asked for before a bookmark was set still has it', () async {
    final controller = JobViewController(auth: auth);
    addTearDown(() => controller.onDelete());
    // As the server had them when the page was asked for.
    Future<void> answer({required bool hasNext}) async {
      await Future<void>.delayed(Duration.zero);
      api.requests.last.complete(
        RequestSuccess(
          JobPostingsResponse(
            jobs: [
              JobPosting(id: hasNext ? 1 : 2),
              JobPosting(id: hasNext ? 3 : 4),
            ],
            pageInfo: CursorPageInfo(
              hasNext: hasNext,
              nextCursor: hasNext ? 'next' : null,
              pageSize: 2,
            ),
          ),
        ),
      );
    }

    List<int> bookmarked() => [
      for (final job in controller.pagingState.items ?? const [])
        if (job.value.isBookmarked) job.value.id,
    ];

    final first = controller.fetchNextPage(clearPage: true);
    await answer(hasNext: true);
    await first;

    final second = controller.fetchNextPage();
    await Future<void>.delayed(Duration.zero);
    // On a page of their own, such as a posting's details.
    controller
      ..applyJobBookmark(1, true)
      ..applyJobBookmark(4, true);
    await answer(hasNext: false);
    await second;
    expect(bookmarked(), [1, 4]);
  });
}
