import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/modules/notifications/controllers/notifications_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/widgets/in_app_push_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/candidacy_space.dart';
import '../../helpers/duty_space.dart';

class _Notifications extends NotificationsViewController {
  final tabs = <NotificationTab>[];
  int refreshes = 0;

  @override
  // The fixture stands in for the list without its API.
  // ignore: must_call_super
  void onInit() {}

  @override
  void selectTab(NotificationTab tab) => tabs.add(tab);

  @override
  Future<void> refreshNotificationList() async => refreshes++;
}

class _App {
  final events = <int>[];
  final jobs = <int>[];
  final programs = <int>[];
  final lists = <NotificationTab>[];
  final links = <AppLink>[];
  final read = <int>[];
  final errors = <String>[];
  final banners = <InAppPush>[];
  final alarms = <WakePushTarget>[];
  bool canRing = true;
  final responses = <int, Completer<RequestResult<JobPosting>>>{};
  int refreshes = 0;

  PushNavigationService service({bool banners = true}) => PushNavigationService(
    openEvent: (id) async => events.add(id),
    fetchJob: (id) =>
        (responses[id] = Completer<RequestResult<JobPosting>>()).future,
    showJob: (job) => jobs.add(job.id),
    showVolunteer: programs.add,
    showNotifications: lists.add,
    openLink: links.add,
    markRead: (id) async => read.add(id),
    refreshIndicators: () => refreshes++,
    showError: errors.add,
    showBanner: this.banners.add,
    ringAgain: (alarm) async {
      alarms.add(alarm);
      return canRing;
    },
    bannersInForeground: banners,
  );

  void respond(int id, [RequestResult<JobPosting>? result]) =>
      responses[id]!.complete(result ?? RequestSuccess(JobPosting(id: id)));
}

void main() {
  tearDown(Get.reset);

  group('reads where a push leads', () {
    test('an alarm opens its event or posting', () {
      expect(
        PushTarget.fromData({'type': 'event_start', 'eventId': '811'}),
        const EventPushTarget(811),
      );
      expect(
        PushTarget.fromData({
          'type': 'job_subscription_company',
          'jobPostingId': '42',
          'alarmId': '7',
        }),
        const JobPushTarget(42),
      );
    });

    test('a digest opens the alarm list on its tab', () {
      expect(
        PushTarget.fromData({'type': 'subscription_digest', 'tab': 'job'}),
        const NotificationsPushTarget(NotificationTab.job),
      );
      expect(
        PushTarget.fromData({'type': 'subscription_digest', 'tab': 'event'}),
        const NotificationsPushTarget(NotificationTab.event),
      );
      expect(
        PushTarget.fromData({'type': 'subscription_digest', 'tab': 'all'}),
        const NotificationsPushTarget(NotificationTab.all),
      );
      expect(
        PushTarget.fromData({
          'type': 'subscription_digest',
          'tab': 'volunteer',
        }),
        const NotificationsPushTarget(NotificationTab.volunteer),
      );
    });

    test('a volunteer alarm opens its program, not the event it was', () {
      expect(
        PushTarget.fromData({
          'type': 'volunteer_recruitment_end',
          'volunteerProgramId': '35',
          'eventId': '811',
          'alarmId': '7',
        }),
        const VolunteerPushTarget(35),
      );
      expect(
        PushTarget.fromData({'volunteerProgramId': 'x', 'eventId': '811'}),
        const EventPushTarget(811),
      );
    });

    test('a page of the app comes before what the alarm is about', () {
      expect(
        PushTarget.fromData({
          'type': 'friend_added',
          'link': '/friends/12',
          'alarmId': '7',
        }),
        const LinkPushTarget(FriendPageLink(12)),
      );
      expect(
        PushTarget.fromData({'link': '/friends/12', 'jobPostingId': '42'}),
        const LinkPushTarget(FriendPageLink(12)),
      );
      // A page this version does not have yet.
      expect(
        PushTarget.fromData({'link': '/something/new', 'jobPostingId': '42'}),
        const JobPushTarget(42),
      );
      expect(PushTarget.fromData({'link': '/something/new'}), isNull);
    });

    test('an alarm nobody answered rings once more', () {
      final data = {
        'title': '김가나님이 깨우고 있어요',
        'body': '일어났으면 알려 주세요',
        'dutyDate': '2026-12-28',
        'kind': 'WAKE',
        'ringsAt': '1798402800000',
      };
      final at = DateTime.utc(2026, 12, 27, 20, 20);
      expect(
        PushTarget.fromData({...data, 'type': 'wake_nudge'}),
        WakePushTarget('2026-12-28:WAKE', at, '김가나님이 깨우고 있어요'),
      );
      expect(
        PushTarget.fromData({...data, 'type': 'wake_ring'}),
        WakePushTarget('2026-12-28:WAKE', at, '일어났으면 알려 주세요'),
      );
      expect(
        PushTarget.fromData({...data, 'type': 'wake_ring', 'ringsAt': '-'}),
        isNull,
      );
    });

    test('a test push or a broken id leads nowhere', () {
      expect(PushTarget.fromData({'type': 'custom_test'}), isNull);
      expect(PushTarget.fromData({'eventId': 'abc'}), isNull);
      expect(PushTarget.fromData({'jobPostingId': '0'}), isNull);
      expect(PushTarget.fromData({}), isNull);
    });
  });

  test('holds a cold-start tap until the main screen is ready', () async {
    final app = _App();
    final service = app.service();
    await service.open({'jobPostingId': '42', 'alarmId': '7'});
    expect(app.responses, isEmpty);
    expect(app.read, isEmpty, reason: 'the API is not set up on the splash');

    service.markNavigationReady();
    await pumpEventQueue();
    app.respond(42);
    await pumpEventQueue();
    expect(app.jobs, [42]);
    expect(app.read, [7]);
    expect(app.refreshes, 1, reason: 'the bell catches up with the read');

    service.markNavigationReady();
    await pumpEventQueue();
    expect(app.jobs, [42]);
  });

  test('rings for a push that came in the open app, without a banner', () {
    final app = _App();
    const data = {
      'type': 'wake_nudge',
      'title': '김가나님이 깨우고 있어요',
      'dutyDate': '2026-12-28',
      'kind': 'WAKE',
      'ringsAt': '1798402800000',
    };
    final service = app.service()..markNavigationReady();
    service.receiveInForeground(title: '김가나님이 깨우고 있어요', data: data);
    expect(app.alarms.single.key, '2026-12-28:WAKE');
    expect(app.banners, isEmpty);
    // It is not in the inbox.
    expect(app.refreshes, 0);
  });

  test('rings once more for whoever opens the app by it', () async {
    final app = _App();
    final service = app.service();
    await service.open({
      'type': 'wake_nudge',
      'title': '김가나님이 깨우고 있어요',
      'dutyDate': '2026-12-28',
      'kind': 'WAKE',
      'ringsAt': '1798402800000',
    });
    expect(app.alarms, isEmpty);
    service.markNavigationReady();
    await pumpEventQueue();
    expect(app.alarms.single.words, '김가나님이 깨우고 있어요');
    expect(app.links, isEmpty);
  });

  test('shows the alarms where the device cannot ring', () async {
    final app = _App()..canRing = false;
    final service = app.service()..markNavigationReady();
    const data = {
      'type': 'wake_ring',
      'body': '폰이 답이 없어서 태블릿이 대신 울려요',
      'dutyDate': '2026-12-28',
      'kind': 'WAKE',
      'ringsAt': '1798402800000',
    };
    // Only who taps it is brought there.
    service.receiveInForeground(data: data);
    await pumpEventQueue();
    expect(app.links, isEmpty);

    await service.open(data);
    expect(app.links, [const WakeAlarmsLink()]);
  });

  test('a malformed push cannot address another alarm or event', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    for (final value in ['0x10', '+16', '16.5', '9007199254740992', 1.5]) {
      await service.open({'alarmId': value, 'eventId': value});
    }
    expect(app.read, isEmpty);
    expect(app.events, isEmpty);
    await service.open({'alarmId': '16', 'eventId': 24});
    expect(app.read, [16]);
    expect(app.events, [24]);
  });

  test('a newer tap wins over a posting that is still loading', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    final first = service.open({'jobPostingId': '41'});
    await service.open({'jobPostingId': '41'});
    expect(app.responses.keys, [41], reason: 'the same tap twice loads once');

    final second = service.open({'jobPostingId': '42'});
    app.respond(42);
    await second;
    app.respond(41);
    await first;
    expect(app.jobs, [42]);

    final third = service.open({'jobPostingId': '43'});
    await service.open({'type': 'event_start', 'eventId': '811'});
    app.respond(43);
    await third;
    expect(app.events, [811]);
    expect(app.jobs, [42], reason: 'the event came after the posting');
  });

  test('a posting that is gone stays in the app with a message', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    final opening = service.open({'jobPostingId': '42'});
    app.respond(42, RequestFail(null));
    await opening;
    expect(app.jobs, isEmpty);
    expect(app.errors, hasLength(1));

    final retry = service.open({'jobPostingId': '42'});
    app.respond(42);
    await retry;
    expect(app.jobs, [42]);
  });

  test('a volunteer alarm opens its program and marks it read', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    final job = service.open({'jobPostingId': '42'});
    await service.open({
      'type': 'volunteer_subscription_keyword',
      'volunteerProgramId': '35',
      'alarmId': '7',
    });
    app.respond(42);
    await job;
    await pumpEventQueue();

    expect(app.programs, [35]);
    expect(app.jobs, isEmpty, reason: 'the program came after the posting');
    expect(app.read, [7]);
  });

  test('a push about friends opens their page and marks it read', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    final job = service.open({'jobPostingId': '42'});
    await service.open({
      'type': 'meetup_answered',
      'link': '/meetups/2026-12-30',
      'alarmId': '7',
    });
    app.respond(42);
    await job;
    await pumpEventQueue();

    expect(app.links, [MeetupLink(DateTime.utc(2026, 12, 30), isMine: true)]);
    expect(app.jobs, isEmpty, reason: 'the page came after the posting');
    expect(app.read, [7]);

    service.receiveInForeground(
      title: '하은님과 친구가 됐어요',
      body: '같이 쉬는 날을 찾아보세요',
      data: {'type': 'friend_added', 'link': '/friends/12'},
    );
    expect(app.banners.single.kind, InAppPushKind.friends);
    app.banners.single.onOpen();
    expect(app.links.last, const FriendPageLink(12));
  });

  test('a push about waking somebody opens their page', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    const data = {
      'type': 'wake_no_answer',
      'link': '/wake/requests',
      'requestId': '7',
      'ringsAt': '1798402800000',
      'alarmId': '9',
    };
    service.receiveInForeground(
      title: '김가나님이 아직 답이 없어요',
      body: '전화로 한 번 깨워 주세요',
      data: data,
    );
    expect(app.banners.single.kind, InAppPushKind.wake);
    expect(app.refreshes, 1);

    await service.open(data);
    await pumpEventQueue();
    expect(app.links, [const WakeRequestsLink()]);
    expect(app.read, [9]);

    service.receiveInForeground(
      title: '내일 알람을 확인하지 못했어요',
      data: {'type': 'wake_alarm_unconfirmed', 'link': '/wake/alarms'},
    );
    expect(app.banners.last.kind, InAppPushKind.wake);
  });

  test('a digest opens the alarm list on the tab it is about', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    await service.open({
      'type': 'subscription_digest',
      'count': '3',
      'tab': 'job',
    });
    expect(app.lists, [NotificationTab.job]);
  });

  group('a digest with the app open', () {
    late _Notifications notifications;

    Future<PushNavigationService> start(WidgetTester tester) async {
      notifications = _Notifications();
      await tester.pumpWidget(
        GetMaterialApp(
          getPages: [
            GetPage(
              name: Routes.NOTIFICATIONS,
              page: () => const Scaffold(body: Text('알림 목록')),
              binding: BindingsBuilder(
                () => Get.put<NotificationsViewController>(notifications),
              ),
            ),
            GetPage(
              name: Routes.JOB_DETAIL,
              page: () => const Scaffold(body: Text('공고')),
            ),
          ],
          home: const Scaffold(body: Text('메인')),
        ),
      );
      return PushNavigationService(
        markRead: (_) async {},
        refreshIndicators: () {},
        showError: (_) {},
        showBanner: (_) {},
      )..markNavigationReady();
    }

    const digest = {'type': 'subscription_digest', 'count': '3', 'tab': 'job'};

    testWidgets('goes back to the alarm list open under other pages', (
      tester,
    ) async {
      final service = await start(tester);
      Get.toNamed(Routes.NOTIFICATIONS);
      await tester.pumpAndSettle();
      Get.toNamed(Routes.JOB_DETAIL);
      await tester.pumpAndSettle();

      await service.open(digest);
      await tester.pumpAndSettle();

      expect(Get.currentRoute, Routes.NOTIFICATIONS);
      expect(find.text('알림 목록'), findsOneWidget);
      expect(find.text('공고'), findsNothing);
      expect(notifications.tabs, [NotificationTab.job]);
      expect(notifications.refreshes, 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('opens the alarm list on its tab when none is open', (
      tester,
    ) async {
      final service = await start(tester);

      await service.open(digest);
      await tester.pumpAndSettle();

      expect(Get.currentRoute, Routes.NOTIFICATIONS);
      expect(Get.arguments, {'tab': NotificationTab.job});
      expect(find.text('알림 목록'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('a push while the app is open', () {
    test('updates the bell and shows a banner that opens it', () async {
      final app = _App();
      final service = app.service()..markNavigationReady();
      service.receiveInForeground(
        title: '구독한 곳의 새 채용공고 🔔',
        body: '서울병원에서 새 채용공고를 올렸어요',
        data: {'jobPostingId': '42', 'alarmId': '7'},
      );
      expect(app.refreshes, 1);
      expect(app.banners, hasLength(1));
      expect(app.banners.single.kind, InAppPushKind.job);
      expect(app.responses, isEmpty, reason: 'nothing opens until tapped');

      app.banners.single.onOpen();
      await pumpEventQueue();
      app.respond(42);
      await pumpEventQueue();
      expect(app.jobs, [42]);
      expect(app.read, [7]);
    });

    test('marks a volunteer push with its own icon', () {
      final app = _App();
      final service = app.service()..markNavigationReady();
      service
        ..receiveInForeground(
          title: '북마크한 봉사, 내일 모집 마감 ⏰',
          body: '서울 무료진료소 · 간호 봉사',
          data: {'volunteerProgramId': '35', 'eventId': '811'},
        )
        ..receiveInForeground(
          title: '새 맞춤 봉사 3건 🔔',
          body: '…',
          data: {'type': 'subscription_digest', 'tab': 'volunteer'},
        );
      expect(
        [for (final banner in app.banners) banner.kind],
        [InAppPushKind.volunteer, InAppPushKind.volunteer],
      );
    });

    testWidgets('adds the number that only this phone knows', (tester) async {
      final duty = await openCandidacies(
        tester,
        applied: [postingOf(42, '가나대학교병원'), postingOf(43, '이음병원')],
      );
      duty.book.saveExamNumber(42, '2027-0381');
      final app = _App();
      final service = app.service()..markNavigationReady();
      for (final id in ['42', '43']) {
        service.receiveInForeground(
          title: '서류 발표 날',
          body: '오늘 결과가 나와요',
          data: {
            'type': 'job_document_result',
            'link': '/job-applications/$id',
            'jobPostingId': id,
          },
        );
      }
      expect(
        [for (final banner in app.banners) (banner.kind, banner.body)],
        [
          (InAppPushKind.job, '오늘 결과가 나와요 · 수험번호 2027-0381'),
          (InAppPushKind.job, '오늘 결과가 나와요'),
        ],
      );
      closeDutySpace();
    });

    test('leaves the banner to iOS, which shows the push itself', () {
      final app = _App();
      final service = app.service(banners: false)..markNavigationReady();
      service.receiveInForeground(
        title: '새 맞춤 채용공고 3건 🔔',
        body: '…',
        data: {'type': 'subscription_digest', 'tab': 'job'},
      );
      expect(app.refreshes, 1);
      expect(app.banners, isEmpty);
    });

    test('shows no banner on the splash or for an empty push', () {
      final app = _App();
      final service = app.service();
      service.receiveInForeground(title: '제목', body: '본문', data: const {});
      expect(app.banners, isEmpty);
      service
        ..markNavigationReady()
        ..receiveInForeground(title: ' ', body: null, data: const {});
      expect(app.banners, isEmpty);
    });
  });

  test('closing the service stops a posting that is still loading', () async {
    final app = _App();
    final service = app.service()..markNavigationReady();
    final opening = service.open({'jobPostingId': '42'});
    service.onClose();
    app.respond(42);
    await opening;
    expect(app.jobs, isEmpty);
  });

  test('survives an auth reset that force-deletes services', () async {
    final original = PushNavigationService.ensureRegistered();
    expect(PushNavigationService.ensureRegistered(), same(original));
    await Get.deleteAll(force: true);
    final restored = PushNavigationService.ensureRegistered();
    expect(restored, isNot(same(original)));
    expect(Get.find<PushNavigationService>(), same(restored));
  });
}
