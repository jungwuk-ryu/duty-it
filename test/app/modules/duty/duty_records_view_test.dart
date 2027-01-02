import 'package:duty_it/app/core/duty/duty_pay.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/off_quota_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/payslip_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/wage_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/year_map.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

/// December 2026, from its first day on, a Tuesday: nine days, eight evenings,
/// five nights and nine days off.
const _december =
    'D D E E O O D '
    'D D E N N N O '
    'O E E E O O D '
    'D D N N O O E '
    'E D O';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  Finder spoken(String text) => find.bySemanticsLabel(RegExp(text));

  Future<DutySpaceFixture> open(
    WidgetTester tester, {
    String ids = _december,
    String first = '2026-12-01',
    List<DutyType> types = const [],
    void Function(DutySpaceFixture duty)? before,
    // Tall enough for all of it.
    Size size = const Size(390, 3000),
    double textScale = 1,
    bool isDark = false,
  }) async {
    final duty = await DutySpaceFixture.open(
      now: '2026-12-28 12:00',
      first: first,
      ids: ids,
      types: types,
    );
    before?.call(duty);
    await pumpDutyPage(
      tester,
      const DutyRecordsView(),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    return duty;
  }

  group('a month', () {
    testWidgets('adds up what is on the calendar', (tester) async {
      await open(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('근무 22일 · 쉬는 날 9일'), findsOneWidget);
      expect(findText('나이트 5번, 쉬는 날 9일'), findsOneWidget);
      expect(find.text('지난달 채우고 비교하기'), findsOneWidget);
      expect(spoken('^나이트 5번\$'), findsOneWidget);
      // Twenty-two shifts of eight hours.
      expect(find.text('176시간'), findsOneWidget);
      expect(findText('초과 기록 없음'), findsOneWidget);
    });

    testWidgets('has the time worked from standby in its hours', (
      tester,
    ) async {
      const standby = DutyType(
        id: 'c1',
        letter: '콜',
        name: '콜 대기',
        kind: DutyKind.call,
        startMinute: 18 * 60,
        endMinute: 8 * 60,
      );
      await open(
        tester,
        ids: 'D E c1 O',
        types: const [standby],
        before: (duty) => duty.store.setCallOuts(dutyDate('2026-12-03'), [
          // From half past nine to ten past one.
          (start: 1290, end: 1510),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('19시간 40분'), findsOneWidget);
      expect(find.text('콜 대기 1 · 3시간 40분 근무'), findsOneWidget);
      // One hour of the evening, and all but half an hour of the call.
      expect(find.text('4시간 10분'), findsOneWidget);
    });

    testWidgets('names the days of a duty that is tapped', (tester) async {
      final duty = await open(tester);
      await tapDown(tester, spoken('^나이트 5번\$'));
      expect(duty.space.pickedCount.value, DutyCount.night);
      expect(findText('나이트 11–13, 24–25일'), findsOneWidget);
      await tapDown(tester, spoken('^나이트 5번\$'));
      expect(duty.space.pickedCount.value, isNull);
      expect(find.text('줄을 눌러 날짜 보기'), findsOneWidget);
    });

    testWidgets('keeps money covered until it is tapped', (tester) async {
      final duty = await open(
        tester,
        before: (duty) => duty.store.saveWage(const DutyWage(hourlyWon: 10000)),
      );
      expect(find.text('••••'), findsOneWidget);
      expect(find.textContaining('10,000원'), findsNothing);
      await tapDown(tester, find.text('••••'));
      expect(duty.space.showsPay.value, isTrue);
      // Eight evenings with an hour of night and five nights with seven, and
      // the night of Christmas.
      expect(find.text('26만 원'), findsOneWidget);
      expect(find.text('야간 43시간 × 50%'), findsOneWidget);
      expect(find.text('215,000원'), findsOneWidget);
      expect(find.text('40,000원'), findsOneWidget);
      await tapDown(tester, find.text('26만 원'));
      expect(find.text('••••'), findsOneWidget);
    });

    testWidgets('asks for the wage, and says so in hours before', (
      tester,
    ) async {
      final duty = await open(tester);
      expect(find.text('43시간'), findsOneWidget);
      expect(findText('휴일 8시간'), findsOneWidget);
      await tapDown(tester, find.text('시급 넣기'));
      expect(find.byType(WageSheet), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '3344000');
      await tester.pumpAndSettle();
      expect(find.text('÷ 209시간 = 통상시급 16,000원'), findsOneWidget);
      await tapDown(tester, find.text('저장하기'));
      expect(duty.store.wage.value.perHour, 16000);
      expect(find.byType(WageSheet), findsNothing);
      expect(find.text('••••'), findsOneWidget);
    });

    testWidgets('finds what a payslip has wrong', (tester) async {
      await open(tester);
      await tapDown(tester, find.text('급여명세서 맞춰 보기'));
      expect(find.byType(PayslipSheet), findsOneWidget);
      expect(find.text('명세서에 적힌 수를 넣어 주세요'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '4');
      await tester.pumpAndSettle();
      expect(find.textContaining('1번'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('holds the days off against what the hospital gives', (
      tester,
    ) async {
      final duty = await open(tester);
      // Eight weekend days and Christmas.
      expect(findText('기준 9일과 같음'), findsOneWidget);
      expect(findText('오프 기준은 토·일·공휴일 수만큼'), findsOneWidget);
      await tapDown(tester, find.text('바꾸기'));
      expect(find.byType(OffQuotaSheet), findsOneWidget);
      await tapDown(tester, find.text('매달 같은 수'));
      expect(duty.store.monthlyOffDays.value, 9);
      await tapDown(
        tester,
        find.descendant(
          of: find.byType(OffQuotaSheet),
          matching: find.byIcon(Icons.add_rounded),
        ),
      );
      await tapDown(
        tester,
        find.descendant(
          of: find.byType(OffQuotaSheet),
          matching: find.byIcon(Icons.add_rounded),
        ),
      );
      expect(duty.store.monthlyOffDays.value, 11);
      expect(findText('12월 기준 11일, 받은 오프 9일'), findsOneWidget);
      await tester.tapAt(const Offset(195, 30));
      await tester.pumpAndSettle();
      expect(findText('기준 11일보다 2일 적음'), findsOneWidget);
    });

    testWidgets('warns of the rest that is too short', (tester) async {
      await open(tester);
      expect(
        findTextContaining('12월 30일 (수) 데이, 쉬는 시간이 8시간뿐이에요'),
        findsOneWidget,
      );
      expect(findText('1번, 12/30'), findsOneWidget);
      expect(findText('2번 중 2번 지킴'), findsOneWidget);
      await tapDown(tester, find.text('자세히'));
      expect(find.byType(DutyDaySheet), findsOneWidget);
      expect(find.text('12월 30일 (수)'), findsOneWidget);
    });

    testWidgets('says when all of it was rested', (tester) async {
      await open(tester, ids: List.filled(31, 'D').join(' '));
      expect(findText('이번 달 회복 시간 모두 지켜짐'), findsOneWidget);
      expect(findText('이 달에는 쉬는 날 없음'), findsOneWidget);
      expect(findText('기준 9일보다 9일 적음'), findsOneWidget);
      expect(find.textContaining('중 회복일'), findsNothing);
    });

    testWidgets('says little about a month that has barely begun', (
      tester,
    ) async {
      final duty = await open(tester, ids: 'D D');
      expect(find.text('12월은 아직 2일만 채움'), findsOneWidget);
      expect(find.text('회복 가드'), findsNothing);
      expect(find.text('캡처로 옮겨오기'), findsOneWidget);
      await tapDown(tester, find.text('칠해서 채우기'));
      expect(duty.tabs.opened, [MainViewController.dutyCalendar]);
      expect(duty.space.isPainting.value, isTrue);
      duty.calendar.showMonth(DateTime(2026, 11));
      await tester.pumpAndSettle();
      expect(find.text('11월 근무표 없음'), findsOneWidget);
    });
  });

  group('a year', () {
    testWidgets('shows its days, and what stands out among them', (
      tester,
    ) async {
      final duty = await open(tester);
      await tester.tap(spoken('^연간 기록'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(YearMap), findsOneWidget);
      expect(find.text('2026년'), findsOneWidget);
      for (final focus in YearFocus.values) {
        await tapDown(tester, find.text(focus.label).first);
        expect(duty.space.yearFocus.value, focus);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('does not say that days to come are over', (tester) async {
      // Christmas is over, the last days of the month are not.
      await open(tester, before: (duty) => duty.space.isYearly.value = true);
      expect(findText('근무 22일'), findsOneWidget);
      expect(findTextContaining('쉬는 날 9일 · 한 주 평균'), findsOneWidget);
      expect(findText('1일 근무'), findsOneWidget);
      for (final focus in YearFocus.values) {
        await tapDown(tester, find.text(focus.label).first);
        for (final past in ['일한 날', '쉰 날', '일했어요', '쉬었어요']) {
          expect(findTextContaining(past), findsNothing);
          expect(spoken(past), findsNothing);
        }
      }
    });

    testWidgets('leads to a month that is tapped', (tester) async {
      final duty = await open(
        tester,
        first: '2026-11-01',
        ids: '${List.filled(30, 'D').join(' ')} $_december',
        before: (duty) => duty.space.isYearly.value = true,
      );
      await tapDown(tester, spoken('^11월').first);
      expect(duty.space.isYearly.value, isFalse);
      expect(duty.calendar.currentDate.month, 11);
      expect(find.text('근무 30일 · 쉬는 날 0일'), findsOneWidget);
    });

    testWidgets('gives the holidays as text', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await open(tester, before: (duty) => duty.space.isYearly.value = true);
      await tapDown(tester, find.text('글로 복사'));
      expect(copied, '2026년 공휴일 1일 중 1일 근무\n성탄절 12/25 나이트');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('has nothing to say before there is a month', (tester) async {
      final duty = await open(
        tester,
        ids: '',
        before: (duty) => duty.space.isYearly.value = true,
      );
      expect(tester.takeException(), isNull);
      expect(findText('아직 채운 달 없음'), findsOneWidget);
      expect(find.text(YearFocus.nights.label), findsNothing);
      await tapDown(tester, find.text('칠해서 채우기'));
      expect(duty.tabs.opened, [MainViewController.dutyCalendar]);
    });
  });

  for (final (name, size, scale, dark) in [
    ('a small phone', const Size(320, 568), 1.0, false),
    ('large text', const Size(360, 780), 2.0, false),
    ('the largest text in the dark', const Size(390, 844), 3.1, true),
    ('a tablet', const Size(1000, 700), 1.0, true),
  ]) {
    testWidgets('fits $name', (tester) async {
      final duty = await open(
        tester,
        size: size,
        textScale: scale,
        isDark: dark,
        types: const [
          DutyType(
            id: 's1',
            letter: '수',
            name: '수면 오프',
            kind: DutyKind.leave,
            sleepLeaveNights: 4,
          ),
        ],
        before: (duty) {
          duty.store
            ..saveWage(const DutyWage(monthlyWon: 3344000))
            ..setOvertime(dutyDate('2026-12-02'), 65)
            ..setOvertime(dutyDate('2026-12-08'), 20);
          duty.space.showsPay.value = true;
        },
      );
      Future<void> look() async {
        expect(tester.takeException(), isNull);
        for (var i = 0; i < 12; i++) {
          await tester.drag(
            find.byType(CustomScrollView),
            Offset(0, -size.height * .7),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }

      await look();
      duty.space.isYearly.value = true;
      await tester.pumpAndSettle();
      await look();
    });
  }
}
