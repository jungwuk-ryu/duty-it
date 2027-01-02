import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_week_layout.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_lines.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/modules/home_widget/widgets/widget_paper_ground.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_paper.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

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
      WidgetUnderDuties under = const NothingUnderDuties(),
      Decor? decor,
      bool hidesNames = false,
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
              under: under,
              decor: decor,
              hidesNames: hidesNames,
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

    /// How high the letters of the duties stand, which follow their bars.
    double letterSize(WidgetTester tester) =>
        tester.widget<DutyLetterText>(find.byType(DutyLetterText).first).size;

    CalendarChip chip(
      String label,
      String first, {
      String? last,
      CalendarEntryType type = CalendarEntryType.device,
    }) => CalendarChip(
      type: type,
      label: label,
      firstDay: dutyDate(first),
      lastDay: dutyDate(last ?? first),
      time: dutyDate(first),
    );

    EntriesUnderDuties entriesOf(List<CalendarChip> chips) =>
        EntriesUnderDuties.of(
          chips,
          from: dutyDate('2026-11-01'),
          to: dutyDate('2027-02-06'),
        );

    final entries = entriesOf([
      chip('치과', '2026-12-10'),
      chip('마감', '2026-12-29', type: CalendarEntryType.recruitmentEnd),
      chip('송년회', '2026-12-30', last: '2027-01-02'),
      chip('면접', '2027-01-05', type: CalendarEntryType.application),
    ]);
    List<String> names(WidgetTester tester) => [
      for (final band in tester.widgetList<DutyNameBand>(
        find.byType(DutyNameBand),
      ))
        '${band.mark.chip.label}${band.isPast ? '~' : ''}',
    ];

    testWidgets('has what is on under the weeks, and under its own days alone '
        'in a month', (tester) async {
      await pump(tester, HomeWidgetSize.medium, under: entries);
      expect(names(tester), ['마감', '송년회', '면접']);
      expect(find.text('송년회'), findsOneWidget);
      // One of the days it runs over is of the next month.
      await pump(tester, HomeWidgetSize.large, under: entries);
      expect(names(tester), ['치과~', '마감', '송년회']);
      final band = tester.widgetList<DutyNameBand>(find.byType(DutyNameBand));
      expect(band.last.mark.goesOn, isTrue);
      expect((band.last.mark.first, band.last.mark.last), (3, 4));
    });

    testWidgets('keeps names to itself where they are hidden', (tester) async {
      for (final size in [HomeWidgetSize.medium, HomeWidgetSize.large]) {
        await pump(tester, size, under: entries, hidesNames: true);
        expect(names(tester), hasLength(3));
        for (final name in ['치과', '마감', '송년회', '면접']) {
          expect(find.text(name), findsNothing);
        }
        // A flag would tell what it is about.
        expect(find.byIcon(Icons.flag_rounded), findsNothing);
      }
    });

    testWidgets('gives the duties all the room when nothing is on', (
      tester,
    ) async {
      final far = entriesOf([chip('여행', '2027-01-20')]);
      for (final size in [HomeWidgetSize.medium, HomeWidgetSize.large]) {
        await pump(tester, size);
        final full = letterSize(tester);
        await pump(tester, size, under: far);
        expect(letterSize(tester), full);
        await pump(tester, size, under: entries);
        expect(letterSize(tester), lessThanOrEqualTo(full));
        expect(tester.takeException(), isNull);
      }
    });

    group('on the paper of the calendar', () {
      WidgetPaperGround? paper(WidgetTester tester) =>
          tester.any(find.byType(WidgetPaperGround))
          ? tester.widget(find.byType(WidgetPaperGround))
          : null;

      Color inkOf(WidgetTester tester, String text) =>
          tester.widget<Text>(find.text(text).first).style!.color!;

      /// How far the last week ends above the edge.
      double leftFree(WidgetTester tester) {
        final bottom = tester.getBottomLeft(find.byType(DutyWidgetPreview)).dy;
        return bottom - tester.getBottomLeft(find.byType(Row).last).dy;
      }

      testWidgets('where there are weeks, and not under the sky of the hour', (
        tester,
      ) async {
        const decor = Decor(paperCode: 'grid');
        await pump(tester, HomeWidgetSize.small, decor: decor);
        expect(paper(tester), isNull);
        for (final size in [HomeWidgetSize.medium, HomeWidgetSize.large]) {
          await pump(tester, size);
          expect(paper(tester), isNull);
          await pump(tester, size, decor: decor);
          expect(paper(tester)!.look.paper, PlainPaper.grid);
          expect(paper(tester)!.ground, isNull);
        }
      });

      testWidgets('has the scene of the month, lit as in the calendar', (
        tester,
      ) async {
        const decor = Decor(paperCode: 'pxall');
        await pump(tester, HomeWidgetSize.large, decor: decor);
        expect(paper(tester)!.look.scene, PixelScene.snow);
        final byDay = inkOf(tester, '12월');
        await pump(tester, HomeWidgetSize.large, decor: decor, isDark: true);
        await tester.pumpAndSettle();
        expect(inkOf(tester, '12월'), isNot(byDay));
        expect(inkOf(tester, '12월').computeLuminance(), greaterThan(.8));
        await pump(
          tester,
          HomeWidgetSize.large,
          decor: const Decor(paperCode: 'pxall', isAlwaysNight: true),
        );
        await tester.pumpAndSettle();
        expect(inkOf(tester, '12월').computeLuminance(), greaterThan(.8));
        await pump(
          tester,
          HomeWidgetSize.medium,
          decor: decor,
          now: '2026-08-12 12:00',
        );
        expect(paper(tester)!.look.scene, PixelScene.sea);
      });

      testWidgets('leaves 콩이 a place where the weeks can spare it', (
        tester,
      ) async {
        const decor = Decor(paperCode: 'pxmoon');
        await pump(tester, HomeWidgetSize.large, decor: decor);
        expect(paper(tester)!.ground, WidgetGround.strip);
        expect(find.byType(Image), findsOneWidget);
        expect(leftFree(tester), moreOrLessEquals(40, epsilon: .5));

        // Not where the month runs over six weeks, or under two of them.
        await pump(
          tester,
          HomeWidgetSize.large,
          decor: decor,
          now: '2026-08-12 12:00',
        );
        expect(paper(tester)!.ground, isNull);
        expect(find.byType(Image), findsNothing);
        expect(leftFree(tester), moreOrLessEquals(8, epsilon: .5));
        await pump(tester, HomeWidgetSize.medium, decor: decor);
        expect(find.byType(Image), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says all the same without a roster', (tester) async {
        const decor = Decor(paperCode: 'pxsea');
        await pump(tester, HomeWidgetSize.medium, ids: '', decor: decor);
        expect(find.text('근무표를 넣어 주세요'), findsOneWidget);
        expect(paper(tester)!.look.scene, PixelScene.sea);
        await pump(tester, HomeWidgetSize.large, ids: '', decor: decor);
        expect(find.text('12월 근무표가 아직 없어요'), findsOneWidget);
        expect(paper(tester)!.look.scene, PixelScene.sea);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('has nothing under a month without a roster', (tester) async {
      await pump(tester, HomeWidgetSize.large, ids: '', under: entries);
      expect(find.text('12월 근무표가 아직 없어요'), findsOneWidget);
      expect(find.byType(DutyNameBand), findsNothing);
    });

    testWidgets('has a friend’s duties under mine', (tester) async {
      final theirs = SharedRoster.of(
        dutyRoster('2026-12-27', 'D D D O N N N O V E E'),
        from: dutyDate('2026-12-27'),
        to: dutyDate('2027-01-06'),
      );
      final days = [
        for (var i = 0; i < 11; i++)
          DutyRoster.dayAfter(dutyDate('2026-12-27'), i),
      ];
      final friend = FriendUnderDuties(
        name: '김서연',
        types: {for (final day in days) day: ?theirs.typeOn(day)},
        sharedOff: {dutyDate('2026-12-30')},
      );
      await pump(tester, HomeWidgetSize.medium, under: friend);
      expect(find.text('아래는 김서연님 근무'), findsOneWidget);
      expect(find.textContaining('다음 쉬는 날'), findsNothing);
      expect(find.text('연'), findsOneWidget);
      expect(letters(tester).join(), 'DNNOOEED');

      await pump(
        tester,
        HomeWidgetSize.medium,
        under: friend,
        hidesNames: true,
      );
      expect(find.text('아래는 친구 근무'), findsOneWidget);
      expect(find.textContaining('서연'), findsNothing);

      // The month has no word of whose they are, and room for its own note.
      await pump(tester, HomeWidgetSize.large, under: friend);
      expect(find.text('나이트 7 · 쉬는 날 11'), findsOneWidget);
    });

    testWidgets('does not speak of a friend whose days are not in sight', (
      tester,
    ) async {
      final type = dutyRoster(
        '2026-12-01',
        'D',
      ).typeOn(dutyDate('2026-12-01'))!;
      await pump(
        tester,
        HomeWidgetSize.medium,
        under: FriendUnderDuties(
          name: '김서연',
          types: {dutyDate('2026-12-01'): type},
          sharedOff: const {},
        ),
      );
      expect(find.text('다음 쉬는 날 31일'), findsOneWidget);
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

    testWidgets('the settings ask what is to stand under weeks of duties', (
      tester,
    ) async {
      await open(tester);
      await pumpDutyPage(
        tester,
        const HomeWidgetSettingsView(),
        size: const Size(390, 2400),
      );
      Iterable<ChoiceTag> tags() =>
          tester.widgetList<ChoiceTag>(find.byType(ChoiceTag));
      String picked() => tags().singleWhere((tag) => tag.isOn).label;

      expect(tags(), isEmpty);
      for (final size in ['2주', '한 달']) {
        await tester.tap(find.text(size));
        await tester.pumpAndSettle();
        // Without friends there is nobody to choose.
        expect(tags().map((tag) => tag.label), ['일정', '근무만']);
        expect(picked(), '일정');
      }
      await tester.tap(find.text('근무만'));
      await tester.pumpAndSettle();
      expect(picked(), '근무만');
      expect(widgets.underDuties.choice.value, const UnderNothing());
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

    testWidgets('the size that was chosen stays while it is out of sight', (
      tester,
    ) async {
      await open(tester);
      await pumpDutyPage(tester, const HomeWidgetSettingsView());
      await tester.tap(find.text('한 달'));
      await tester.pumpAndSettle();
      expect(shown(tester), HomeWidgetSize.large);
      final list = find.byType(Scrollable).first;
      await tester.fling(list, const Offset(0, -4000), 6000);
      await tester.pumpAndSettle();
      expect(find.byType(DutyWidgetPreview), findsNothing);
      await tester.fling(list, const Offset(0, 4000), 6000);
      await tester.pumpAndSettle();
      expect(shown(tester), HomeWidgetSize.large);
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
      expect(findText('‘듀잇’에서 ‘2주 근무표’ 끌어다 놓기'), findsOneWidget);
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
      '‘듀잇’의 ‘내 근무’에서 작은 크기 고르기',
    );
    expect(
      last(TargetPlatform.android, HomeWidgetSize.large),
      '‘듀잇’에서 ‘한 달 근무표’ 끌어다 놓기',
    );
  });
}
