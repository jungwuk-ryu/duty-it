// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/day_row.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/plans/controllers/upcoming_events_controller.dart';
import 'package:duty_it/app/modules/plans/widgets/events_on_days_off.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/first_lists.dart';
import '../../../helpers/shown_text.dart';

/// ```
///  8  9 10 11 12 13 14 15 16 17 18
///  D  E  E  N  N  O  O  D  D  V  T
/// ```
const _ids = 'D D E E O O D D E E N N O O D D V T';

/// On [day] of December, by Korea's clock.
Event _event(
  int id,
  String title,
  int day, {
  int from = 14,
  int to = 17,
  int? nights,
  DateTime? closes,
  bool isBookmarked = false,
}) => Event(
  id: id,
  title: title,
  eventTypeCode: 'SEMINAR',
  host: const Host(id: 1, name: '간호협회'),
  startAt: DateTime.utc(2026, 12, day, from - 9),
  endAt: DateTime.utc(2026, 12, day + (nights ?? 0), to - 9),
  recruitmentEndAt: closes,
  isBookmarked: isBookmarked,
);

/// Keeps a bookmark as the server would.
class _Home extends GetxController implements HomeViewController {
  var feeds = 0;

  @override
  HomeTab selectedTab = HomeTab.event;

  @override
  bool get hasNewNotification => _hasNews.value;
  final _hasNews = false.obs;

  @override
  Future<void> onBookmarkButtonClick(Rx<Event> event) async {
    final isBookmarked = !event.value.isBookmarked;
    event.value = event.value.copyWith(isBookmarked: isBookmarked);
  }

  @override
  void showEventFeed() => feeds++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Lists extends FirstLists {
  _Lists(List<Event> events) : super(events: events);

  @override
  Future<void> increaseViewCount(int eventId) async {}

  @override
  Future<RequestResult<EventDetail>> getEventDetail(int eventId) async =>
      RequestSuccess(
        EventDetail(event: events.first, status: 'RECRUITING', viewCount: 0),
      );
}

void main() {
  late DutySpaceFixture duty;
  late _Lists lists;
  late _Home home;
  late ValueNotifier<DateTime> clock;

  setUpAll(() async {
    // The page of an event counts that it was looked at.
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/firebase_analytics'),
          (_) async => null,
        );
  });
  tearDown(closeDutySpace);

  Future<void> show(
    WidgetTester tester,
    List<Event> events, {
    Widget? page,
    double textScale = 1,
    void Function()? before,
  }) async {
    duty = await DutySpaceFixture.open(ids: _ids);
    clock = ValueNotifier(duty.now);
    addTearDown(clock.dispose);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    lists = _Lists(events);
    Get
      ..put<ApiClient>(lists)
      ..delete<HomeViewController>(force: true)
      ..put<HomeViewController>(home = _Home())
      ..put(
        UpcomingEventsController(
          auth: FakeFirebaseAuth(),
          now: () => duty.now.subtract(const Duration(hours: 9)),
        ),
      );
    before?.call();
    await pumpDutyPage(
      tester,
      page ??
          Material(
            child: SingleChildScrollView(
              child: ValueListenableBuilder(
                valueListenable: clock,
                builder: (_, now, _) => EventsOnDaysOff(now: now),
              ),
            ),
          ),
      textScale: textScale,
    );
    expect(tester.takeException(), isNull);
  }

  /// What a screen reader says of each row.
  List<String> rows(WidgetTester tester) => [
    for (final row in find.byType(DayRow).evaluate())
      tester
          .getSemantics(
            find
                .descendant(
                  of: find.byWidget(row.widget),
                  matching: find.byType(InkWell),
                )
                .first,
          )
          .label,
  ];

  Finder bookmark(String title) => find.bySemanticsLabel('$title 북마크');

  testWidgets('tells of those on days off and no others', (tester) async {
    await show(tester, [
      _event(1, '벌써 시작한 세미나', 8, from: 9),
      _event(2, '근무 날 세미나', 9),
      _event(3, '나이트 뒤 자는 날 세미나', 13, from: 10, to: 12),
      _event(4, '오프 날 세미나', 14),
      _event(5, '신청이 끝난 세미나', 14, closes: DateTime.utc(2026, 12, 7, 9)),
      _event(6, '한 달 내내 하는 전시', 14, nights: 30),
      _event(7, '이틀 중 하루는 근무', 14, nights: 1),
      _event(
        8,
        '연차 날 세미나',
        17,
        from: 10,
        closes: DateTime.utc(2026, 12, 11, 9),
      ),
    ]);
    expect(find.text('오프에 갈 수 있는 행사'), findsOneWidget);
    final type = compactEventTypeName(_event(4, '', 14).typeName);
    expect(rows(tester), [
      '12월 14일 (월), 오프, 오프 날 세미나, 14:00 · $type · 간호협회',
      '12월 17일 (목), 연차, 연차 날 세미나, 10:00 · $type · 12/11까지 신청',
    ]);
    expect(find.text('12월 월'), findsOneWidget);
    expect(find.text('더 보기'), findsNothing);
    final (:from, :to) = lists.asked.single;
    expect(from, dutyDate('2026-12-08'));
    expect(to, dutyDate('2027-02-08'));
  });

  testWidgets('tells of days asked for, and of several in a row', (
    tester,
  ) async {
    await show(tester, [
      _event(1, '이틀 학회', 13, from: 18, nights: 1),
      _event(2, '바라는 날 세미나', 24),
      _event(3, '아직 모르는 날 세미나', 25),
    ], before: () => duty.store.setWishedOff(dutyDate('2026-12-24'), true));
    expect(rows(tester), [
      startsWith('12월 13일 (일), 2일 모두 쉬는 날, 이틀 학회, 1박 2일 · '),
      startsWith('12월 24일 (목), 희망 오프, 바라는 날 세미나, '),
    ]);
  });

  testWidgets('takes no room where there is none', (tester) async {
    await show(tester, [_event(1, '근무 날 세미나', 9)]);
    expect(find.text('오프에 갈 수 있는 행사'), findsNothing);
    expect(tester.getSize(find.byType(EventsOnDaysOff)).height, 0);
  });

  testWidgets('leaves out what something else is in the way of', (
    tester,
  ) async {
    await show(
      tester,
      [_event(1, '세미나', 14), _event(2, '강의', 17)],
      before: () => duty.phoneCalendar.events = [
        phoneEvent('치과', DateTime.utc(2026, 12, 14), hours: '15:00-16:00'),
      ],
    );
    expect(rows(tester), [contains('강의')]);

    // Something else comes up in the phone's calendar.
    duty.phoneCalendar
      ..events = [
        ...duty.phoneCalendar.events,
        phoneEvent('약속', DateTime.utc(2026, 12, 17), hours: '15:00-18:00'),
      ]
      ..revision.value += 1;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(rows(tester), isEmpty);
  });

  testWidgets('goes with the roster', (tester) async {
    await show(tester, [_event(1, '세미나', 14)]);
    expect(rows(tester), hasLength(1));
    duty.store.setDuties({dutyDate('2026-12-14'): 'D'});
    await tester.pumpAndSettle();
    expect(rows(tester), isEmpty);
    duty.store.setDuties({dutyDate('2026-12-14'): 'O'});
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(rows(tester), hasLength(1));
  });

  testWidgets('goes with the time and with the phone', (tester) async {
    await show(tester, [
      _event(1, '세미나', 14, closes: DateTime.utc(2026, 12, 8, 4)),
      _event(2, '강의', 14),
      _event(3, '특강', 17),
    ]);
    expect(rows(tester), [contains('세미나'), contains('강의')]);

    // Signing up is over by two.
    clock.value = duty.now = dutyTime('2026-12-08 14:00');
    await tester.pumpAndSettle();
    expect(rows(tester), [contains('강의'), contains('특강')]);

    // They come back from another app, having written something there.
    duty.phoneCalendar.events = [
      phoneEvent('약속', DateTime.utc(2026, 12, 17), hours: '15:00-18:00'),
    ];
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(rows(tester), [contains('강의')]);
  });

  testWidgets('has more to show', (tester) async {
    await show(tester, [
      for (var id = 1; id <= 4; id++) _event(id, '세미나 $id', 14),
      for (var id = 5; id <= 9; id++) _event(id, '세미나 $id', 17),
    ]);
    expect(rows(tester), hasLength(2));
    await tester.tap(find.text('더 보기'));
    await tester.pumpAndSettle();
    expect(rows(tester), hasLength(7));
    await tapDown(tester, find.text('더 보기'));
    expect(rows(tester), hasLength(9));
    expect(find.text('더 보기'), findsNothing);
  });

  testWidgets('bookmarks one, and offers to have it in the calendar', (
    tester,
  ) async {
    await show(tester, [_event(1, '세미나', 14), _event(2, '강의', 17)]);
    expect(
      tester.getSemantics(bookmark('세미나')),
      isSemantics(isButton: true, isEnabled: true, isToggled: false),
    );
    expect(duty.calendar.layers.eventDays, isFalse);
    await tester.tap(bookmark('세미나'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(bookmark('세미나')),
      isSemantics(isButton: true, isEnabled: true, isToggled: true),
    );
    expect(findText('북마크에 담았어요'), findsOneWidget);
    await tester.tap(find.text('달력에도 보기'));
    await tester.pumpAndSettle();
    expect(duty.calendar.layers.eventDays, isTrue);
    expect(findText('북마크에 담았어요'), findsNothing);

    // It is there already from now on.
    await tester.tap(bookmark('강의'));
    await tester.pumpAndSettle();
    expect(findText('북마크에 담았어요'), findsNothing);
    await tester.tap(bookmark('강의'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(bookmark('강의')),
      isSemantics(isButton: true, isEnabled: true, isToggled: false),
    );
    expect(rows(tester), hasLength(2));
  });

  testWidgets('leads to the event, and to all of them', (tester) async {
    await show(tester, [_event(1, '세미나', 14)]);
    await tester.tap(findText('세미나'));
    await tester.pumpAndSettle();
    expect(find.byType(EventDetailView), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    await tester.tap(find.text('전체 행사'));
    expect(home.feeds, 1);
    expect(duty.tabs.opened, [0]);
  });

  testWidgets('stands under the calendar, with large letters as well', (
    tester,
  ) async {
    await show(
      tester,
      [_event(1, '아주 긴 이름을 가진 겨울 중환자간호 실무 세미나와 워크숍', 14)],
      page: const DutyCalendarView(),
      textScale: 2,
      before: () => duty.store.setup.value = const DutySetup(isOver: true),
    );
    await tester.scrollUntilVisible(
      find.byType(DayRow),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(findTextContaining('아주 긴 이름'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('the events of the next weeks', () {
    late DateTime now;
    late FakeFirebaseAuth auth;
    late UpcomingEventsController upcoming;

    setUp(() {
      Get.testMode = true;
      now = DateTime.utc(2026, 12, 8, 3);
      auth = FakeFirebaseAuth();
      lists = _Lists([_event(1, '세미나', 14)]);
      Get.put<ApiClient>(lists);
      upcoming = Get.put(UpcomingEventsController(auth: auth, now: () => now));
    });

    List<(int, bool)> known() => [
      for (final Rx(:value) in upcoming.events) (value.id, value.isBookmarked),
    ];

    test('load when they are asked for, and again after some hours', () async {
      expect(lists.asked, isEmpty);
      upcoming
        ..ensureFresh()
        ..ensureFresh();
      await pumpEventQueue();
      expect(lists.asked, hasLength(1));
      expect(known(), [(1, false)]);
      now = now.add(const Duration(hours: 5));
      upcoming.ensureFresh();
      expect(lists.asked, hasLength(1));
      now = now.add(const Duration(hours: 1));
      lists.events = [_event(2, '강의', 17)];
      upcoming.ensureFresh();
      await pumpEventQueue();
      expect(known(), [(2, false)]);
    });

    test('stay where the server cannot be reached', () async {
      upcoming.ensureFresh();
      await pumpEventQueue();
      now = now.add(const Duration(hours: 6));
      lists.isDown = true;
      upcoming.ensureFresh();
      await pumpEventQueue();
      expect(known(), [(1, false)]);
      now = now.add(const Duration(minutes: 9));
      upcoming.ensureFresh();
      expect(lists.asked, hasLength(2));
      now = now.add(const Duration(minutes: 1));
      upcoming.ensureFresh();
      expect(lists.asked, hasLength(3));
    });

    test('know a bookmark from elsewhere, however late they come', () async {
      final answer = Completer<void>();
      lists.delay = answer.future;
      upcoming.ensureFresh();
      await pumpEventQueue();
      BookmarkSync.event(1, true);
      answer.complete();
      await pumpEventQueue();
      expect(known(), [(1, true)]);
      BookmarkSync.event(1, false);
      expect(known(), [(1, false)]);
    });

    test('are of one account', () async {
      auth.signInAs('a');
      expect(lists.asked, isEmpty);
      upcoming.ensureFresh();
      await pumpEventQueue();
      lists.events = [_event(1, '세미나', 14, isBookmarked: true)];
      auth.signInAs('b');
      expect(known(), isEmpty);
      await pumpEventQueue();
      expect(known(), [(1, true)]);
      expect(lists.asked, hasLength(2));
    });
  });
}
