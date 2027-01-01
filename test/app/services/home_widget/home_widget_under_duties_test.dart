import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/candidacy_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_firebase_auth.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/memory_box.dart';

const _channel = MethodChannel('test/under_duties');

Event _event(int id, String title, String from, [String? to]) =>
    Event.fromJson({
      'id': id,
      'title': title,
      'eventType': 'CONFERENCE',
      'startAt': '${from}T09:00:00',
      'endAt': '${to ?? from}T18:00:00',
      'isBookmarked': true,
    });

final _congress = _event(1, '간호 컨퍼런스', '2026-12-16', '2026-12-17');

/// A posting that closes at the end of [day].
JobPosting _posting(int id, String company, String day) => postingOf(
  id,
  company,
  until: day,
).copyWith(expiresAt: DateTime.parse('${day}T23:59:59+09:00'));

final _ieum = _posting(2, '이음병원', '2026-12-11');

/// What stands under the duties, on its way to the widgets.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late DutySpaceFixture duty;
  late LocalBox box;
  late FakeFirebaseAuth auth;
  late HomeWidgetService service;
  late List<MethodCall> sent;

  /// What the server knows of bookmarks, or nothing without a connection.
  late WidgetSchedule? bookmarks;

  setUp(() {
    sent = [];
    messenger.setMockMethodCallHandler(_channel, (call) async {
      sent.add(call);
      return call.method == 'installed' ? <Object?>[] : null;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(_channel, null);
    await auth.changes.close();
  });

  /// What the widgets were given, one after the other.
  List<Map<String, dynamic>> saved() => [
    for (final call in sent)
      if (call.method == 'save' && call.arguments['file'] == 'under_duty')
        jsonDecode(call.arguments['text'] as String) as Map<String, dynamic>,
  ];

  /// The entries of the last of them, as `치과 12-10` or `학회 12-16~17`.
  List<String> entries() => [
    for (final entry
        in (saved().last['entries'] as List).cast<Map<String, dynamic>>())
      '${(entry['names'] as List).first} ${(entry['from'] as String).substring(5)}'
          '${entry['from'] == entry['to'] ? '' : '~${(entry['to'] as String).substring(8)}'}',
  ];

  DateTime clock() => duty.now.subtract(const Duration(hours: 9));

  Future<void> serve(WidgetTester tester, {String? uid = 'A'}) async {
    auth = FakeFirebaseAuth()..signInAs(uid);
    service = Get.put(
      HomeWidgetService(
        platform: HomeWidgetPlatform(
          channel: _channel,
          platform: TargetPlatform.iOS,
        ),
        auth: auth,
        box: box,
        loadSchedule: (_) async => bookmarks,
        canPresent: () => false,
        logEvent: (_, _) {},
        now: clock,
      ),
      permanent: true,
    );
    await tester.pump();
  }

  /// Opens the main screen and lets what follows from it settle.
  Future<void> show(WidgetTester tester) async {
    service.markNavigationReady();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 501));
  }

  /// The app was closed and is opened again.
  Future<void> restart(WidgetTester tester, {String? uid = 'A'}) async {
    await Get.delete<HomeWidgetService>(force: true);
    sent.clear();
    await serve(tester, uid: uid);
    await show(tester);
  }

  WidgetSchedule scheduleOf(List<WidgetScheduleItem> items) =>
      WidgetSchedule.of(items, now: clock());

  void start(
    String name,
    Future<void> Function(WidgetTester tester) body, {
    String? uid = 'A',
  }) => testWidgets(name, (tester) async {
    duty = await DutySpaceFixture.open(ids: 'D D O O E E O O N N N O O D D O');
    duty.phoneCalendar.events = [
      phoneEvent('치과', DateTime(2026, 12, 10), hours: '10:00-11:00'),
      phoneEvent('제주 여행', DateTime(2026, 12, 12), to: DateTime(2026, 12, 13)),
    ];
    bookmarks = scheduleOf([.fromEvent(_congress), .fromJob(_ieum)]);
    box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    await serve(tester, uid: uid);
    await body(tester);
    closeDutySpace();
  });

  const shortly = Duration(milliseconds: 501);

  start('are one’s own first, and what was bookmarked', (tester) async {
    expect(saved(), isEmpty);
    await show(tester);
    expect(entries(), [
      '제주 여행 12-12~13',
      '치과 12-10',
      '간호 컨퍼런스 12-16~17',
      '이음병원 12-11',
    ]);
  });

  start('have all days of a bookmark, though it does not say it is one', (
    tester,
  ) async {
    bookmarks = scheduleOf([
      .fromEvent(_event(3, '인턴십', '2026-12-14', '2026-12-18')),
    ]);
    await show(tester);
    expect(entries(), contains('인턴십 12-14~18'));
  });

  start('hold an appointment that is in Duit alone', (tester) async {
    duty.phoneCalendar
      ..isAllowed = false
      ..willAllow = false;
    await show(tester);
    expect(entries(), ['간호 컨퍼런스 12-16~17', '이음병원 12-11']);
    await duty.plans.add(Plan(title: '부산', day: dutyDate('2026-12-20')));
    await duty.plans.add(Plan(title: '여름휴가', day: dutyDate('2027-07-20')));
    await tester.pump(shortly);
    expect(entries(), ['부산 12-20', '간호 컨퍼런스 12-16~17', '이음병원 12-11']);
  });

  start('follow what the calendar is told to leave out', (tester) async {
    await show(tester);
    duty.settings.calendarJobs.value = false;
    await tester.pump(shortly);
    expect(entries(), isNot(contains('이음병원 12-11')));
    duty.settings.calendarEventDays.value = false;
    await tester.pump(shortly);
    expect(entries(), ['제주 여행 12-12~13', '치과 12-10']);
    duty.settings.hiddenDeviceCalendars.value = const ['mine'];
    await tester.pump(shortly);
    expect(entries(), isEmpty);
    duty.settings.hiddenDeviceCalendars.value = const [];
    await tester.pump(shortly);
    expect(entries(), hasLength(2));
    duty.settings.includeDeviceEvents.value = false;
    await tester.pump(shortly);
    expect(entries(), isEmpty);
  });

  start('keep to the appointments of a nurse, as their calendar', (
    tester,
  ) async {
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await show(tester);
    expect(entries(), ['제주 여행 12-12~13', '치과 12-10']);
    duty.calendar.toggleLayer(CalendarLayer.jobs);
    await tester.pump(shortly);
    expect(entries(), ['제주 여행 12-12~13', '치과 12-10', '이음병원 12-11']);
    // Opened for a bookmark, the calendar shows more for the moment.
    duty.calendar.openFor(bookmarksOnly: true);
    await service.underDuties.again();
    await tester.pump(shortly);
    expect(entries(), hasLength(3));
  });

  start('look into the phone only when something is new there', (tester) async {
    await show(tester);
    final phone = duty.phoneCalendar;
    final before = phone.looks;
    for (final id in ['D', 'E', 'N']) {
      duty.store.setDuties({dutyDate('2026-12-16'): id});
      await tester.pump(shortly);
    }
    expect(phone.looks, before);

    phone.events = [phoneEvent('미용실', DateTime(2026, 12, 9))];
    phone.revision.value++;
    await tester.pump(shortly);
    expect(entries(), contains('미용실 12-09'));
    expect(phone.looks, before + 1);

    // Whoever comes back may have been in the phone's own calendar.
    phone.events = [phoneEvent('헬스', DateTime(2026, 12, 9))];
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(shortly);
    expect(entries(), contains('헬스 12-09'));
  });

  start('reach as far as a widget can be turned', (tester) async {
    await show(tester);
    final (from, to) = duty.phoneCalendar.looked!;
    // From the week of the first of November to the end of January's last one.
    expect(from, DateTime(2026, 11));
    expect(to, DateTime(2027, 2, 7));
    // A roster that goes on takes the widgets along.
    duty.store.setDuties({dutyDate('2027-01-10'): 'D'});
    await tester.pump(shortly);
    expect(duty.phoneCalendar.looked!.$2, DateTime(2027, 3, 7));
  });

  start('keep the bookmarks of last time without a connection', (tester) async {
    await show(tester);
    bookmarks = null;
    await restart(tester);
    expect(entries(), [
      '제주 여행 12-12~13',
      '치과 12-10',
      '간호 컨퍼런스 12-16~17',
      '이음병원 12-11',
    ]);

    // They are not somebody else's.
    await restart(tester, uid: 'B');
    expect(entries(), ['제주 여행 12-12~13', '치과 12-10']);
  });

  start('let go of a bookmark that is gone', (tester) async {
    await show(tester);
    bookmarks = scheduleOf([.fromEvent(_congress)]);
    await service.refreshSchedule();
    await tester.pump(shortly);
    expect(entries(), isNot(contains('이음병원 12-11')));
    bookmarks = null;
    await restart(tester);
    expect(entries(), isNot(contains('이음병원 12-11')));
  });

  start('keep what is over as far as the calendar had it', (tester) async {
    final over = _event(8, '지난 학회', '2026-12-02', '2026-12-03');
    duty.calendar.bookmarksSeen = (
      events: [over, _event(9, '지운 행사', '2026-12-20')],
      jobs: [_posting(7, '한빛의료원', '2026-12-04')],
    );
    await show(tester);
    expect(entries(), containsAll(['지난 학회 12-02~03', '한빛의료원 12-04']));
    // What is ahead and not among the bookmarks any more was let go of.
    expect(entries(), isNot(contains('지운 행사 12-20')));
  });

  start('are only one’s own for a guest', (tester) async {
    await show(tester);
    expect(entries(), ['제주 여행 12-12~13', '치과 12-10']);
  }, uid: null);

  start('leave nothing of an account behind', (tester) async {
    await show(tester);
    await service.clear();
    expect(saved().last, {'version': 1});
    expect(
      jsonEncode(box.keys.map(box.read<Object?>).toList()),
      isNot(contains('이음병원')),
    );
    auth.signInAs(null);
    bookmarks = null;
    await tester.pump(shortly);
    expect(entries(), ['제주 여행 12-12~13', '치과 12-10']);
  });

  start('make room for the duties alone', (tester) async {
    await show(tester);
    await service.underDuties.choose(const UnderNothing());
    expect(saved().last, {'version': 1});
    await restart(tester);
    expect(service.underDuties.choice.value, const UnderNothing());
    expect(saved().single, {'version': 1});

    await service.underDuties.choose(const UnderEntries());
    expect(entries(), hasLength(4));
    await restart(tester);
    expect(service.underDuties.choice.value, const UnderEntries());
  });

  group('of a friend', () {
    late FriendSpace space;

    void start(String name, Future<void> Function(WidgetTester tester) body) =>
        testWidgets(name, (tester) async {
          space = await FriendSpace.open();
          duty = space.duty;
          duty.phoneCalendar.events = [
            phoneEvent('치과', DateTime(2026, 12, 10), hours: '10:00-11:00'),
          ];
          bookmarks = null;
          box = LocalBox.open(MemoryStorage());
          await box.initStorage;
          await serve(tester);
          await show(tester);
          await service.underDuties.choose(UnderFriend(space.numbers['김서연']!));
          await body(tester);
          closeDutySpace();
        });

    Map<String, dynamic>? friend() =>
        saved().last['friend'] as Map<String, dynamic>?;
    List<String> days() => [
      for (final day
          in (friend()!['days'] as List).cast<Map<String, dynamic>>())
        '${(day['day'] as String).substring(8)}${day['letter']}'
            '${day['isShared'] == true ? '!' : ''}',
    ];

    start('are their duties, and the days off with them', (tester) async {
      expect(friend()!['title'], '아래는 김서연님 근무');
      expect(days().take(7), [
        '08D',
        '09O!',
        '10O',
        '11D',
        '12D',
        '13O!',
        '14D',
      ]);
      expect(saved().last, isNot(contains('entries')));

      space.people['김서연']!.works('2026-12-13', 'E');
      await space.service.refresh();
      await tester.pump(shortly);
      expect(days().take(7), [
        '08D',
        '09O!',
        '10O',
        '11D',
        '12D',
        '13E',
        '14D',
      ]);
      duty.store.setDuties({dutyDate('2026-12-10'): 'O'});
      await tester.pump(shortly);
      expect(days()[2], '10O!');
    });

    start('are chosen for good', (tester) async {
      await restart(tester);
      expect(friend()!['name'], '김서연님');
    });

    start('are gone with them', (tester) async {
      space.asks('김서연', 'DELETE', '/v1/friends/${space.numberFor('김서연')}');
      await space.service.refresh();
      await tester.pump(shortly);
      // Nobody asked for appointments in their place.
      expect(saved().last, {'version': 1});
      expect(service.underDuties.shown.value, const NothingUnderDuties());
      // Whoever was chosen may come back.
      expect(service.underDuties.choice.value, isA<UnderFriend>());
    });

    start('are gone with the account', (tester) async {
      await service.clear();
      expect(saved().last, {'version': 1});
    });

    start('are chosen on the page of the widgets', (tester) async {
      await service.underDuties.choose(const UnderEntries());
      await pumpDutyPage(
        tester,
        const HomeWidgetSettingsView(),
        size: const Size(390, 2400),
      );
      await tester.tap(find.text('2주'));
      await tester.pumpAndSettle();
      Iterable<ChoiceTag> tags() =>
          tester.widgetList<ChoiceTag>(find.byType(ChoiceTag));
      String picked() => tags().singleWhere((tag) => tag.isOn).label;

      expect(tags().map((tag) => tag.label), ['일정', '근무만', '김서연', '박지우']);
      expect(picked(), '일정');
      expect(find.text('치과'), findsOneWidget);
      await tester.tap(find.text('김서연'));
      await tester.pumpAndSettle();
      expect(picked(), '김서연');
      expect(find.text('아래는 김서연님 근무'), findsOneWidget);
      expect(find.text('치과'), findsNothing);
      expect(friend()!['name'], '김서연님');

      // Nothing stands there of somebody who is no friend any more.
      space.asks('김서연', 'DELETE', '/v1/friends/${space.numberFor('김서연')}');
      await space.service.refresh();
      await tester.pump(shortly);
      await tester.pumpAndSettle();
      expect(tags().map((tag) => tag.label), ['일정', '근무만', '박지우']);
      expect(picked(), '근무만');
      expect(find.text('아래는 김서연님 근무'), findsNothing);
      await closeFriends(tester);
    });
  });
}
