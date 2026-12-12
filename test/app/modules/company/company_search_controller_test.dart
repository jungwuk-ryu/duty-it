// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/modules/company/controllers/company_search_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:get/get.dart';

typedef _Call = ({String? keyword, int page});

/// The server, for what the search leaves to the company service.
class _Api extends ApiClient {
  @override
  void onInit() {}

  final bookmarks = <int>{};

  @override
  Future<RequestResult<bool>> toggleCompanyBookmark(int companyId) async {
    final now = !bookmarks.contains(companyId);
    if (now) {
      bookmarks.add(companyId);
    } else {
      bookmarks.remove(companyId);
    }
    return RequestSuccess(now);
  }

  @override
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async => RequestSuccess(const []);
}

/// The company search, answering each request when the test says.
class _Search {
  final calls = <_Call>[];
  final _answers = <Completer<RequestResult<CompanyPage>>>[];

  Future<RequestResult<CompanyPage>> call({
    String? keyword,
    int page = 0,
    int size = 20,
  }) {
    calls.add((keyword: keyword, page: page));
    final answer = Completer<RequestResult<CompanyPage>>();
    _answers.add(answer);
    return answer.future;
  }

  void answer(int call, RequestResult<CompanyPage> result) =>
      _answers[call].complete(result);
}

RequestResult<CompanyPage> _page(
  List<int> ids, {
  bool hasNext = false,
  int? total,
  Set<int> bookmarked = const {},
}) => RequestSuccess(
  CompanyPage(
    companies: [
      for (final id in ids)
        Company(id: id, name: '회사 $id', isBookmarked: bookmarked.contains(id)),
    ],
    hasNext: hasNext,
    total: total ?? ids.length,
  ),
);

List<int> _shown(CompanySearchController controller) => [
  for (final company in controller.state.items ?? const <Company>[])
    company.id,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const logEventChannel =
      'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';
  final searches = <Object?>[];

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(logEventChannel, (message) async {
          searches.add(
            const StandardMessageCodec().decodeMessage(message),
          );
          return const StandardMessageCodec().encodeMessage([null]);
        });
  });
  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(logEventChannel, null);
  });

  late _Search search;
  late CompanyService service;

  setUp(() {
    Get.testMode = true;
    searches.clear();
    search = _Search();
    Get.put<ApiClient>(_Api());
    // A bookmark tapped gives a light tap back.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    service = Get.put(
      CompanyService(currentUid: () => 'nurse-a', log: (_, _) {}),
      permanent: true,
    );
  });
  tearDown(Get.reset);

  // Opened in the test, so its timers and requests run on the test's clock.
  CompanySearchController open() =>
      Get.put(CompanySearchController(search: search.call));

  testWidgets('opens on the companies hiring most', (tester) async {
    final controller = open();
    expect(search.calls, [(keyword: null, page: 0)]);
    expect(controller.isBrowsing, isTrue);
    expect(controller.state.isLoading, isTrue);

    search.answer(0, _page([1, 2], hasNext: true, total: 40, bookmarked: {2}));
    await tester.pump();

    expect(_shown(controller), [1, 2]);
    expect(controller.state.hasNextPage, isTrue);
    expect(controller.total.value, 40);
    // The service now knows what the server said of each bookmark.
    expect(service.isBookmarked(const Company(id: 2)), isTrue);
    expect(service.isBookmarked(const Company(id: 1)), isFalse);
  });

  testWidgets('pages on, leaving out a company already shown', (
    tester,
  ) async {
    final controller = open();
    search.answer(0, _page([1, 2], hasNext: true));
    await tester.pump();

    unawaited(controller.fetchNextPage());
    // Asking again while the page loads changes nothing.
    unawaited(controller.fetchNextPage());
    expect(search.calls, [
      (keyword: null, page: 0),
      (keyword: null, page: 1),
    ]);

    search.answer(1, _page([2, 3]));
    await tester.pump();
    expect(_shown(controller), [1, 2, 3]);
    expect(controller.state.hasNextPage, isFalse);

    await controller.fetchNextPage();
    expect(search.calls, hasLength(2));
  });

  testWidgets('searches once the user stops typing', (tester) async {
    final controller = open();
    search.answer(0, _page([1, 2]));
    await tester.pump();

    controller.searchController.text = '한';
    await tester.pump(const Duration(milliseconds: 100));
    controller.searchController.text = ' 한빛 ';
    await tester.pump(const Duration(milliseconds: 299));
    expect(search.calls, hasLength(1));

    await tester.pump(const Duration(milliseconds: 1));
    expect(search.calls.last, (keyword: '한빛', page: 0));
    expect(controller.isBrowsing, isFalse);
    // The browsing list is gone while the search runs.
    expect(_shown(controller), isEmpty);
    expect(controller.total.value, isNull);

    search.answer(1, _page([9], total: 1));
    await tester.pump();
    expect(_shown(controller), [9]);
    expect(controller.total.value, 1);
    expect(searches, isNotEmpty);
  });

  testWidgets('drops an answer to a search the user has moved on from', (
    tester,
  ) async {
    final controller = open();
    search.answer(0, _page([1]));
    await tester.pump();

    controller.searchController.text = '한빛';
    await tester.pump(controller.debounceTime);
    controller.searchController.text = '새빛';
    await tester.pump(controller.debounceTime);
    expect(search.calls.skip(1).map((call) => call.keyword), ['한빛', '새빛']);

    search.answer(2, _page([20]));
    await tester.pump();
    search.answer(1, _page([10]));
    await tester.pump();

    expect(_shown(controller), [20]);
  });

  testWidgets('shows a failed page and tries it again', (tester) async {
    final controller = open();
    search.answer(0, _page([1], hasNext: true));
    await tester.pump();

    unawaited(controller.fetchNextPage());
    search.answer(1, RequestFail(null));
    await tester.pump();
    expect(controller.state.error, isNotNull);
    expect(_shown(controller), [1]);

    // Scrolling on does not retry by itself.
    await controller.fetchNextPage();
    expect(search.calls, hasLength(2));

    unawaited(controller.retry());
    expect(search.calls.last, (keyword: null, page: 1));
    expect(controller.state.error, isNull);
    search.answer(2, _page([2]));
    await tester.pump();
    expect(_shown(controller), [1, 2]);
  });

  testWidgets(
    'an answer asked for before a bookmark changed does not undo it',
    (tester) async {
      final controller = open();
      // Bookmarked on the company's page while the list was on its way.
      await service.toggleBookmark(
        const Company(id: 2, name: '회사 2'),
        offerAlert: false,
      );
      search.answer(0, _page([1, 2]));
      await tester.pump();

      expect(_shown(controller), [1, 2]);
      expect(service.isBookmarked(const Company(id: 2)), isTrue);
      expect(service.isBookmarked(const Company(id: 1)), isFalse);
    },
  );

  testWidgets('pulling to refresh starts from the first page', (tester) async {
    final controller = open();
    search.answer(0, _page([1, 2], hasNext: true));
    await tester.pump();

    unawaited(controller.refreshResults());
    expect(search.calls.last, (keyword: null, page: 0));
    search.answer(1, _page([3]));
    await tester.pump();

    expect(_shown(controller), [3]);
  });
}
