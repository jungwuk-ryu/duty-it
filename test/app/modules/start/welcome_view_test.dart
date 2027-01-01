import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/views/main_view.dart';
import 'package:duty_it/app/modules/start/views/welcome_view.dart';
import 'package:duty_it/app/modules/start/widgets/sky_passage.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/first_lists.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/main_tabs.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/shown_text.dart';

DateTime _at(String day) => DateTime.parse('${day}T18:00:00+09:00');

Event _event(int id, String type, String closes) => Event(
  id: id,
  title: '행사 $id',
  eventTypeName: type,
  recruitmentEndAt: _at(closes),
);

JobPosting _job(int id, String hospital, String closes, {String? title}) =>
    JobPosting(
      id: id,
      title: title ?? '2027년도 신규간호사 모집',
      companyName: hospital,
      receiptCloseDt: closes,
      jobCont: '2027년 2월 졸업예정자',
    );

void main() {
  mockAnalytics();
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(() {
    JobPostingX.clock = DateTime.now;
    closeDutySpace();
  });

  MainViewController main() => Get.find<MainViewController>();

  /// Puts the first page over the tabs, of which the roster is there.
  Future<void> welcome(
    WidgetTester tester,
    DutySpaceFixture duty, {
    FirstLists? lists,
    AppLink? link,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
    bool moves = false,
  }) async {
    Get
      ..delete<MainViewController>(force: true)
      ..delete<ApiClient>(force: true)
      ..put<ApiClient>(lists ?? FirstLists());
    Get.put<MainViewController>(
      MainTabs({MainViewController.dutyCalendar: const DutyCalendarView()}),
    );
    final first = Get.put(
      FirstStart(
        isSignedIn: () => false,
        boxOf: (_) => LocalBox.open(MemoryStorage()),
      ),
    );
    await first.look(const []);
    expect(first.isAsking.value, isTrue);
    first.follow(duty.store);
    await pumpDutyPage(
      tester,
      const MainView(),
      size: size,
      textScale: textScale,
      isDark: isDark,
      moves: moves,
      routes: [
        GetPage<void>(
          name: Routes.LOGIN,
          page: () => const Scaffold(body: Text('로그인 화면')),
        ),
      ],
    );
    WelcomeView.open();
    final links = AppLinkService.ensureRegistered()..markNavigationReady();
    if (link != null) links.open(link);
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeView), findsOneWidget);
  }

  Future<DutySpaceFixture> open(
    WidgetTester tester, {
    String now = '2026-12-08 13:00',
    FirstLists? lists,
    AppLink? link,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool moves = false,
  }) async {
    final duty = await DutySpaceFixture.open(now: now);
    await welcome(
      tester,
      duty,
      lists: lists,
      link: link,
      size: size,
      textScale: textScale,
      moves: moves,
    );
    return duty;
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  /// What was said is gone again, and the page too.
  Future<void> close(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpWidget(const SizedBox());
    closeDutySpace();
  }

  group('leads', () {
    void isIn(DutySpaceFixture duty, int tab, DutyRole? role) {
      expect(find.byType(WelcomeView), findsNothing);
      expect(main().pageIndex.value, tab);
      expect(duty.store.settings.value.role, role);
      expect(FirstStart.current!.isAsking.value, isFalse);
    }

    testWidgets('to the roster', (tester) async {
      final duty = await open(tester);
      await tap(tester, find.text('병원에서 일해요'));
      isIn(duty, MainViewController.dutyCalendar, DutyRole.nurse);
      expect(duty.store.settings.value.opensFirst, isTrue);
      expect(duty.store.hasDuties, isFalse);
      await close(tester);
    });

    testWidgets('to the roster with the duty of today in it', (tester) async {
      for (final (name, id) in [
        ('데이', 'D'),
        ('이브닝', 'E'),
        ('나이트', 'N'),
        ('오프', 'O'),
      ]) {
        final duty = await open(tester);
        await tap(tester, find.text(name));
        isIn(duty, MainViewController.dutyCalendar, DutyRole.nurse);
        expect(duty.store.roster.value.days, hasLength(1));
        expect(duty.dutyOn('2026-12-08'), id);
        expect(Get.isSnackbarOpen, isFalse);
        await close(tester);
      }
    });

    testWidgets('to the events and volunteering', (tester) async {
      final duty = await open(tester);
      await tap(tester, findText('행사와 봉사'));
      isIn(duty, MainViewController.events, DutyRole.student);
      expect(Get.isSnackbarOpen, isFalse);
      await close(tester);
    });

    testWidgets('to the postings, and says what comes of applying', (
      tester,
    ) async {
      final duty = await open(tester);
      await tap(tester, findText('채용 공고'));
      isIn(duty, MainViewController.jobs, DutyRole.student);
      expect(findText('지원하면 마감, 발표, 면접이 캘린더에 모여요'), findsOneWidget);
      await close(tester);
    });

    testWidgets('to the calendar of somebody who waits to begin', (
      tester,
    ) async {
      final duty = await open(tester);
      await tap(tester, findText('발령 대기'));
      isIn(duty, MainViewController.calendar, DutyRole.waiting);
      await close(tester);
    });

    testWidgets('anywhere, without a word about oneself', (tester) async {
      final duty = await open(tester);
      await tap(tester, find.text('먼저 둘러보기'));
      isIn(duty, MainViewController.events, null);
      await close(tester);
    });
  });

  group('a night chosen before eight in the morning', () {
    testWidgets('is the one that ends, unless they say otherwise', (
      tester,
    ) async {
      final duty = await open(tester, now: '2026-12-08 07:10');
      await tap(tester, find.text('나이트'));
      expect(duty.dutyOn('2026-12-07'), 'N');
      expect(duty.dutyOn('2026-12-08'), isNull);
      expect(findText('어젯밤 시작한 나이트로 넣었어요'), findsOneWidget);

      await tap(tester, find.text('오늘 밤이에요'));
      expect(duty.dutyOn('2026-12-07'), isNull);
      expect(duty.dutyOn('2026-12-08'), 'N');
      expect(findText('오늘 밤 나이트로 바꿨어요'), findsOneWidget);
      await close(tester);
    });

    testWidgets('may lie in another month, which comes up then', (
      tester,
    ) async {
      final duty = await open(tester, now: '2027-01-01 06:30');
      await tap(tester, find.text('나이트'));
      expect(duty.dutyOn('2026-12-31'), 'N');
      expect(duty.calendar.currentDate.month, 12);
      await tap(tester, find.text('오늘 밤이에요'));
      expect(duty.dutyOn('2027-01-01'), 'N');
      expect(duty.calendar.currentDate.month, 1);
      await close(tester);
    });

    testWidgets('other duties are of today at any hour', (tester) async {
      final duty = await open(tester, now: '2026-12-08 06:30');
      await tap(tester, find.text('데이'));
      expect(duty.dutyOn('2026-12-08'), 'D');
      expect(Get.isSnackbarOpen, isFalse);
      await close(tester);
    });
  });

  group('the doors beside the roster', () {
    testWidgets('tell what closes next, but not today', (tester) async {
      JobPostingX.clock = () => _at('2026-12-08');
      await open(
        tester,
        lists: FirstLists(
          events: [
            _event(1, '웨비나', '2026-12-08'),
            _event(2, '교육', '2026-12-10'),
            _event(3, '컨퍼런스/학술대회', '2026-12-09'),
            _event(4, '교육', '2026-12-11'),
            _event(5, '세미나', '2026-12-12'),
          ],
          jobs: [
            _job(1, '가나대학교병원', '20261210'),
            _job(2, '가나대학교병원', '20261211'),
            _job(3, '이음병원', '20261214', title: '경력간호사 채용'),
            _job(4, '이음종합병원', '20261213'),
          ],
        ),
      );
      expect(find.text('학술대회'), findsOneWidget);
      expect(find.text('D-1'), findsOneWidget);
      expect(find.text('교육'), findsOneWidget);
      expect(find.text('D-2'), findsNWidgets(2));
      expect(find.text('웨비나'), findsNothing);
      expect(find.text('세미나'), findsNothing);
      expect(find.text('가나대학교병원'), findsOneWidget);
      expect(find.text('이음종합병원'), findsOneWidget);
      expect(find.text('D-5'), findsOneWidget);
      expect(find.text('이음병원'), findsNothing);
      expect(findText('학술대회, 교육, 서포터즈, 봉사활동'), findsNothing);
      await close(tester);
    });

    testWidgets('say what there is where the server is silent', (tester) async {
      await open(tester, lists: FirstLists()..isDown = true);
      expect(findText('학술대회, 교육, 서포터즈, 봉사활동'), findsOneWidget);
      expect(findText('신규부터 경력까지, 전국 병원 공고'), findsOneWidget);
      await close(tester);
    });
  });

  group('somebody with an account', () {
    testWidgets('goes on with the role it has', (tester) async {
      late FakeDutyApi account;
      final duty = await DutySpaceFixture.open(
        now: '2026-12-08 13:00',
        account: (clock) => account = FakeDutyApi(now: clock)..uid = null,
      );
      await welcome(tester, duty);
      await tap(tester, find.text('쓰던 계정으로 로그인'));
      expect(find.text('로그인 화면'), findsOneWidget);

      // Signed in, and back: another phone of theirs had it all.
      duty.signInWithRoster(account);
      final ms = duty.now.millisecondsSinceEpoch;
      account.account.sync(2, {
        'cursor': null,
        'sentAt': ms,
        'changes': {
          'dutySpaceSettings': [
            {
              'key': 'main',
              'changedAt': ms,
              'value': {'role': 'NURSE', 'opensFirst': true},
              'changedFields': ['role', 'opensFirst'],
            },
          ],
        },
      }, now: ms);
      account.holdsBack = Completer();
      Get.back<void>();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('쓰던 계정으로 로그인'), findsNothing);
      expect(find.text('계정에서 근무표를 찾고 있어요'), findsOneWidget);

      account.holdsBack!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeView), findsNothing);
      expect(main().pageIndex.value, MainViewController.dutyCalendar);
      duty.sync.onClose();
      await close(tester);
    });
  });

  group('somebody who was invited', () {
    testWidgets('sees by whom, and gets the invitation once inside', (
      tester,
    ) async {
      final space = await FriendSpace.open(names: const [], ids: '');
      space.duty.store.saveSettings(const DutySpaceSettings());
      space.meet('하은').works('2026-12-08', 'O O O');
      final sent =
          space.asks('하은', 'POST', '/v1/friend-links', {'kind': 'LINK'})!
              as Map;
      final token = Uri.parse(sent['url'] as String).pathSegments.last;
      await welcome(tester, space.duty, link: InviteLink(token));
      expect(findText('하은님이 초대했어요'), findsOneWidget);
      expect(findText('무엇부터 볼까요?'), findsNothing);
      expect(find.byType(ReceivedLinkSheet), findsNothing);

      await tap(tester, find.text('데이'));
      expect(main().pageIndex.value, MainViewController.dutyCalendar);
      expect(find.byType(ReceivedLinkSheet), findsOneWidget);
      expect(space.duty.dutyOn('2026-12-08'), 'D');
      await closeFriends(tester);
    });

    testWidgets('is told of an invitation that cannot be read yet', (
      tester,
    ) async {
      final space = await FriendSpace.open(names: const [], ids: '');
      space.duty.store.saveSettings(const DutySpaceSettings());
      space.line.trouble = 0;
      await welcome(tester, space.duty, link: const InviteLink('abcdefgh'));
      expect(findText('초대장이 왔어요'), findsOneWidget);
      await closeFriends(tester);
    });
  });

  testWidgets('going back leaves the app, and it asks again', (tester) async {
    final left = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        left.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(left, contains('SystemNavigator.pop'));
    expect(find.byType(WelcomeView), findsOneWidget);
    expect(FirstStart.current!.isAsking.value, isTrue);
    await close(tester);
  });

  testWidgets('has room for everything on any screen', (tester) async {
    for (final (size, textScale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 1.3),
      (const Size(390, 844), 2.0),
      (const Size(375, 667), 3.0),
      (const Size(820, 1180), 1.0),
      (const Size(1180, 820), 1.0),
    ]) {
      final duty = await open(tester, size: size, textScale: textScale);
      expect(tester.takeException(), isNull, reason: '$size $textScale');
      await tap(tester, find.text('먼저 둘러보기'));
      expect(duty.store.settings.value.role, isNull);
      expect(find.byType(WelcomeView), findsNothing);
      await close(tester);
    }
  });

  testWidgets('tells a screen reader where each door leads', (tester) async {
    final semantics = tester.ensureSemantics();
    final duty = await open(tester);
    for (final label in [
      '무엇부터 볼까요?',
      '병원에서 일해요, 근무표',
      '이브닝, 오늘 근무로 넣고 시작하기',
      '간호학생, 행사와 봉사',
      '취업 준비, 채용 공고',
      '합격하고 기다려요, 발령 대기',
    ]) {
      expect(find.semantics.byLabel(label), findsOne, reason: label);
    }
    tester.semantics.tap(find.semantics.byLabel('이브닝, 오늘 근무로 넣고 시작하기'));
    await tester.pumpAndSettle();
    expect(duty.dutyOn('2026-12-08'), 'E');
    await close(tester);
    semantics.dispose();
  });

  group('the sky', () {
    testWidgets('goes from the door over the screen to the next duty', (
      tester,
    ) async {
      final duty = await open(tester, moves: true);
      await tester.tap(find.text('데이'));
      await tester.pump();
      expect(find.byType(SkyPassage), findsOneWidget);
      // The page changes only once nothing of it can be seen.
      expect(duty.store.hasDuties, isFalse);
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(WelcomeView), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(duty.dutyOn('2026-12-08'), 'D');
      expect(find.byType(NextDutyCard), findsOneWidget);
      expect(find.byType(SkyPassage), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(SkyPassage), findsNothing);
      expect(find.byType(WelcomeView), findsNothing);
      expect(main().pageIndex.value, MainViewController.dutyCalendar);
      await close(tester);
    });

    testWidgets('comes first, and the invitation after it', (tester) async {
      final duty = await open(
        tester,
        moves: true,
        link: const InviteLink('abcdefgh'),
      );
      final links = Get.find<AppLinkService>();
      await tester.tap(find.text('병원에서 일해요'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(duty.store.settings.value.role, DutyRole.nurse);
      expect(links.invitation.value, isNotNull);
      expect(find.byType(SkyPassage), findsOneWidget);
      // Opening it needs the friends' service, which is not there.
      links.invitation.value = null;
      await tester.pumpAndSettle();
      expect(find.byType(SkyPassage), findsNothing);
      await close(tester);
    });
  });
}
