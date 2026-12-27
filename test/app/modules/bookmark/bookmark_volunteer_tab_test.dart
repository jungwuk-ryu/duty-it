import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/views/bookmark_view.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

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

/// The tabs' controller, without the services it readies once shown.
class _Main extends MainViewController {
  @override
  // ignore: must_call_super
  void onReady() {}
}

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  @override
  // ignore: must_call_super
  void onInit() {}

  final responses = <FutureOr<RequestResult<VolunteerProgramPage>>>[];
  final cursors = <String?>[];

  @override
  Future<RequestResult<VolunteerProgramPage>> getVolunteerBookmarks({
    String? cursor,
    int size = 50,
  }) async {
    cursors.add(cursor);
    return await responses.removeAt(0);
  }
}

VolunteerProgram _program(
  int id,
  String title, {
  String organization = '기관',
  VolunteerStatus status = VolunteerStatus.open,
  bool isBookmarked = true,
  String? summary,
}) => VolunteerProgram(
  id: id,
  title: title,
  organization: VolunteerOrganizationRef(id: 1, name: organization),
  category: VolunteerCategory.nursing,
  status: status,
  isBookmarked: isBookmarked,
  summary: summary,
);

RequestSuccess<VolunteerProgramPage> _page(
  List<VolunteerProgram> programs, {
  String? next,
}) => RequestSuccess(
  VolunteerProgramPage(
    programs: programs,
    pageInfo: CursorPageInfo(
      hasNext: next != null,
      nextCursor: next,
      pageSize: programs.length,
    ),
  ),
);

final _clinic = _program(1, '무료 진료소 간호 봉사', organization: '서울 무료진료소');
final _camp = _program(2, '건강 캠페인 혈압 측정', organization: '대한적십자사');
final _closed = _program(
  3,
  '요양원 말벗 봉사',
  organization: '해맑은 요양원',
  status: VolunteerStatus.closed,
);

void main() {
  late _Api api;
  late BookmarkViewController controller;

  void start({bool signedIn = true}) {
    Get.put<AuthService>(_Auth(signedIn));
    api = Get.put<ApiClient>(_Api()) as _Api;
    controller = _Bookmarks();
  }

  setUp(() {
    Get.reset();
    Get.testMode = true;
  });
  tearDown(() {
    if (!controller.isClosed) controller.onClose();
    Get.reset();
  });

  List<int> ids(List<Rx<VolunteerProgram>> programs) => [
    for (final programRx in programs) programRx.value.id,
  ];

  test('every page of bookmarks loads at once, each shown once', () async {
    start();
    api.responses.addAll([
      _page([_clinic, _camp], next: 'c1'),
      _page([_camp, _closed.copyWith(isBookmarked: false)]),
    ]);

    await controller.fetchVolunteerBookmarks();

    expect(api.cursors, [null, 'c1']);
    expect(ids(controller.volunteerPrograms), [1, 2, 3]);
    // Bookmarked, whatever the answer says of each.
    expect(
      controller.volunteerPrograms.every((p) => p.value.isBookmarked),
      isTrue,
    );
    expect(controller.isLoadingVolunteers.value, isFalse);
    expect(controller.hasVolunteerError.value, isFalse);
  });

  test('a cursor that does not move ends the loading', () async {
    start();
    api.responses.addAll([
      _page([_clinic], next: 'c1'),
      _page([_camp], next: 'c1'),
    ]);

    await controller.fetchVolunteerBookmarks();

    expect(api.cursors, [null, 'c1']);
    expect(ids(controller.volunteerPrograms), [1, 2]);
  });

  test(
    'a cycle must not replace an existing list with a partial one',
    () async {
      start();
      api.responses.addAll([
        _page([_clinic, _camp, _closed]),
        _page([_clinic], next: 'a'),
        _page([_camp], next: 'b'),
        _page([_clinic], next: 'a'),
      ]);
      await controller.fetchVolunteerBookmarks();
      await controller.fetchVolunteerBookmarks();
      expect(api.cursors, [null, null, 'a', 'b']);
      expect(controller.hasVolunteerError.value, isTrue);
      expect(ids(controller.volunteerPrograms), [1, 2, 3]);
    },
  );

  test('a program saved again during a refresh stays saved', () async {
    start();
    final pending = Completer<RequestResult<VolunteerProgramPage>>();
    api.responses.add(pending.future);
    final loading = controller.fetchVolunteerBookmarks();
    controller.applyVolunteerBookmark(1, false);
    controller.applyVolunteerBookmark(1, true);
    pending.complete(_page([_clinic]));
    await loading;
    expect(ids(controller.volunteerPrograms), [1]);
  });

  test('a failed load says so, and trying again loads the list', () async {
    start();
    api.responses.addAll([
      RequestFail(null),
      _page([_clinic]),
    ]);

    await controller.fetchVolunteerBookmarks();
    expect(controller.hasVolunteerError.value, isTrue);
    expect(controller.isLoadingVolunteers.value, isFalse);
    expect(controller.volunteerPrograms, isEmpty);

    await controller.fetchVolunteerBookmarks();
    expect(controller.hasVolunteerError.value, isFalse);
    expect(ids(controller.volunteerPrograms), [1]);
  });

  test('only the latest load is shown', () async {
    start();
    final slow = Completer<RequestResult<VolunteerProgramPage>>();
    api.responses.addAll([
      slow.future,
      _page([_camp]),
    ]);

    final first = controller.fetchVolunteerBookmarks();
    await controller.fetchVolunteerBookmarks();
    slow.complete(_page([_clinic]));
    await first;

    expect(ids(controller.volunteerPrograms), [2]);
    expect(controller.isLoadingVolunteers.value, isFalse);
  });

  test('a guest loads nothing', () async {
    start(signedIn: false);

    await controller.fetchVolunteerBookmarks();

    expect(api.cursors, isEmpty);
  });

  test(
    'the search finds a title or an organization, ignoring spacing',
    () async {
      start();
      api.responses.add(_page([_clinic, _camp, _closed]));
      await controller.fetchVolunteerBookmarks();

      controller.searchQuery.value = '혈압측정';
      expect(ids(controller.visibleVolunteerPrograms), [2]);

      controller.searchQuery.value = '요양원';
      expect(ids(controller.visibleVolunteerPrograms), [3]);

      controller.searchQuery.value = '봉사';
      expect(ids(controller.visibleVolunteerPrograms), [1, 3]);

      controller.searchQuery.value = '';
      expect(ids(controller.visibleVolunteerPrograms), [1, 2, 3]);
      // The search never asks the server again.
      expect(api.cursors, [null]);
    },
  );

  test('a program let go anywhere leaves the list', () async {
    start();
    api.responses.add(_page([_clinic, _camp]));
    await controller.fetchVolunteerBookmarks();

    controller.applyVolunteerBookmark(1, false);

    expect(ids(controller.volunteerPrograms), [2]);
  });

  test('a program let go on another screen leaves the tab too', () async {
    start();
    Get.put<BookmarkViewController>(controller);
    api.responses.add(_page([_clinic, _camp]));
    await controller.fetchVolunteerBookmarks();

    BookmarkSync.volunteer(2, false);

    expect(ids(controller.volunteerPrograms), [1]);
  });

  test('a program let go while the list loads stays gone', () async {
    start();
    final answer = Completer<RequestResult<VolunteerProgramPage>>();
    api.responses.add(answer.future);

    final load = controller.fetchVolunteerBookmarks();
    controller.applyVolunteerBookmark(1, false);
    answer.complete(_page([_clinic, _camp]));
    await load;

    expect(ids(controller.volunteerPrograms), [2]);
  });

  for (final dark in [false, true]) {
    testWidgets('the tab lists the programs and their states (dark $dark)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(402, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      start();
      Get.put<BookmarkViewController>(controller);
      Get.put<MainViewController>(_Main());
      controller.selectedTab = BookmarkContentTab.volunteer;
      api.responses.add(_page([_clinic, _camp, _closed]));
      await controller.fetchVolunteerBookmarks();

      await tester.pumpWidget(
        GetMaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: const Scaffold(body: BookmarkView()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(findText('무료 진료소 간호 봉사'), findsOneWidget);
      expect(findText('건강 캠페인 혈압 측정'), findsOneWidget);
      // Those that are over come after the others, under a header.
      final over = tester.getTopLeft(find.text('마감된 봉사 1개')).dy;
      expect(tester.getTopLeft(findText('건강 캠페인 혈압 측정')).dy, lessThan(over));
      expect(tester.getTopLeft(findText('요양원 말벗 봉사')).dy, greaterThan(over));
    });
  }

  testWidgets('a program found by its title leads with it', (tester) async {
    tester.view.physicalSize = const Size(402, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    start();
    Get.put<BookmarkViewController>(controller);
    Get.put<MainViewController>(_Main());
    controller.selectedTab = BookmarkContentTab.volunteer;
    api.responses.add(
      _page([_program(1, '무료 진료소 간호 봉사', summary: '혈압을 재고 건강 상담을 도와요')]),
    );
    await controller.fetchVolunteerBookmarks();
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: BookmarkView()),
      ),
    );
    await tester.pumpAndSettle();
    expect(findText('혈압을 재고 건강 상담을 도와요'), findsOneWidget);
    expect(findText('무료 진료소 간호 봉사'), findsNothing);

    controller.searchQuery.value = '간호';
    // Past the wait before a search is logged.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(findText('무료 진료소 간호 봉사'), findsOneWidget);
  });

  test('the tab has no filter to open or reset', () {
    start();
    controller.selectedTab = BookmarkContentTab.volunteer;

    expect(controller.isVolunteerTab, isTrue);
    controller.openCurrentFilterPage();
    controller.resetCurrentFilter();
    expect(Get.routing.current, isNot('/search-filter'));
  });
}
