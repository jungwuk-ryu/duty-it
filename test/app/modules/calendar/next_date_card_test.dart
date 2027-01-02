import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/next_date.dart';
import 'package:duty_it/app/modules/calendar/widgets/next_date_card.dart';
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
import '../../../helpers/shown_text.dart';

Event _event(int id, String title, String closes) => Event.fromJson({
  'id': id,
  'title': title,
  'eventType': 'EDUCATION',
  'eventTypeName': '교육',
  'recruitmentEndAt': closes,
  'isBookmarked': true,
});

final _lecture = _event(1, '신규간호사 취업 특강', '2026-12-29T18:00:00');
final _camp = _event(2, '간호대학생 겨울 캠프', '2027-01-08T23:59:00');
final _gana = postingOf(3, '가나대학교병원', until: '2026-12-31');

void main() {
  tearDown(closeDutySpace);

  NextDate? after(String now, {List<CalendarEntry> known = const []}) {
    final at = dutyTime(now);
    return NextDate.after(
      at,
      closes: WidgetSchedule.of([
        WidgetScheduleItem.fromEvent(_lecture),
        WidgetScheduleItem.fromEvent(_camp),
      ], now: at.seoulInstant).closing(at.seoulInstant),
      known: known,
    );
  }

  CalendarEntry interview(String first, [String? last]) => CalendarEntry(
    type: CalendarEntryType.application,
    title: '가나대학교병원 면접',
    startDate: dutyDate(first),
    endDate: dutyDate(last ?? first),
    application: (posting: 3, step: SelectionStep.interview, place: '가나대학교병원'),
  );

  group('what comes next', () {
    test('is what closes first, by the clock where a time is known', () {
      final next = after('2026-12-28 12:00')!;
      expect(next.title, _lecture.title);
      expect(next.detail, '모집 마감 · 12월 29일 (화) 18:00');
      expect(next.leftAt(dutyTime('2026-12-28 12:00')), [(30, '시간')]);
      expect(next.leftAt(dutyTime('2026-12-26 12:00')), [(3, '일')]);
      expect(next.leftAt(dutyTime('2026-12-29 17:15')), [(45, '분')]);
    });

    test('is the next one once it has closed', () {
      expect(after('2026-12-29 17:59')!.title, _lecture.title);
      final next = after('2026-12-29 18:00')!;
      expect(next.title, _camp.title);
      // The minute before midnight is the whole day.
      expect(next.detail, '모집 마감 · 1월 8일 (금)');
      expect(
        after('2027-01-08 23:50')!.leftAt(dutyTime('2027-01-08 23:50')),
        isEmpty,
      );
      expect(after('2027-01-09 00:00'), isNull);
    });

    test('is an interview that comes before', () {
      final next = after('2026-12-30 09:00', known: [interview('2027-01-07')])!;
      expect(next.title, '가나대학교병원 면접');
      expect(next.label, '면접까지');
      expect(next.detail, '1월 7일 (목)');
    });

    test('is there on each of the days an interview may be on', () {
      final known = [interview('2027-01-04', '2027-01-05')];
      final next = after('2027-01-03 09:00', known: known)!;
      expect(next.label, '첫날까지');
      expect(next.detail, '1월 4일 (월) ~ 1월 5일 (화)');
      expect(after('2027-01-05 20:00', known: known)!.title, next.title);
      expect(after('2027-01-06 00:00', known: known)!.title, _camp.title);
    });

    test('is never an appointment of one\'s own', () {
      expect(
        after(
          '2026-12-29 12:00',
          known: [
            CalendarEntry(
              type: CalendarEntryType.device,
              title: '치과',
              startDate: dutyTime('2026-12-29 13:00'),
              endDate: dutyTime('2026-12-29 14:00'),
            ),
          ],
        )!.title,
        _lecture.title,
      );
    });
  });

  group('the card', () {
    DateTime? asked;

    /// At noon of the 29th of December. Nothing is known without [bookmarks].
    Future<DutySpaceFixture> open(
      WidgetTester tester, {
      List<WidgetScheduleItem>? bookmarks = const [],
      bool isSignedIn = true,
      bool hasApplied = false,
      double textScale = 1,
    }) async {
      final duty = await openCandidacies(
        tester,
        applied: [if (hasApplied) _gana],
      );
      final service = Get.put<HomeWidgetService>(
        HomeWidgetService(
          platform: HomeWidgetPlatform(platform: TargetPlatform.macOS),
          auth: FakeFirebaseAuth(),
        ),
      );
      final now = duty.now.seoulInstant;
      service.schedule.value = !isSignedIn
          ? WidgetSchedule.signedOut(now: now)
          : bookmarks == null
          ? null
          : WidgetSchedule.of(bookmarks, now: now);
      asked = null;
      await pumpDutyPage(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: NextDateCard(onDay: (day) => asked = day),
          ),
        ),
        textScale: textScale,
        routes: [GetPage(name: '/login', page: () => const Text('로그인 화면'))],
      );
      return duty;
    }

    testWidgets('counts down and opens the day', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, bookmarks: [WidgetScheduleItem.fromEvent(_lecture)]);
      expect(findText(_lecture.title), findsOneWidget);
      expect(find.text('마감까지'), findsOneWidget);
      await tester.tap(
        find.bySemanticsLabel(
          '신규간호사 취업 특강, 모집 마감 · 12월 29일 (화) 18:00, 마감까지 6시간',
        ),
      );
      expect(asked, dutyDate('2026-12-29'));
      handle.dispose();
      closeDutySpace();
    });

    testWidgets('leaves out what was applied for', (tester) async {
      final bookmarks = [WidgetScheduleItem.fromJob(_gana)];
      await open(tester, bookmarks: bookmarks, hasApplied: true);
      expect(find.text('다가오는 마감 없음'), findsOneWidget);
      closeDutySpace();
    });

    testWidgets('leads to the events where nothing is bookmarked', (
      tester,
    ) async {
      final duty = await open(tester);
      expect(findText('행사와 공고를 북마크하면 표시'), findsOneWidget);
      await tester.tap(find.text('찾기'));
      await tester.pumpAndSettle();
      expect(duty.tabs.opened, [MainViewController.events]);
      closeDutySpace();
    });

    testWidgets('leads a guest to signing in', (tester) async {
      await open(tester, isSignedIn: false);
      await tester.tap(find.text('로그인'));
      await tester.pumpAndSettle();
      expect(find.text('로그인 화면'), findsOneWidget);
      closeDutySpace();
    });

    testWidgets('does not say that there is nothing before it is known', (
      tester,
    ) async {
      await open(tester, bookmarks: null);
      expect(find.text('다가오는 마감 없음'), findsNothing);
      expect(find.text('12월 29일'), findsOneWidget);
      expect(find.text('화요일'), findsOneWidget);
      closeDutySpace();
    });

    testWidgets('is as high whatever it says', (tester) async {
      for (final bookmarks in [
        null,
        <WidgetScheduleItem>[],
        [WidgetScheduleItem.fromEvent(_lecture)],
      ]) {
        await open(tester, bookmarks: bookmarks);
        expect(
          tester.getSize(find.byType(NextDateCard)).height,
          NextDateCard.height + 22,
        );
        closeDutySpace();
      }
    });

    testWidgets('holds large text', (tester) async {
      await open(
        tester,
        bookmarks: [WidgetScheduleItem.fromEvent(_lecture)],
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      closeDutySpace();
    });
  });
}
