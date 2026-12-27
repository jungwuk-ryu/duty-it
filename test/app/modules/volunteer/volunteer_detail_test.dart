import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/models/volunteer_program_detail.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_detail_controller.dart';
import 'package:duty_it/app/modules/volunteer/views/volunteer_detail_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_content_service.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_volunteer_server.dart';

class _Analytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logSelectContent({
    required String contentType,
    required String itemId,
    Map<String, Object>? parameters,
    AnalyticsCallOptions? callOptions,
  }) async {}

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => true;
}

class _Content extends EventContentService {
  @override
  Future<EventContentResult> fetch(int eventId) async =>
      const EventContentResult.unavailable();

  @override
  void close() {}
}

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  final details = <Completer<RequestResult<VolunteerProgramDetail>>>[];
  final bookmarks = <Completer<RequestResult<bool>>>[];

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<VolunteerProgramDetail>> getVolunteerDetail(int id) {
    final response = Completer<RequestResult<VolunteerProgramDetail>>();
    details.add(response);
    return response.future;
  }

  @override
  Future<RequestResult<bool>> toggleVolunteerBookmark(int programId) {
    final response = Completer<RequestResult<bool>>();
    bookmarks.add(response);
    return response.future;
  }
}

VolunteerProgram _program({
  int id = 7,
  VolunteerStatus status = VolunteerStatus.open,
  bool isBookmarked = false,
  String? thumbnail,
  List<VolunteerSource> sources = const [
    VolunteerSource.v1365,
    VolunteerSource.vms,
  ],
}) => VolunteerProgram(
  id: id,
  thumbnail: thumbnail,
  title: '서울대학교병원 병동 환자 이송 보조 봉사',
  organization: const VolunteerOrganizationRef(id: 3, name: '서울대학교병원'),
  category: VolunteerCategory.medicalSite,
  status: status,
  region: WorkRegion.seoul,
  sigungu: '종로구',
  place: '서울대학교병원 본관',
  recruitStartDate: DateTime.utc(2026, 12, 1),
  recruitEndDate: DateTime.utc(2027, 1, 20),
  activityStartDate: DateTime.utc(2027, 1, 5),
  activityEndDate: DateTime.utc(2027, 2, 27),
  weekdays: const [Weekday.tuesday, Weekday.thursday],
  recruitCount: 12,
  appliedCount: 4,
  openSessionCount: 2,
  tags: const [VolunteerTag.studentWelcome, VolunteerTag.patientContact],
  eligibleFor: const [
    VolunteerEligibility.all,
    VolunteerEligibility.nursingStudent,
    VolunteerEligibility.nurse,
  ],
  sources: sources,
  isBookmarked: isBookmarked,
);

VolunteerSession _session({
  String id = '1',
  VolunteerStatus status = VolunteerStatus.open,
  String applyUrl = 'https://www.1365.go.kr/vols/P9210/partcptn/timeCptn.do',
  VolunteerSource source = VolunteerSource.v1365,
  DateTime? start,
}) => VolunteerSession(
  source: source,
  sourceId: id,
  title: '병동 환자 이송 보조 ($id차)',
  status: status,
  applyUrl: applyUrl,
  recruitEndDate: DateTime.utc(2027, 1, 20),
  activityStartDate: start ?? DateTime.utc(2027, 1, 5),
  activityEndDate: start ?? DateTime.utc(2027, 1, 5),
  activityStartTime: '09:00',
  activityEndTime: '12:00',
  scheduleText: '매주 화·목',
  place: '본관 3층',
  recruitCount: 6,
);

VolunteerProgramDetail _detail({
  VolunteerProgram? program,
  List<VolunteerSession>? sessions,
  Event? event,
  String? content,
  VolunteerAiSummary? ai = const VolunteerAiSummary(
    summary: '외래·병동에서 환자 이송과 안내를 돕는 봉사예요.',
    details: '## 하는 일\n- 휠체어 이송 보조\n- **외래 안내**\n\n1. 오리엔테이션\n2. 현장 활동',
    eligibilityEvidence: '간호학과 재학생 우대',
  ),
}) => VolunteerProgramDetail(
  program: program ?? _program(),
  address: '서울 종로구 대학로 101',
  phone: '02-2072-2114',
  content: content ?? List.filled(12, '환자 이송과 외래 안내를 돕는 봉사입니다.').join('\n'),
  contentTruncated: true,
  requirements: '봉사 전 감염 교육 이수',
  targetGroup: '입원 환자',
  preTraining: '첫 활동 전 1시간 교육',
  minAge: 18,
  gender: '무관',
  ai: ai,
  sessions:
      sessions ??
      [
        _session(),
        _session(id: '2', start: DateTime.utc(2027, 1, 12)),
        _session(id: '3', status: VolunteerStatus.closed),
      ],
  event: event,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<AuthService>(_Auth());
    api = _Api();
    Get.put<ApiClient>(api);
  });
  tearDown(Get.reset);

  // Each page has its own controller, as the route gives it.
  var pages = 0;
  VolunteerDetailController page({
    VolunteerProgram? program,
    VolunteerProgramDetail? detail,
  }) => Get.put(
    VolunteerDetailController(
      programRx: (program ?? _program()).obs,
      detail: detail,
      contentService: _Content(),
      analytics: _Analytics(),
    ),
    tag: '${pages++}',
  );

  group('opening', () {
    test('a list shares its copy; an alert gives the program or its id', () {
      final programRx = _program().obs;
      expect(
        VolunteerDetailController.fromArguments({'programRx': programRx})!
            .programRx,
        same(programRx),
      );
      expect(
        VolunteerDetailController.fromArguments({'program': _program(id: 9)})!
            .program
            .id,
        9,
      );
      final byId = VolunteerDetailController.fromArguments({'programId': 11})!;
      expect(byId.program.id, 11);
      expect(byId.hasProgram.value, isFalse);
      expect(VolunteerDetailController.fromArguments({'programId': 0}), isNull);
      expect(VolunteerDetailController.fromArguments(null), isNull);
    });

    testWidgets('a program opened from its organization leads back to it', (
      tester,
    ) async {
      await tester.pumpWidget(
        GetMaterialApp(
          getPages: [
            GetPage(
              name: Routes.VOLUNTEER_ORGANIZATION,
              page: () => const Scaffold(body: Text('기관 페이지')),
            ),
          ],
          home: const Scaffold(body: Text('봉사 목록')),
        ),
      );

      // From a list, the organization opens over the program.
      VolunteerDetailController.fromArguments({'programRx': _program().obs})!
          .openOrganization();
      await tester.pumpAndSettle();
      expect(find.text('기관 페이지'), findsOneWidget);
      Get.back();
      await tester.pumpAndSettle();

      // From the organization's own page, it goes back there.
      Get.to(() => const Scaffold(body: Text('봉사 페이지')));
      await tester.pumpAndSettle();
      final fromOrganization = VolunteerDetailController.fromArguments({
        'programRx': _program().obs,
        'organizationContext': 3,
      })!;
      expect(fromOrganization.organizationContext, 3);
      fromOrganization.openOrganization();
      await tester.pumpAndSettle();
      expect(find.text('봉사 목록'), findsOneWidget);
      expect(find.text('기관 페이지'), findsNothing);
    });

    test('a page opened by id shows the program once it loads', () async {
      final controller = Get.put(
        VolunteerDetailController(
          programRx: VolunteerDetailController.fromArguments({'programId': 7})!
              .programRx,
          hasProgram: false,
          contentService: _Content(),
          analytics: _Analytics(),
        ),
      );
      expect(controller.isLoading.value, isTrue);
      api.details.single.complete(RequestSuccess(_detail()));
      await pumpEventQueue();
      expect(controller.hasProgram.value, isTrue);
      expect(controller.program.title, _program().title);
      expect(controller.isLoading.value, isFalse);
    });

    test('a taken-down program says so', () async {
      final controller = page();
      api.details.single.complete(
        RequestFail(Response<dynamic>(statusCode: 404)),
      );
      await pumpEventQueue();
      expect(controller.isGone.value, isTrue);
      expect(controller.loadFailed.value, isFalse);
      expect(controller.applyPlan, isA<VolunteerApplyNone>());
    });

    test('a bookmark changed while loading outlives the response', () async {
      final controller = page();
      controller.programRx.value = controller.program.copyWith(
        isBookmarked: true,
      );
      api.details.single.complete(
        RequestSuccess(_detail(program: _program(isBookmarked: false))),
      );
      await pumpEventQueue();
      expect(controller.program.isBookmarked, isTrue);
      expect(controller.detail!.program.isBookmarked, isTrue);
    });
  });

  group('the main button', () {
    test('waits for the links, then asks for a session among several', () {
      expect(page().applyPlan, isA<VolunteerApplyLoading>());
      final controller = page(detail: _detail());
      expect(controller.applyPlan, isA<VolunteerApplyChooseSession>());
      expect(controller.shareLink?.host, 'www.1365.go.kr');
    });

    test('leads straight to the only open session, naming its portal', () {
      final plan =
          page(
                detail: _detail(
                  sessions: [
                    _session(source: VolunteerSource.vms),
                    _session(id: '2', status: VolunteerStatus.closed),
                  ],
                ),
              ).applyPlan
              as VolunteerApplyLink;
      expect(plan.source, VolunteerSource.vms);
      expect(plan.viaOrganizer, isFalse);
    });

    test('opens the DU-IT event organizer when no portal takes it', () {
      final plan =
          page(
                detail: _detail(
                  sessions: const [],
                  event: const Event(id: 5, uri: 'https://example.com/apply'),
                ),
              ).applyPlan
              as VolunteerApplyLink;
      expect(plan.viaOrganizer, isTrue);
      expect(plan.url, 'https://example.com/apply');
    });

    test('falls back to a closed posting, then to nothing', () {
      final closedOnly = page(
        detail: _detail(sessions: [_session(status: VolunteerStatus.closed)]),
      );
      expect(closedOnly.applyPlan, isA<VolunteerApplyLink>());
      final unsafe = page(
        detail: _detail(sessions: [_session(applyUrl: 'javascript:alert(1)')]),
      );
      expect(unsafe.applyPlan, isA<VolunteerApplyNone>());
      expect(unsafe.shareLink, isNull);
    });
  });

  test('a bookmark saved elsewhere reaches every open page', () {
    final first = page();
    final second = page(program: _program(id: 8));
    VolunteerDetailController.applyBookmarkEverywhere(7, true);
    expect(first.program.isBookmarked, isTrue);
    expect(second.program.isBookmarked, isFalse);
  });

  for (final dark in [false, true]) {
    testWidgets('the page lays out every section (dark $dark)', (tester) async {
      tester.view.physicalSize = const Size(402, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = page(detail: _detail());
      await tester.pumpWidget(
        GetMaterialApp(
          theme: dark ? AppTheme.dark : AppTheme.light,
          home: VolunteerDetailView(controller: controller),
        ),
      );
      await tester.pump();

      expect(find.text(_program().title), findsOneWidget);
      expect(find.text('일정 안내'), findsOneWidget);
      expect(find.text('모집 회차'), findsOneWidget);
      expect(find.text('신청할 수 있는 회차 2개'), findsOneWidget);
      expect(find.text('신청할 회차 고르기'), findsOneWidget);
      expect(find.text('AI로 정리했어요'), findsOneWidget);
      expect(find.text('하는 일'), findsOneWidget);

      // A phone's width, tall enough to reach every section without
      // tapping under the bar the page scrolls beneath.
      await tester.tap(find.text('지난 모집 1개'));
      await tester.pumpAndSettle();
      expect(find.text('공고 보기'), findsOneWidget);

      expect(find.text('참여 조건'), findsOneWidget);
      expect(find.text('간호학생·간호사'), findsOneWidget);
      expect(find.text('18세 이상'), findsOneWidget);
      expect(find.text('전화하기'), findsOneWidget);
      expect(find.text('서울대학교병원'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a poster page reads in the poster\'s dark colors in light mode',
    (tester) async {
      Color colorOf(String text) =>
          tester.widget<Text>(find.text(text).first).style!.color!;
      final plain = page(detail: _detail());
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          home: VolunteerDetailView(controller: plain),
        ),
      );
      await tester.pump();
      expect(colorOf(_program().title), AppPalette.light.text);

      final poster = page(
        program: _program(thumbnail: 'https://example.com/poster.png'),
        detail: _detail(),
      );
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          home: VolunteerDetailView(
            key: const Key('poster'),
            controller: poster,
          ),
        ),
      );
      await tester.pump();
      expect(colorOf(_program().title), AppPalette.dark.text);
      expect(colorOf('서울대학교병원'), AppPalette.dark.muted);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the closing note names the page the action opens', (
    tester,
  ) async {
    bool notes(String page) => find
        .byWidgetPredicate(
          (widget) =>
              widget is Text &&
              (widget.data ?? '').replaceAll('\u2060', '') ==
                  '자세한 내용과 신청은 $page에서 확인해 주세요.',
        )
        .evaluate()
        .isNotEmpty;
    final program = _program(sources: const [VolunteerSource.duit]);
    final organizer = page(
      program: program,
      detail: _detail(
        program: program,
        sessions: const [],
        event: const Event(id: 5, uri: 'https://example.com/apply'),
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(home: VolunteerDetailView(controller: organizer)),
    );
    await tester.pump();
    expect(find.text('주최 페이지에서 자세히 보기'), findsOneWidget);
    expect(notes('주최 페이지'), isTrue);
    expect(notes('모집 페이지'), isFalse);
  });

  testWidgets('what an event does not say is not made up', (tester) async {
    tester.view.physicalSize = const Size(402, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The server has the event's last day for its deadline, and the hour that
    // it does not have in the morning.
    final program = volunteerProgram(
      7,
      sources: {VolunteerSource.duit},
      timeSlots: {VolunteerTimeSlot.morning},
      start: DateTime.utc(2027, 1, 1),
      end: DateTime.utc(2027, 12, 31),
      closes: DateTime.utc(2027, 12, 31),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: VolunteerDetailView(
          controller: page(
            program: program,
            detail: _detail(program: program, sessions: const []),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('모집 중'), findsOneWidget);
    expect(find.text('모집 공고에서 확인해 주세요'), findsOneWidget);
    expect(find.textContaining('D-'), findsNothing);
    expect(find.textContaining('오전'), findsNothing);
  });

  testWidgets('the organization card is a button to its page', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view.physicalSize = const Size(402, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: VolunteerDetailView(controller: page(detail: _detail())),
      ),
    );
    await tester.pump();
    expect(
      tester.getSemantics(find.textContaining('이 기관의 봉사 보기')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  testWidgets('a page opened by id shows progress, then the program', (
    tester,
  ) async {
    final controller = Get.put(
      VolunteerDetailController(
        programRx: VolunteerDetailController.fromArguments({'programId': 7})!
            .programRx,
        hasProgram: false,
        contentService: _Content(),
        analytics: _Analytics(),
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(home: VolunteerDetailView(controller: controller)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    api.details.single.complete(RequestSuccess(_detail()));
    await tester.pump();
    await tester.pump();
    expect(find.text(_program().title), findsOneWidget);
  });

  group('in the font of the app', () {
    setUpAll(
      () => (FontLoader(
        FontFamily.pretendard,
      )..addFont(rootBundle.load(Assets.fonts.pretendardRegular))).load(),
    );

    testWidgets('a text that shows whole does not offer to show more', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(402, 3200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final content = List.filled(9, '환자 이송과 외래 안내를 돕는 봉사입니다.').join(' ');
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          home: VolunteerDetailView(
            controller: page(detail: _detail(content: content)),
          ),
        ),
      );
      await tester.pump();

      expect(find.text(content), findsOneWidget);
      expect(find.text('더 보기'), findsNothing);
    });
  });
}
