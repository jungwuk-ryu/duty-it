import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';

class _Widgets extends HomeWidgetService {
  _Widgets()
    : super(platform: HomeWidgetPlatform(platform: TargetPlatform.macOS));

  bool adds = true;
  final added = <HomeWidgetOffer>[];

  @override
  Future<bool> add(HomeWidgetOffer offer) async {
    added.add(offer);
    return adds;
  }
}

/// From the first of December 2026 to the third of January.
const _ids =
    'D D E E O O N N O O D D E O D D E E sk O N N N O V D D N N O O E E D';

void main() {
  group('the preview is the widget', () {
    Future<void> pump(
      WidgetTester tester,
      HomeWidgetSize size, {
      String ids = _ids,
      String now = '2026-12-28 12:00',
      bool isDark = false,
    }) => tester.pumpWidget(
      MaterialApp(
        theme: isDark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: Center(
            child: DutyWidgetPreview(
              roster: ids.isEmpty
                  ? DutyRoster.empty
                  : dutyRoster('2026-12-01', ids),
              timing: const DutyTiming(commuteMinutes: 40),
              size: size,
              now: dutyTime(now),
            ),
          ),
        ),
      ),
    );

    List<String> letters(WidgetTester tester) => [
      for (final letter in tester.widgetList<DutyLetterText>(
        find.byType(DutyLetterText),
      ))
        letter.type.letter,
    ];

    testWidgets('of the next duty', (tester) async {
      await pump(tester, HomeWidgetSize.small);
      expect(find.text('오늘 밤 나이트'), findsOneWidget);
      expect(find.text('23:00 – 07:00'), findsOneWidget);
      expect(find.text('10시간 20분'), findsOneWidget);
      expect(find.text('출발까지'), findsOneWidget);

      await pump(tester, HomeWidgetSize.small, now: '2027-01-03 16:00');
      expect(find.text('오늘 근무 끝'), findsOneWidget);
      expect(find.text('다음 근무 미정'), findsOneWidget);
    });

    testWidgets('of two weeks', (tester) async {
      await pump(tester, HomeWidgetSize.medium);
      expect(find.text('12월–1월'), findsOneWidget);
      expect(find.text('다음 쉬는 날 31일'), findsOneWidget);
      expect(letters(tester).join(), 'DNNOOEED');
      expect(find.text('9'), findsOneWidget);
    });

    testWidgets('of the month, with nothing of why someone is away', (
      tester,
    ) async {
      await pump(tester, HomeWidgetSize.large, isDark: true);
      expect(find.text('12월'), findsOneWidget);
      expect(find.text('나이트 7 · 쉬는 날 11'), findsOneWidget);
      expect(letters(tester), contains('휴'));
      expect(letters(tester), isNot(contains('병')));
    });

    testWidgets('of a phone without a roster', (tester) async {
      await pump(tester, HomeWidgetSize.small, ids: '');
      expect(find.text('근무표를 넣어 주세요'), findsOneWidget);
      await pump(tester, HomeWidgetSize.medium, ids: '');
      expect(find.text('내 근무'), findsOneWidget);
      expect(find.text('근무표를 넣어 주세요'), findsOneWidget);
      await pump(tester, HomeWidgetSize.large, ids: '');
      expect(find.text('12월 근무표가 아직 없어요'), findsOneWidget);
      expect(find.text('근무표 넣기'), findsOneWidget);
    });
  });

  group('in the app', () {
    late DutySpaceFixture duty;
    late _Widgets widgets;

    Future<void> open(WidgetTester tester, {String ids = _ids}) async {
      duty = await DutySpaceFixture.open(ids: ids);
      widgets = _Widgets();
      Get.put<HomeWidgetService>(widgets, permanent: true);
    }

    tearDown(closeDutySpace);

    HomeWidgetSize shown(WidgetTester tester) =>
        tester.widget<DutyWidgetPreview>(find.byType(DutyWidgetPreview)).size;

    testWidgets('the settings show it at the size that is chosen', (
      tester,
    ) async {
      await open(tester);
      await pumpDutyPage(
        tester,
        const HomeWidgetSettingsView(),
        size: const Size(390, 1800),
      );
      expect(find.text('내 근무'), findsOneWidget);
      expect(shown(tester), HomeWidgetSize.small);
      for (final (label, size) in [
        ('2주', HomeWidgetSize.medium),
        ('한 달', HomeWidgetSize.large),
      ]) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(shown(tester), size);
      }
      // The first of the cards.
      await tester.tap(find.text('홈 화면에 추가하기').first);
      await tester.pumpAndSettle();
      expect(widgets.added.single.kind, HomeWidgetKind.duty);
      expect(widgets.added.single.size, HomeWidgetSize.large);
    });

    testWidgets('the settings keep it from whoever has no duties', (
      tester,
    ) async {
      await open(tester, ids: '');
      await pumpDutyPage(tester, const HomeWidgetSettingsView());
      expect(find.byType(DutyWidgetPreview), findsNothing);
      expect(find.text('내 일정'), findsWidgets);

      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      await tester.pumpWidget(const SizedBox());
      await pumpDutyPage(tester, const HomeWidgetSettingsView());
      expect(find.byType(DutyWidgetPreview), findsOneWidget);
    });

    testWidgets('the offer shows the person\'s own weeks, then how to', (
      tester,
    ) async {
      await open(tester);
      widgets.adds = false;
      await pumpDutyPage(tester, const SizedBox());
      HomeWidgetOfferSheet.show(
        const HomeWidgetOffer(HomeWidgetKind.duty, size: HomeWidgetSize.medium),
      );
      await tester.pumpAndSettle();
      expect(find.text('이 근무표, 홈 화면에서도 볼까요?'), findsOneWidget);
      expect(shown(tester), HomeWidgetSize.medium);

      await tester.tap(find.text('홈 화면에 추가하기'));
      await tester.pumpAndSettle();
      expect(find.text('‘내 근무’ 위젯 추가하기'), findsOneWidget);
      // Tests run as on Android, where each size has a name of its own.
      expect(find.text('‘듀잇’에서 ‘2주 근무표’ 위젯을 끌어다 놓아요.'), findsOneWidget);
    });

    for (final (size, isDark, scale) in [
      (const Size(320, 568), false, 2.0),
      (const Size(390, 844), true, 1.0),
      (const Size(844, 390), false, 1.3),
      (const Size(1280, 800), true, 1.0),
    ]) {
      testWidgets('fits $size at $scale', (tester) async {
        await open(tester);
        await pumpDutyPage(
          tester,
          const HomeWidgetSettingsView(),
          size: size,
          isDark: isDark,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        for (final size in HomeWidgetSize.values) {
          HomeWidgetOfferSheet.show(
            HomeWidgetOffer(HomeWidgetKind.duty, size: size),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          Get.back<void>();
          await tester.pumpAndSettle();
        }
      });
    }
  });

  test('the steps name the size the system has it by', () {
    String last(TargetPlatform platform, HomeWidgetSize size) =>
        HomeWidgetGuide.steps(
          HomeWidgetKind.duty,
          size: size,
          platform: platform,
          systemVersion: 'Version 27.2 (Build 1)',
        ).last;
    expect(
      last(TargetPlatform.iOS, HomeWidgetSize.small),
      '‘듀잇’을 찾아 ‘내 근무’에서 작은 크기를 골라요.',
    );
    expect(
      last(TargetPlatform.android, HomeWidgetSize.large),
      '‘듀잇’에서 ‘한 달 근무표’ 위젯을 끌어다 놓아요.',
    );
  });
}
