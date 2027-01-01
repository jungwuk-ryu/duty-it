import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/widgets/deadline_section.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/candidacy_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/main_tabs.dart';
import '../../../helpers/shown_text.dart';

Event _event(
  int id,
  String title, {
  String? closes,
  String? opens,
  String type = 'EDUCATION',
}) => Event.fromJson({
  'id': id,
  'title': title,
  'eventType': type,
  'eventTypeName': '교육',
  'recruitmentStartAt': ?opens,
  'recruitmentEndAt': ?closes,
  'isBookmarked': true,
});

final _lecture = _event(1, '신규간호사 취업 특강', closes: '2026-12-29T18:00:00');
final _camp = _event(
  2,
  '간호대학생 겨울 캠프',
  opens: '2027-01-04T09:00:00',
  closes: '2027-01-08T23:59:00',
);
final _gana = postingOf(3, '가나대학교병원', until: '2026-12-30');
final _garam = postingOf(4, '가람대학교병원', until: '2027-01-01');
final _ieum = postingOf(5, '이음종합병원', until: '2027-01-05');

class _Events extends ApiClient {
  @override
  void onInit() {}

  @override
  Future<void> increaseViewCount(int eventId) async {}

  @override
  Future<RequestResult<EventDetail>> getEventDetail(int eventId) async =>
      RequestSuccess(
        EventDetail(event: _lecture, status: 'RECRUITING', viewCount: 0),
      );
}

/// What was handed to the page of a posting.
Object? _openedWith;

/// A phone at noon of the 29th of December on which [bookmarks] are known;
/// null while they are not.
Future<DutySpaceFixture> _open(
  WidgetTester tester, {
  DutyRole? role = DutyRole.student,
  List<Object>? bookmarks = const [],
  List<JobPosting> applied = const [],
  List<JobPosting> preparing = const [],
  bool isSignedIn = true,
  bool hasNewServer = false,
  double textScale = 1,
}) async {
  final duty = await openCandidacies(
    tester,
    applied: applied,
    preparing: preparing,
  );
  duty.hasNewServer = hasNewServer;
  duty.store.saveSettings(DutySpaceSettings(role: role));
  final service = Get.put<HomeWidgetService>(
    HomeWidgetService(
      platform: HomeWidgetPlatform(platform: TargetPlatform.macOS),
      auth: FakeFirebaseAuth(),
    ),
  );
  final now = duty.now.seoulInstant;
  if (!isSignedIn) {
    service.schedule.value = WidgetSchedule.signedOut(now: now);
  } else if (bookmarks != null) {
    service.schedule.value = WidgetSchedule.of([
      for (final it in bookmarks)
        it is Event
            ? WidgetScheduleItem.fromEvent(it)
            : WidgetScheduleItem.fromJob(it as JobPosting),
    ], now: now);
  }
  _openedWith = null;
  await pumpDutyPage(
    tester,
    const Scaffold(body: SingleChildScrollView(child: DeadlineSection())),
    textScale: textScale,
    routes: [
      GetPage(name: '/login', page: () => const Text('로그인 화면')),
      GetPage(
        name: '/notification-settings',
        page: () => const Text('알림 설정 화면'),
      ),
      GetPage(
        name: '/job-detail',
        page: () {
          _openedWith = Get.arguments;
          return const Text('공고 화면');
        },
      ),
    ],
  );
  return duty;
}

/// The deadlines from top to bottom, but for their titles.
List<String> _shown(WidgetTester tester) {
  final titles = {
    for (final it in [_lecture, _camp]) AppUtils.keepWords(it.title),
    for (final it in [_gana, _garam, _ieum]) AppUtils.keepWords(it.title),
  };
  final list = tester
      .widgetList<Text>(
        find.descendant(
          of: find.byWidgetPredicate((it) => it.key is ValueKey<(bool, int)>),
          matching: find.byType(Text),
        ),
      )
      .map((it) => it.data!)
      .where((it) => !titles.contains(it))
      .toList();
  return [
    for (var at = 0; at < list.length; at += 3)
      list.sublist(at, at + 3).join(' '),
  ];
}

void main() {
  mockAnalytics();

  testWidgets('counts down to what closes next', (tester) async {
    await _open(tester, bookmarks: [_ieum, _camp, _garam, _lecture, _gana]);
    expect(find.text('다가오는 마감'), findsOneWidget);
    expect(find.text('5개'), findsOneWidget);
    expect(_shown(tester), [
      '오늘 12/29 화 교육 · 모집 마감 18:00',
      '내일 12/30 수 가나대학교병원 · 채용 마감',
      'D-3 1/1 금 가람대학교병원 · 채용 마감',
    ]);

    await tester.tap(find.text('2개 더 보기'));
    await tester.pumpAndSettle();
    expect(find.textContaining('더 보기'), findsNothing);
    expect(_shown(tester).skip(3), [
      'D-7 1/5 화 이음종합병원 · 채용 마감',
      // It takes no applications yet.
      'D-10 1/8 금 교육 · 1월 4일 09:00부터 모집',
    ]);
    closeDutySpace();
  });

  testWidgets('shows a fourth rather than a button for it', (tester) async {
    await _open(tester, bookmarks: [_ieum, _garam, _lecture, _gana]);
    expect(_shown(tester), hasLength(4));
    expect(find.textContaining('더 보기'), findsNothing);
    closeDutySpace();
  });

  testWidgets('a deadline leaves once its hour has come', (tester) async {
    final duty = await _open(tester, bookmarks: [_lecture, _gana]);
    expect(_shown(tester), hasLength(2));
    duty.now = dutyTime('2026-12-29 18:00');
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    expect(_shown(tester), ['내일 12/30 수 가나대학교병원 · 채용 마감']);
    duty.now = dutyTime('2026-12-30 00:00');
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    expect(_shown(tester), ['오늘 12/30 수 가나대학교병원 · 채용 마감']);
    closeDutySpace();
  });

  testWidgets('leaves what was applied for to the applications', (
    tester,
  ) async {
    final duty = await _open(
      tester,
      bookmarks: [_gana, _garam, _ieum],
      applied: [_gana],
      preparing: [_garam],
    );
    expect(_shown(tester), [
      'D-3 1/1 금 가람대학교병원 · 채용 마감',
      'D-7 1/5 화 이음종합병원 · 채용 마감',
    ]);
    duty.book.setApplied(_garam.id, true);
    await tester.pumpAndSettle();
    expect(_shown(tester), ['D-7 1/5 화 이음종합병원 · 채용 마감']);
    closeDutySpace();
  });

  testWidgets('a bookmark taken off leaves at once', (tester) async {
    await _open(tester, bookmarks: [_gana, _garam]);
    final service = HomeWidgetService.current!;
    service.schedule.value = service.schedule.value!.without((
      isEvent: false,
      id: _gana.id,
    ));
    await tester.pump();
    expect(_shown(tester), ['D-3 1/1 금 가람대학교병원 · 채용 마감']);
    closeDutySpace();
  });

  testWidgets('a posting opens its page', (tester) async {
    await _open(tester, bookmarks: [_gana]);
    await tester.tap(findText(_gana.title));
    await tester.pumpAndSettle();
    expect(find.text('공고 화면'), findsOneWidget);
    expect(((_openedWith! as Map)['jobRx'] as Rx<JobPosting>).value, _gana);
    closeDutySpace();
  });

  testWidgets('an event opens its page', (tester) async {
    await _open(tester, bookmarks: [_lecture]);
    await Get.delete<ApiClient>(force: true);
    Get.put<ApiClient>(_Events());
    await tester.tap(findText(_lecture.title));
    await tester.pumpAndSettle();
    expect(find.byType(EventDetailView), findsOneWidget);
    expect(Get.currentRoute, '/events/1');
    Get.back<void>();
    await tester.pumpAndSettle();
    closeDutySpace();
  });

  testWidgets('leads to the alarms where the server has them', (tester) async {
    await _open(tester, bookmarks: [_gana]);
    expect(find.text('마감 알림'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    closeDutySpace();
  });

  testWidgets('leads to when to be told of them', (tester) async {
    await _open(tester, bookmarks: [_gana], hasNewServer: true);
    await tester.tap(find.text('마감 알림'));
    await tester.pumpAndSettle();
    expect(find.text('알림 설정 화면'), findsOneWidget);
    closeDutySpace();
  });

  group('without a deadline ahead', () {
    testWidgets('somebody looking for work sees what it is for', (
      tester,
    ) async {
      final duty = await _open(tester, role: DutyRole.waiting);
      expect(findText('행사와 공고를 북마크하면 마감일이 여기 모여요'), findsOneWidget);
      await tester.tap(find.text('다가오는 마감'));
      await tester.pumpAndSettle();
      expect(duty.tabs.opened, [MainViewController.events]);
      closeDutySpace();
    });

    testWidgets('a guest is led to signing in', (tester) async {
      await _open(tester, isSignedIn: false);
      expect(findText('로그인하고 북마크하면 마감일이 여기 모여요'), findsOneWidget);
      await tester.tap(find.text('다가오는 마감'));
      await tester.pumpAndSettle();
      expect(find.text('로그인 화면'), findsOneWidget);
      closeDutySpace();
    });

    testWidgets('nothing is said to anybody else', (tester) async {
      await _open(tester, role: null);
      expect(find.text('다가오는 마감'), findsNothing);
      closeDutySpace();
    });

    testWidgets('nothing is said before the bookmarks are known', (
      tester,
    ) async {
      await _open(tester, bookmarks: null);
      expect(find.text('다가오는 마감'), findsNothing);
      closeDutySpace();
    });
  });

  testWidgets('is read out as whole deadlines', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester, bookmarks: [_lecture, _garam]);
    expect(
      tester.semantics.simulatedAccessibilityTraversal().map(
        (node) => node.label.replaceAll('\n', ', '),
      ),
      [
        '다가오는 마감, 2개',
        '오늘 마감, 12월 29일 화요일, 신규간호사 취업 특강, 교육 · 모집 마감 18:00',
        '3일 뒤 마감, 1월 1일 금요일, 2027년 신규 간호사 채용, 가람대학교병원 · 채용 마감',
      ],
    );
    handle.dispose();
    closeDutySpace();
  });

  testWidgets('stacks where the text is large', (tester) async {
    await _open(tester, bookmarks: [_camp, _garam], textScale: 2);
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(findText(_garam.title)).dx,
      tester.getTopLeft(find.text('D-3')).dx,
    );
    closeDutySpace();
  });
}
