import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home_widget/views/home_widget_settings_view.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/home_scene.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_banner.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

class _Jobs extends JobViewController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _Widgets extends HomeWidgetService {
  _Widgets()
    : super(platform: HomeWidgetPlatform(platform: TargetPlatform.macOS));

  bool adds = false;
  final added = <HomeWidgetOffer>[];
  int dismissed = 0;

  @override
  Future<bool> add(HomeWidgetOffer offer) async {
    added.add(offer);
    return adds;
  }

  @override
  Future<void> dismissBanner() async {
    dismissed++;
    showsBanner.value = false;
  }

  @override
  Future<void> setHidesNames(bool hides) async => hidesNames.value = hides;
}

void main() {
  final now = DateTime.now().toUtc();
  final tomorrow = DateTime.utc(now.year, now.month, now.day).add(
    // Korea may be a day ahead: well clear of either.
    const Duration(days: 9),
  );
  late _Widgets widgets;

  setUp(() {
    Get.reset();
    Get.testMode = true;
    widgets = _Widgets();
    Get.put<HomeWidgetService>(widgets);
    widgets.schedule.value = WidgetSchedule.of([
      WidgetScheduleItem(
        isEvent: false,
        id: 1,
        title: '무지개병원 병동 간호사 모집',
        dates: [WidgetDate(WidgetDateKind.closes, tomorrow)],
      ),
    ], now: now);
  });

  tearDown(Get.reset);

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(390, 844),
    bool dark = false,
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  const schedule = HomeWidgetOffer(HomeWidgetKind.schedule);

  testWidgets('the offer shows the person\'s own date', (tester) async {
    widgets.adds = true;
    await pump(tester, const SizedBox());
    HomeWidgetOfferSheet.show(schedule);
    await tester.pumpAndSettle();
    expect(find.text('이 마감, 홈 화면에서도 볼까요?'), findsOneWidget);
    expect(find.textContaining('채용 마감 · '), findsOneWidget);
    expect(find.text('무지개병원 병동 간호사 모집'), findsOneWidget);

    await tester.tap(find.text('홈 화면에 추가하기'));
    await tester.pumpAndSettle();
    expect(widgets.added.single.kind, HomeWidgetKind.schedule);
    expect(find.text('이 마감, 홈 화면에서도 볼까요?'), findsNothing);
  });

  testWidgets('shows how to add it where the system cannot', (tester) async {
    await pump(tester, const SizedBox());
    HomeWidgetOfferSheet.show(schedule);
    await tester.pumpAndSettle();
    await tester.tap(find.text('홈 화면에 추가하기'));
    await tester.pumpAndSettle();
    expect(find.text('‘내 일정’ 위젯 추가하기'), findsOneWidget);
    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    expect(find.text('‘내 일정’ 위젯 추가하기'), findsNothing);
  });

  testWidgets('plays the steps once, and each again when asked', (
    tester,
  ) async {
    await pump(tester, const SizedBox());
    HomeWidgetOfferSheet.show(schedule, showsGuide: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    double at() => tester.widget<HomeScene>(find.byType(HomeScene)).at;
    expect(at(), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(at(), 3);
    // The widget that was put there is the person's own.
    expect(find.text('무지개병원 병동 간호사 모집'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('^2단계')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(at(), inExclusiveRange(1, 2));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('다시 보기'));
    await tester.tap(find.text('다시 보기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(at(), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
  });

  testWidgets('a widget is not offered over a dialog, a sheet or typing', (
    tester,
  ) async {
    await pump(tester, const TextField());
    expect(HomeWidgetService.isScreenFree(), isTrue);

    HomeWidgetOfferSheet.show(schedule);
    await tester.pumpAndSettle();
    expect(HomeWidgetService.isScreenFree(), isFalse);
    Get.back();
    await tester.pumpAndSettle();
    expect(HomeWidgetService.isScreenFree(), isTrue);

    showDialog<void>(context: Get.context!, builder: (_) => const Text('대화상자'));
    await tester.pumpAndSettle();
    expect(HomeWidgetService.isScreenFree(), isFalse);
    Get.back();
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(HomeWidgetService.isScreenFree(), isFalse);
  });

  test('the steps follow the system', () {
    List<String> steps(TargetPlatform platform, String version) =>
        HomeWidgetGuide.steps(
          HomeWidgetKind.newJobs,
          platform: platform,
          systemVersion: version,
        );
    expect(
      steps(TargetPlatform.iOS, 'Version 17.5 (Build 21F79)')[1],
      '왼쪽 위 + 누르기',
    );
    expect(
      steps(TargetPlatform.iOS, 'Version 26.1 (Build 1)')[1],
      '왼쪽 위 ‘편집’에서 ‘위젯 추가’',
    );
    expect(
      steps(TargetPlatform.iOS, 'Version 27.2 (Build 1)')[1],
      '왼쪽 위 붓 단추에서 ‘위젯 추가’',
    );
    expect(steps(TargetPlatform.android, '')[1], '‘위젯’ 누르기');
  });

  testWidgets('the banner opens the offer or goes for good', (tester) async {
    await pump(tester, const HomeWidgetBanner());
    expect(find.text('북마크한 일정을 홈 화면에서'), findsNothing);
    widgets.showsBanner.value = true;
    await tester.pump();
    expect(find.text('북마크한 일정을 홈 화면에서'), findsOneWidget);
    await tester.tap(find.byTooltip('닫기'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(widgets.dismissed, 1);
    expect(find.text('북마크한 일정을 홈 화면에서'), findsNothing);
  });

  testWidgets('the preview follows the phone, not the app\'s theme', (
    tester,
  ) async {
    Brightness of(Finder finder) => Theme.of(tester.element(finder)).brightness;
    final title = find.text('무지개병원 병동 간호사 모집');

    // The app kept dark on a light phone: the widget at home is light.
    await pump(tester, const HomeWidgetSettingsView(), dark: true);
    expect(of(find.byType(HomeWidgetSettingsView)), Brightness.dark);
    expect(of(title), Brightness.light);

    // And the other way round.
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pump(tester, const HomeWidgetSettingsView());
    expect(of(find.byType(HomeWidgetSettingsView)), Brightness.light);
    expect(of(title), Brightness.dark);
  });

  testWidgets('hidden names leave the previews too', (tester) async {
    await pump(tester, const HomeWidgetSettingsView());
    expect(find.text('무지개병원 병동 간호사 모집'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('이름 가리기'), 200);
    await tester.ensureVisible(find.text('이름 가리기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이름 가리기'));
    await tester.pumpAndSettle();
    expect(widgets.hidesNames.value, isTrue);
    await tester.scrollUntilVisible(find.text('이름을 가린 마감'), -200);
    expect(find.text('무지개병원 병동 간호사 모집'), findsNothing);
  });

  testWidgets('the new-postings preview lists what the filter finds', (
    tester,
  ) async {
    await pump(
      tester,
      NewJobsWidgetPreview(
        regions: const {WorkRegion.seoul},
        facilities: const {FacilityType.hospital},
        jobs: [
          JobPosting(
            id: 1,
            title: '[공고] 병동 간호사 모집',
            companyName: '의료법인 가평의료재단 첨단선병원',
            location: '경상남도 김해시 김해대로',
            receiptCloseDt: '20261231',
          ),
          const JobPosting(
            id: 2,
            title: '외래 간호사 모집',
            companyName: '듀잇병원',
            location: '서울특별시 종로구',
          ),
        ],
      ),
    );
    expect(find.text('서울 병원·의원 새 공고'), findsOneWidget);
    expect(find.text('병동 간호사 모집'), findsOneWidget);
    expect(find.text('첨단선병원 · 경남 김해시 · 12.31까지'), findsOneWidget);
    expect(find.text('듀잇병원 · 서울 종로구 · 마감일 미등록'), findsOneWidget);
  });

  testWidgets('a preview leaves out what its widget would', (tester) async {
    JobPosting job(int id, String company, {bool isActive = true}) =>
        JobPosting(
          id: id,
          title: '간호사 모집 $id',
          companyName: company,
          isActive: isActive,
        );
    Get.put<JobViewController>(_Jobs()).pagingState = PagingState(
      pages: [
        [
          job(1, '햇살요양원').obs,
          job(2, '무지개병원', isActive: false).obs,
          job(3, '고래병원').obs,
          job(4, '구름요양병원').obs,
        ],
      ],
      keys: const [null],
    );
    await pump(tester, const HomeWidgetSettingsView());
    expect(find.text('전국 병원·의원 새 공고'), findsOneWidget);
    expect(find.textContaining('간호사 모집 '), findsOneWidget);
    expect(find.text('간호사 모집 3'), findsOneWidget);
  });

  for (final (size, dark, scale) in [
    (const Size(320, 568), false, 2.0),
    (const Size(390, 844), true, 1.0),
    (const Size(844, 390), false, 1.3),
    (const Size(1280, 800), true, 1.0),
  ]) {
    testWidgets('fits $size at $scale', (tester) async {
      widgets.showsBanner.value = true;
      await pump(
        tester,
        const HomeWidgetSettingsView(),
        size: size,
        dark: dark,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);

      for (final guide in [false, true]) {
        HomeWidgetOfferSheet.show(
          const HomeWidgetOffer(HomeWidgetKind.newJobs),
          showsGuide: guide,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        Get.back();
        await tester.pumpAndSettle();
      }

      await pump(
        tester,
        const HomeWidgetBanner(),
        size: size,
        dark: dark,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
