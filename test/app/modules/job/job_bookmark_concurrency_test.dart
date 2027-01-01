import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Auth extends AuthService {
  final profile = Completer<AppUser?>();
  int loads = 0;

  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => true;
  @override
  Future<AppUser?> ensureAppUserLoaded() {
    loads++;
    return profile.future;
  }
}

class _Api extends ApiClient {
  final calls = <int>[];
  final responses = <Completer<RequestResult<bool>>>[];
  final details = <Completer<RequestResult<JobPosting>>>[];

  @override
  void onInit() {}

  @override
  Future<RequestResult<JobPosting>> getJobPostingDetail(int id) {
    final response = Completer<RequestResult<JobPosting>>();
    details.add(response);
    return response.future;
  }

  @override
  Future<RequestResult<bool>> toggleJobBookmark(int id) {
    calls.add(id);
    final response = Completer<RequestResult<bool>>();
    responses.add(response);
    return response.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  test(
    'menu and bottom bar cannot toggle the same job twice in flight',
    () async {
      final auth = Get.put<AuthService>(_Auth()) as _Auth;
      final api = Get.put<ApiClient>(_Api()) as _Api;
      final controller = JobViewController();
      final job = const JobPosting(id: 7).obs;
      final other = const JobPosting(id: 8).obs;

      final first = controller.onBookmarkButtonClick(job);
      await controller.onBookmarkButtonClick(job);
      // Another Rx of the same posting must share the guard too.
      await controller.onBookmarkButtonClick(const JobPosting(id: 7).obs);
      final independent = controller.onBookmarkButtonClick(other);
      expect(auth.loads, 2);

      auth.profile.complete(const AppUser(id: 1));
      await Future<void>.delayed(Duration.zero);
      expect(api.calls, [7, 8]);
      await controller.onBookmarkButtonClick(job);
      expect(api.calls, [7, 8]);

      api.responses[0].complete(RequestSuccess(true));
      api.responses[1].complete(RequestSuccess(true));
      await Future.wait([first, independent]);
      expect(job.value.isBookmarked, isTrue);

      final next = controller.onBookmarkButtonClick(job);
      await Future<void>.delayed(Duration.zero);
      expect(api.calls, [7, 8, 7]);
      api.responses[2].complete(RequestSuccess(false));
      await next;
      expect(job.value.isBookmarked, isFalse);
    },
  );

  group('a bookmark toggled while the detail loads', () {
    const listCopy = JobPosting(id: 7, title: '목록');
    const detail = JobPosting(id: 7, title: '상세', jobCont: '본문');

    test('a public detail cannot clear or invert a saved job', () async {
      final auth = Get.put<AuthService>(_Auth()) as _Auth;
      final api = Get.put<ApiClient>(_Api()) as _Api;
      auth.profile.complete(const AppUser(id: 1));
      final screen = JobDetailViewController()
        ..jobRx = listCopy.copyWith(isBookmarked: true).obs;
      final jobs = JobViewController();
      final load = screen.loadJobDetail();
      api.details.single.complete(RequestSuccess(detail, guestFallback: true));
      await load;
      expect(screen.job.title, '상세');
      expect(screen.job.isBookmarked, isTrue);
      await jobs.onBookmarkButtonClick(screen.jobRx);
      expect(api.calls, isEmpty);
      final refresh = screen.loadJobDetail();
      api.details.last.complete(
        RequestSuccess(detail.copyWith(isBookmarked: true)),
      );
      await refresh;
      final toggle = jobs.onBookmarkButtonClick(screen.jobRx);
      await pumpEventQueue();
      expect(api.calls, [7]);
      api.responses.single.complete(RequestSuccess(false));
      await toggle;
      expect(screen.job.isBookmarked, isFalse);
    });

    test('keeps the newer bookmark over a stale detail response', () async {
      final auth = Get.put<AuthService>(_Auth()) as _Auth;
      final api = Get.put<ApiClient>(_Api()) as _Api;
      auth.profile.complete(const AppUser(id: 1));
      final screen = JobDetailViewController()..jobRx = listCopy.obs;

      final load = screen.loadJobDetail();
      final toggle = JobViewController().onBookmarkButtonClick(screen.jobRx);
      await Future<void>.delayed(Duration.zero);
      api.responses.single.complete(RequestSuccess(true));
      await toggle;
      // The server answered the detail request before the bookmark.
      api.details.single.complete(RequestSuccess(detail));
      await load;

      expect(screen.job.isBookmarked, isTrue);
      expect(screen.job.jobCont, '본문');
    });

    test('keeps the loaded detail when the bookmark resolves later', () async {
      final auth = Get.put<AuthService>(_Auth()) as _Auth;
      final api = Get.put<ApiClient>(_Api()) as _Api;
      auth.profile.complete(const AppUser(id: 1));
      final screen = JobDetailViewController()..jobRx = listCopy.obs;

      final load = screen.loadJobDetail();
      final toggle = JobViewController().onBookmarkButtonClick(screen.jobRx);
      await Future<void>.delayed(Duration.zero);
      api.details.single.complete(RequestSuccess(detail));
      await load;
      expect(screen.job.isBookmarked, isTrue);
      api.responses.single.complete(RequestSuccess(true));
      await toggle;

      expect(screen.job.title, '상세');
      expect(screen.job.jobCont, '본문');
      expect(screen.job.isBookmarked, isTrue);
    });
  });
}
