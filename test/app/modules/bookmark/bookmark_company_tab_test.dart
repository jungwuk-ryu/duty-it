import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Auth extends AuthService {
  _Auth(this.signedIn);
  final bool signedIn;

  @override
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => signedIn;
}

class _Bookmarks extends BookmarkViewController {
  @override
  // Load explicitly so each test controls the responses.
  // ignore: must_call_super
  void onInit() {}
}

class _Api extends ApiClient {
  @override
  void onInit() {}

  final responses = <FutureOr<RequestResult<List<Company>>>>[];
  var reads = 0;
  var alertReads = 0;

  @override
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() async {
    reads++;
    return await responses.removeAt(0);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async {
    alertReads++;
    return RequestSuccess(const []);
  }
}

const _sejong = Company(id: 1, name: '세종 병원');
const _icu = Company(id: 2, name: 'ICU Care Center', isBookmarked: true);
const _asan = Company(id: 3, name: '서울아산병원');

void main() {
  late _Api api;
  late CompanyService service;
  late BookmarkViewController controller;

  void start({bool signedIn = true}) {
    Get.put<AuthService>(_Auth(signedIn));
    api = Get.put<ApiClient>(_Api()) as _Api;
    service = Get.put(
      CompanyService(api: () => api, currentUid: () => 'nurse-a'),
    );
    controller = _Bookmarks()..selectedTab = BookmarkContentTab.company;
  }

  setUp(() {
    Get.reset();
    Get.testMode = true;
  });
  tearDown(() {
    if (!controller.isClosed) controller.onClose();
    Get.reset();
  });

  List<int> ids(List<Company> companies) => [
    for (final company in companies) company.id,
  ];

  test(
    'bookmarked companies load as bookmarked, whatever the server says of each',
    () async {
      start();
      api.responses.add(RequestSuccess([_sejong, _icu]));

      await controller.fetchCompanies();

      expect(ids(controller.companies), [1, 2]);
      expect(controller.companies.every((c) => c.isBookmarked), isTrue);
      expect(service.isBookmarked(const Company(id: 1)), isTrue);
      expect(api.alertReads, 1);
      expect(controller.isLoadingCompanies.value, isFalse);
      expect(controller.hasCompanyError.value, isFalse);
    },
  );

  test('a bookmark changed while the list loads is not undone by it', () async {
    start();
    final answer = Completer<RequestResult<List<Company>>>();
    api.responses.add(answer.future);

    final load = controller.fetchCompanies();
    // While the server answers, one is let go and another bookmarked.
    controller.applyCompanyBookmark((company: _sejong, isBookmarked: false));
    controller.applyCompanyBookmark((company: _asan, isBookmarked: true));
    answer.complete(RequestSuccess([_sejong, _icu]));
    await load;

    expect(ids(controller.companies), [3, 2]);
  });

  test('a failed load says so, and trying again loads the list', () async {
    start();
    api.responses.addAll([RequestFail(null), RequestSuccess([_sejong])]);

    await controller.fetchCompanies();
    expect(controller.hasCompanyError.value, isTrue);
    expect(controller.isLoadingCompanies.value, isFalse);
    expect(controller.companies, isEmpty);

    await controller.fetchCompanies();
    expect(controller.hasCompanyError.value, isFalse);
    expect(ids(controller.companies), [1]);
  });

  test('only the latest load is shown', () async {
    start();
    final slow = Completer<RequestResult<List<Company>>>();
    api.responses.addAll([slow.future, RequestSuccess([_asan])]);

    final first = controller.fetchCompanies();
    await controller.fetchCompanies();
    slow.complete(RequestSuccess([_sejong]));
    await first;

    expect(ids(controller.companies), [3]);
    expect(controller.isLoadingCompanies.value, isFalse);
  });

  test('a guest loads nothing', () async {
    start(signedIn: false);

    await controller.fetchCompanies();

    expect(api.reads, 0);
    expect(controller.isLoadingCompanies.value, isFalse);
  });

  test('the search filters by name, ignoring spacing and case', () async {
    start();
    api.responses.add(RequestSuccess([_sejong, _icu, _asan]));
    await controller.fetchCompanies();

    controller.searchQuery.value = '세종병원';
    expect(ids(controller.visibleCompanies), [1]);

    controller.searchQuery.value = 'icu care';
    expect(ids(controller.visibleCompanies), [2]);

    controller.searchQuery.value = '병원';
    expect(ids(controller.visibleCompanies), [1, 3]);

    controller.searchQuery.value = '';
    expect(ids(controller.visibleCompanies), [1, 2, 3]);
  });

  test(
    'a company bookmarked elsewhere joins the top, and one let go leaves',
    () async {
      start();
      api.responses.add(RequestSuccess([_sejong]));
      await controller.fetchCompanies();

      controller.applyCompanyBookmark((company: _asan, isBookmarked: true));
      expect(ids(controller.companies), [3, 1]);
      expect(controller.companies.first.isBookmarked, isTrue);

      controller.applyCompanyBookmark((company: _sejong, isBookmarked: true));
      expect(ids(controller.companies), [3, 1]);

      controller.applyCompanyBookmark((company: _sejong, isBookmarked: false));
      expect(ids(controller.companies), [3]);
    },
  );

  test(
    'before the list loads, a new bookmark waits for it rather than showing alone',
    () async {
      start();

      controller.applyCompanyBookmark((company: _asan, isBookmarked: true));

      expect(controller.companies, isEmpty);
    },
  );
}
