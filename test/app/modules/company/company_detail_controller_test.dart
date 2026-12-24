// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/modules/company/controllers/company_detail_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class _Api extends ApiClient {
  @override
  void onInit() {}

  RequestResult<Company> detail = RequestFail(null);

  /// Holds the company's answer until the test lets it through.
  Completer<void>? holdDetail;

  /// Holds the postings' answer until the test lets it through.
  Completer<void>? holdJobs;
  final jobPages = <RequestResult<JobPostingsResponse>>[];
  final jobRequests = <({String? cursor, int? companyId})>[];
  var bookmarked = false;

  @override
  Future<RequestResult<Company>> getCompanyDetail(int companyId) async {
    await holdDetail?.future;
    return detail;
  }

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
    jobRequests.add((cursor: cursor, companyId: companyId));
    await holdJobs?.future;
    return jobPages.isEmpty ? RequestFail(null) : jobPages.removeAt(0);
  }

  @override
  Future<RequestResult<bool>> toggleCompanyBookmark(int companyId) async {
    bookmarked = !bookmarked;
    return RequestSuccess(bookmarked);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess([]);
}

JobPosting _job(int id, {int? companyId = 7}) => JobPosting(
  id: id,
  title: '병동 간호사 $id',
  companyName: companyId == 7 ? '한빛병원' : '다른병원',
  companyId: companyId,
);

RequestResult<JobPostingsResponse> _jobs(
  List<JobPosting> jobs, {
  String? next,
}) => RequestSuccess(
  JobPostingsResponse(
    jobs: jobs,
    pageInfo: CursorPageInfo(
      hasNext: next != null,
      nextCursor: next,
      pageSize: 10,
    ),
  ),
);

List<int> _shown(CompanyDetailController controller) => [
  for (final job in controller.jobs.items ?? const []) job.value.id,
];

List<bool> _bookmarked(CompanyDetailController controller) => [
  for (final job in controller.jobs.items ?? const []) job.value.isBookmarked,
];

const _fromList = Company(
  id: 7,
  name: '한빛병원',
  industry: '종합병원',
  activeJobPostingCount: 3,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const logEventChannel =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';

  // An opened page logs that it was seen.
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          logEventChannel,
          (_) async => const StandardMessageCodec().encodeMessage([null]),
        );
  });
  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(logEventChannel, null);
  });

  late _Api api;
  late CompanyService service;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    api = _Api();
    service = CompanyService(
      api: () => api,
      currentUid: () => 'nurse-a',
      log: (_, _) {},
      showMessage: (_, {mainButton}) {},
    );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  CompanyDetailController open([Company company = _fromList]) =>
      CompanyDetailController(company, api: () => api, service: () => service);

  group('the company', () {
    test('shows what the list knew, then what its page adds', () async {
      api.detail = RequestSuccess(
        const Company(
          id: 7,
          name: '한빛병원',
          representative: '김대표',
          employeeCount: 320,
          bookmarkCount: 12,
          activeJobPostingCount: 4,
        ),
      );
      final controller = open();
      expect(controller.company.value.industry, '종합병원');

      final load = controller.load();
      expect(controller.isLoading.value, isTrue);
      await load;

      expect(controller.isLoading.value, isFalse);
      expect(controller.hasLoadError.value, isFalse);
      expect(controller.company.value.representative, '김대표');
      expect(controller.company.value.activeJobPostingCount, 4);
      expect(controller.company.value.bookmarkCount, 12);
    });

    test('keeps the list’s posting count when the server has none', () async {
      api.detail = RequestSuccess(const Company(id: 7, name: '한빛병원'));
      final controller = open();

      await controller.load();

      expect(controller.company.value.activeJobPostingCount, 3);
    });

    test('stays on screen when it cannot be loaded again', () async {
      final controller = open();

      await controller.load();

      expect(controller.hasLoadError.value, isFalse);
      expect(controller.company.value, _fromList);
    });

    test('keeps a bookmark made while it loads, and counts it', () async {
      api.holdDetail = Completer();
      // Counted before the user's bookmark reached the server.
      api.detail = RequestSuccess(
        const Company(id: 7, name: '한빛병원', bookmarkCount: 12),
      );
      final controller = open();

      final load = controller.load();
      await controller.toggleBookmark();
      api.holdDetail!.complete();
      await load;

      expect(controller.company.value.isBookmarked, isTrue);
      expect(controller.company.value.bookmarkCount, 13);
      expect(service.isBookmarked(controller.company.value), isTrue);
    });

    test('is an error when nothing at all is known of it', () async {
      final controller = open(const Company(id: 7));

      await controller.load();

      expect(controller.hasLoadError.value, isTrue);
    });
  });

  group('the postings', () {
    test('are this company’s, page by page', () async {
      api.jobPages
        ..add(_jobs([_job(1), _job(2)], next: 'c1'))
        ..add(_jobs([_job(2), _job(3)]));
      final controller = open();

      await controller.refreshJobs();
      expect(_shown(controller), [1, 2]);
      expect(controller.jobs.hasNextPage, isTrue);

      await controller.fetchNextJobs();
      expect(_shown(controller), [1, 2, 3]);
      expect(controller.jobs.hasNextPage, isFalse);
      expect(api.jobRequests, [
        (cursor: null, companyId: 7),
        (cursor: 'c1', companyId: 7),
      ]);
    });

    test('keep only its postings when the server does not filter', () async {
      api.jobPages.add(
        _jobs([
          _job(1),
          _job(2, companyId: 8),
          _job(3, companyId: null),
          _job(4),
        ], next: 'c1'),
      );
      final controller = open();

      await controller.refreshJobs();

      // A posting with no company is no company's.
      expect(_shown(controller), [1, 4]);
      // Paging through every company's postings would find few of its own.
      expect(controller.jobs.hasNextPage, isFalse);
    });

    test('show a failed page and load it again', () async {
      api.jobPages.add(RequestFail(null));
      final controller = open();

      await controller.refreshJobs();
      expect(controller.jobs.error, isNotNull);

      api.jobPages.add(_jobs([_job(1)]));
      await controller.retryJobs();
      expect(controller.jobs.error, isNull);
      expect(_shown(controller), [1]);
    });

    test('follow a bookmark made elsewhere', () async {
      api.jobPages.add(_jobs([_job(1), _job(2)]));
      final controller = open();
      await controller.refreshJobs();

      controller.applyJobBookmark(2, true);

      expect(_bookmarked(controller), [false, true]);
    });

    test('asked for before a bookmark was set still have it', () async {
      final hold = api.holdJobs = Completer();
      api.jobPages.add(_jobs([_job(1), _job(2)]));
      final controller = open();
      final load = controller.refreshJobs();
      await pumpEventQueue();

      controller.applyJobBookmark(2, true);
      hold.complete();
      await load;

      expect(_bookmarked(controller), [false, true]);
    });

    test(
      'follow a bookmark made on another screen, on each open page',
      () async {
        api.jobPages
          ..add(_jobs([_job(1), _job(2)]))
          ..add(_jobs([_job(2), _job(3)]));
        // Two pages open, as when a posting led to a second company page.
        final first = Get.put(open(), tag: 'first');
        final second = Get.put(open(), tag: 'second');
        addTearDown(() => Get.delete<CompanyDetailController>(tag: 'first'));
        await first.refreshJobs();
        await second.refreshJobs();

        BookmarkSync.job(2, true);
        expect(_bookmarked(first), [false, true]);
        expect(_bookmarked(second), [true, false]);

        // A closed page is told nothing more.
        await Get.delete<CompanyDetailController>(tag: 'second');
        BookmarkSync.job(2, false);
        expect(_bookmarked(first), [false, false]);
        expect(_bookmarked(second), [true, false]);
      },
    );
  });

  group('bookmarking from the company’s page', () {
    test('counts the user in and out', () async {
      final controller = open(_fromList.copyWith(bookmarkCount: 0));

      await controller.toggleBookmark();
      expect(controller.company.value.isBookmarked, isTrue);
      expect(controller.company.value.bookmarkCount, 1);
      expect(service.isBookmarked(controller.company.value), isTrue);

      await controller.toggleBookmark();
      expect(controller.company.value.isBookmarked, isFalse);
      expect(controller.company.value.bookmarkCount, 0);
    });

    test('counts a removal that is undone from its message', () async {
      final actions = <SnackAction>[];
      service = CompanyService(
        api: () => api,
        currentUid: () => 'nurse-a',
        log: (_, _) {},
        showMessage: (_, {mainButton}) {
          if (mainButton is SnackAction) actions.add(mainButton);
        },
      );
      api.bookmarked = true;
      final controller = Get.put(
        open(_fromList.copyWith(isBookmarked: true, bookmarkCount: 12)),
      );
      addTearDown(Get.reset);

      await controller.toggleBookmark();
      expect(controller.company.value.bookmarkCount, 11);

      actions.single.onTap();
      await pumpEventQueue();
      expect(service.isBookmarked(controller.company.value), isTrue);
      expect(controller.company.value.isBookmarked, isTrue);
      expect(controller.company.value.bookmarkCount, 12);
    });

    test('counts from what the server said, not from a later tap', () async {
      // Bookmarked in the list, whose count is from before that.
      final listed = _fromList.copyWith(bookmarkCount: 12);
      await service.toggleBookmark(listed, offerAlert: false);
      final controller = Get.put(open(listed));
      addTearDown(Get.reset);

      await controller.toggleBookmark();

      expect(controller.company.value.isBookmarked, isFalse);
      expect(controller.company.value.bookmarkCount, 12);
    });

    test('leaves an unknown count unknown', () async {
      final controller = open();

      await controller.toggleBookmark();

      expect(controller.company.value.isBookmarked, isTrue);
      expect(controller.company.value.bookmarkCount, isNull);
    });
  });
}
