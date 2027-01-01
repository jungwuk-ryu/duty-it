import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_lock_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

class _Widgets extends HomeWidgetService {
  _Widgets()
    : super(platform: HomeWidgetPlatform(platform: TargetPlatform.macOS));

  // An iPhone lets nobody but its owner add one.
  @override
  Future<bool> add(HomeWidgetOffer offer) async => false;
}

void main() {
  /// From the 28th of December 2026, a Monday.
  const ids = 'N N O O E E D';

  Future<void> pump(
    WidgetTester tester,
    String now, {
    String ids = ids,
    DutyTiming timing = const DutyTiming(commuteMinutes: 40),
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: DutyLockPreview(
            roster: ids.isEmpty
                ? DutyRoster.empty
                : dutyRoster('2026-12-28', ids),
            timing: timing,
            now: dutyTime(now),
          ),
        ),
      ),
    ),
  );

  testWidgets('counts down to a shift ahead', (tester) async {
    await pump(tester, '2026-12-28 21:41');
    expect(find.text('28일 (월)  N 출발까지 39분'), findsOneWidget);
    expect(find.text('21:41'), findsOneWidget);
    expect(find.text('오늘 밤 나이트'), findsOneWidget);
    expect(find.text('출발까지 39분'), findsOneWidget);
    expect(find.text('22:20 출발 · 23:00 시작'), findsOneWidget);
    expect([
      for (final letter in tester.widgetList<DutyLetterText>(
        find.byType(DutyLetterText),
      ))
        letter.type.letter,
    ], ids.split(' '));

    // Nobody guesses when to leave.
    await pump(tester, '2026-12-28 21:41', timing: const DutyTiming());
    expect(find.text('시작까지 1시간 19분'), findsOneWidget);
    expect(find.text('23:00 시작'), findsOneWidget);
  });

  testWidgets('fills up while the shift goes on, past midnight too', (
    tester,
  ) async {
    await pump(tester, '2026-12-29 03:00');
    expect(find.text('29일 (화)  N 퇴근까지 4시간 0분'), findsNothing);
    expect(find.textContaining('N 퇴근까지 4시간'), findsOneWidget);
    expect(find.text('나이트 근무 중'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .5,
    );
  });

  testWidgets('says when the next one is on a day off', (tester) async {
    await pump(tester, '2026-12-31 10:00');
    expect(find.text('31일 (목)  쉬는 날 · 내일 E 15:00'), findsOneWidget);
    expect(find.text('오늘은 쉬는 날'), findsOneWidget);
    expect(find.text('다음은 내일 이브닝'), findsOneWidget);
    expect(find.text('15:00 시작'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('asks for a roster where there is none', (tester) async {
    await pump(tester, '2026-12-31 10:00', ids: '');
    expect(find.text('근무표를 넣어 주세요'), findsOneWidget);
    expect(find.text('·'), findsNWidgets(7));
    expect(tester.takeException(), isNull);
  });

  group('in the settings', () {
    tearDown(closeDutySpace);

    Future<void> open(WidgetTester tester, {double textScale = 1}) async {
      await DutySpaceFixture.open(ids: 'D D E E O O N N O O D D E O D');
      Get.put<HomeWidgetService>(_Widgets(), permanent: true);
      await pumpDutyPage(
        tester,
        const HomeWidgetSettingsView(),
        size: const Size(390, 1800),
        textScale: textScale,
      );
    }

    testWidgets('an iPhone tells how to place it', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await open(tester);
      await tester.tap(find.text('잠금 화면'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyLockPreview), findsOneWidget);

      await tester.tap(find.text('잠금 화면에 놓는 법'));
      await tester.pumpAndSettle();
      expect(find.text('잠금 화면에 놓기'), findsOneWidget);
      expect(findTextContaining('‘내 근무’나 ‘이번 주’'), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('it fits large letters', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await open(tester, textScale: 2);
      await tester.tap(find.text('잠금 화면'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('an Android phone has none there', (tester) async {
      await open(tester);
      expect(find.text('한 달'), findsOneWidget);
      expect(find.text('잠금 화면'), findsNothing);
    });
  });

  test('the assistant has a button there from iOS 18 on', () {
    List<String> steps(String version, {bool hasAssistant = true}) =>
        HomeWidgetGuide.steps(
          HomeWidgetKind.duty,
          size: HomeWidgetSize.lock,
          hasAssistant: hasAssistant,
          platform: TargetPlatform.iOS,
          systemVersion: version,
        );
    expect(steps('Version 27.2 (Build 1)').last, contains('AI 콩이'));
    expect(steps('Version 17.5 (Build 21F79)'), hasLength(3));
    expect(steps('Version 27.2 (Build 1)', hasAssistant: false), hasLength(3));
  });
}
