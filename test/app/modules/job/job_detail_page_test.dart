import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_detail_view.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_bottom_bar.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_glance.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_hero.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/skeleton_box.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _DetailController extends JobDetailViewController {
  _DetailController(JobPosting job) {
    jobRx = job.obs;
  }

  int loads = 0;
  final calls = <String>[];

  @override
  // The fixture supplies jobRx without production navigation or Firebase.
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<void> loadJobDetail() async => loads++;

  @override
  Future<void> call(String phone) async => calls.add(phone);
}

class _GuestAuth extends AuthService {
  @override
  // The fixture needs a guest without production storage or providers.
  // ignore: must_call_super
  void onInit() {}

  @override
  bool isLoggined() => false;
}

const _statusBar = 62.0;

/// A ward job on Work24 that answers everything but its days off.
const _ward = JobPosting(
  id: 7,
  title: '병동 간호사 채용',
  companyName: '듀잇병원',
  companyEmployeeCount: 144,
  sourceType: JobSourceType.work24,
  wantedAuthNo: 'K000000000000001',
  salaryDescription: '연봉 3780만원 이상 ~ 4280만원 이하',
  careerDescription: '관계없음',
  educationName: '학력무관',
  employmentName: '기간의 정함이 없는 근로계약',
  location: '(12345) 경기도 여주시 듀잇로 1',
  workdayWorkhrCont:
      '평일 : D 07:00~15:00\r\nE 15:00~23:00\r\nN 23:00~07:00\r\n'
      '수습 3개월, 주 5일 근무, 평균근무시간 : 40',
  jobCont: '- 투약 및 처치\r\n- 환자 상태 관찰',
  certificate: '간호사',
  fourIns: '국민연금 고용보험 산재보험 의료보험',
  retirepay: '퇴직금',
  etcWelfare: '기숙사,통근버스',
  rcptMthd: '고용24, 이메일',
  selMthd: '서류,면접',
  submitDoc: '이력서,자기소개서',
  contactTelno: '02-000-0000',
  collectPsncnt: '5',
  receiptCloseDt: '20270104',
);

/// The copy of a posting a bookmark or a notification opens the page with.
const _bare = JobPosting(id: 8, title: '병동 간호사 채용', companyName: '듀잇병원');

void main() {
  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<AuthService>(_GuestAuth());
    JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4);
  });
  tearDown(() {
    JobPostingX.clock = DateTime.now;
    Get.reset();
  });

  Future<_DetailController> open(
    WidgetTester tester,
    JobPosting job, {
    Size size = const Size(402, 874),
    double textScale = 1,
    bool isLoading = false,
    bool hasFailed = false,
    bool isGone = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = _DetailController(job)
      ..isLoading.value = isLoading
      ..loadFailed.value = hasFailed
      ..isGone.value = isGone;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            padding: const EdgeInsets.only(top: _statusBar, bottom: 34),
            viewPadding: const EdgeInsets.only(top: _statusBar, bottom: 34),
          ),
          child: child!,
        ),
        home: JobDetailView(controller: controller),
      ),
    );
    if (isLoading) {
      // The loading bar never settles.
      await tester.pump(const Duration(seconds: 1));
    } else {
      await tester.pumpAndSettle();
    }
    return controller;
  }

  Finder tile(String label) => find.descendant(
    of: find.byType(JobDetailGlance),
    matching: find.ancestor(
      of: find.text(label),
      matching: find.byType(InkWell),
    ),
  );

  Finder section(JobDetailPart part) => find.byWidgetPredicate(
    (widget) => widget is JobDetailSection && widget.part == part,
  );

  testWidgets('the first screen answers the first questions', (tester) async {
    await open(tester, _ward);

    final fold = tester.getRect(find.byType(JobDetailBottomBar)).top;
    for (final (place, answers) in [
      (JobDetailHero, ['듀잇병원', '병동 간호사 채용', 'D-13  1월 4일(월)까지 · 5명 모집']),
      (JobDetailGlance, ['3,780~4,280만원', '3교대', '경력무관', '정규직', '경기 여주시']),
    ]) {
      for (final answer in answers) {
        final shown = find.descendant(
          of: find.byType(place),
          matching: findText(answer),
        );
        expect(shown, findsOneWidget, reason: answer);
        expect(tester.getRect(shown).bottom, lessThan(fold), reason: answer);
      }
    }
    expect(find.text('고용24에서 지원하기'), findsOneWidget);
  });

  testWidgets('an answer opens the part of the page behind it', (tester) async {
    await open(tester, _ward);
    final barBottom = tester.getRect(find.byType(AppBar)).bottom;

    await tester.tap(tile('경력'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(section(JobDetailPart.requirements)).top,
      closeTo(barBottom + 20, 1),
    );
  });

  testWidgets('what the pay includes is told with it', (tester) async {
    const words = '4,400만원(세전, 월 나이트 4개 포함, 퇴직금 별도)';
    await open(tester, _ward.copyWith(salaryDescription: words));

    expect(findText('4,400만원'), findsOneWidget);
    expect(findText(words), findsOneWidget);
    // The words say "세전" themselves.
    expect(findText('한 달이면 약 366만원'), findsOneWidget);
  });

  testWidgets('one stretch of hours is not passed off as every shift\'s', (
    tester,
  ) async {
    await open(
      tester,
      _ward.copyWith(
        workdayWorkhrCont: '평일 : (근무시간) (오전) 8시 30분 ~ (오후) 5시 30분',
        jobCont: '병동 간호에 관한 사항(3교대 근무)',
      ),
    );

    expect(findText('3교대'), findsOneWidget);
    expect(findText('3교대로 일해요'), findsOneWidget);
    expect(findTextContaining('공고에는 08:30 – 17:30만 적혀 있어요.'), findsOneWidget);
    expect(
      find.descendant(
        of: section(JobDetailPart.application),
        matching: find.text('정확한 근무 시간'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('hours a week are told once when there is no more', (
    tester,
  ) async {
    await open(tester, _ward.copyWith(workdayWorkhrCont: '주 40시간 근무'));

    expect(findText('주 40시간'), findsOneWidget);
    expect(findText('주 40시간 일해요'), findsOneWidget);
    expect(findText('평균 근무'), findsNothing);
  });

  testWidgets('a province alone has nothing more to open', (tester) async {
    await open(tester, _ward.copyWith(location: '경기'));

    expect(findText('경기'), findsOneWidget);
    expect(tester.widget<InkWell>(tile('근무지')).onTap, isNull);
    expect(section(JobDetailPart.place), findsNothing);
  });

  testWidgets('answers read as buttons, shifts as hours', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, _ward);

    for (final (label, answer) in [
      ('근무', '근무, 3교대, 주 5일 · 주 40시간'),
      ('경력', '경력, 경력무관, 신입도 지원할 수 있어요'),
      ('고용 형태', '고용 형태, 정규직'),
      ('근무지', '근무지, 경기 여주시'),
    ]) {
      expect(
        tester.getSemantics(tile(label)),
        isSemantics(label: answer, isButton: true, hasTapAction: true),
      );
    }
    await tester.scrollUntilVisible(
      section(JobDetailPart.duties),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.bySemanticsLabel('데이, 오전 7시부터 오후 3시까지'), findsOneWidget);
    expect(find.bySemanticsLabel('나이트, 오후 11시부터 오전 7시까지'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('how far it is reads as it is said', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, _ward.copyWith(distanceKm: 1.24));

    expect(findText('내 위치에서 1.2km'), findsOneWidget);
    expect(
      tester.getSemantics(tile('근무지')).label,
      '근무지, 경기 여주시, 내 위치에서 1점2킬로미터',
    );
    await tester.scrollUntilVisible(
      section(JobDetailPart.place),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(findText('내 위치에서 1.2km 거리예요'), findsOneWidget);
    expect(find.bySemanticsLabel('위치, 내 위치에서 1점2킬로미터 거리예요'), findsOneWidget);
    semantics.dispose();
  });

  for (final (workplace, headline) in [
    ('소화기내과', '소화기내과에서 일해요'),
    ('내과전담', '내과전담으로 일해요'),
    ('외과 PA', '외과 PA로 일해요'),
  ]) {
    testWidgets('$workplace is told as the place or the role it is', (
      tester,
    ) async {
      await open(
        tester,
        _ward.copyWith(
          sourceType: JobSourceType.hospital,
          jobCont: '근무지: $workplace\n환자 간호',
        ),
      );
      expect(findText(headline), findsOneWidget);
    });
  }

  testWidgets('what the posting leaves out is said, and what to ask', (
    tester,
  ) async {
    final controller = await open(
      tester,
      _bare.copyWith(
        contactTelno: '02-000-0000',
        location: '경기도 여주시 듀잇로 1',
        receiptCloseDt: '채용시까지',
      ),
    );

    // Pay, hours, career and contract.
    expect(find.text('공고에 없음'), findsNWidgets(4));
    expect(tester.widget<InkWell>(tile('근무')).onTap, isNull);
    expect(tester.widget<InkWell>(tile('근무지')).onTap, isNotNull);

    await Scrollable.ensureVisible(
      tester.element(find.text('전화하기')),
      alignment: .5,
    );
    await tester.pumpAndSettle();
    expect(find.text('지원하기 전에 물어보세요.'), findsOneWidget);
    for (final question in ['급여 금액', '근무 시간', '고용 형태']) {
      expect(
        find.descendant(
          of: section(JobDetailPart.application),
          matching: find.text(question),
        ),
        findsOneWidget,
        reason: question,
      );
    }
    await tester.tap(find.text('전화하기'));
    expect(controller.calls, ['02-000-0000']);
  });

  testWidgets('a summary of a posting sends to the original for blanks', (
    tester,
  ) async {
    await open(tester, _bare.copyWith(sourceType: JobSourceType.hospital));

    expect(find.text('원문에서 확인'), findsNWidgets(5));
    expect(find.text('공고에 없음'), findsNothing);
    expect(find.text('여기에는 없는 내용이에요'), findsOneWidget);
    expect(find.text('지원하기 전에 공고 원문을 확인해 보세요.'), findsOneWidget);
    expect(find.text('마감일'), findsOneWidget);
  });

  testWidgets('a posting that contradicts itself is quoted, not settled', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      _ward.copyWith(
        workdayWorkhrCont: '평일 : (근무시간) (오전) 9시 00분 ~ (오후) 6시 00분',
        jobCont:
            '급여 : 월 300만원 이상\n경력 2년 이상\n고용형태 : 계약직\n'
            '근무시간 08:30~17:30\n접수기간 : ~ 12.30까지',
      ),
    );

    // The answers stay what was registered, next to the posting's own words.
    for (final (label, answer, words) in [
      ('근무', '09:00 – 18:00', '근무시간 08:30~17:30'),
      ('경력', '경력무관', '경력 2년 이상'),
      ('고용 형태', '정규직', '고용형태 : 계약직'),
    ]) {
      expect(
        find.descendant(of: tile(label), matching: findText(answer)),
        findsOneWidget,
        reason: label,
      );
      expect(
        find.descendant(of: tile(label), matching: findText('본문에는 ‘$words’')),
        findsOneWidget,
        reason: label,
      );
      expect(
        tester.getSemantics(tile(label)).label,
        allOf(startsWith('$label, $answer'), endsWith('본문에는 ‘$words’')),
      );
    }
    expect(findText('본문에는 ‘급여 : 월 300만원 이상’'), findsOneWidget);
    expect(findText('본문에는 ‘접수기간 : ~ 12.30까지’'), findsOneWidget);

    // No headline claims what the posting takes back.
    expect(findText('근무 시간은 확인이 필요해요'), findsOneWidget);
    expect(findText('경력 조건은 확인이 필요해요'), findsOneWidget);
    expect(findTextContaining('경력이 없어도'), findsNothing);
    expect(findText('신입도 지원할 수 있어요'), findsNothing);
    expect(find.text('공고 안에서 서로 달라요'), findsOneWidget);
    for (final item in ['급여', '근무 시간', '경력 조건', '고용 형태', '마감일']) {
      expect(
        find.descendant(
          of: section(JobDetailPart.application),
          matching: find.text(item),
        ),
        findsOneWidget,
        reason: item,
      );
    }
    semantics.dispose();
  });

  testWidgets('what is left out and what is in doubt are asked together', (
    tester,
  ) async {
    await open(
      tester,
      _ward.copyWith(employmentName: '', jobCont: '급여 : 월 300만원 이상'),
    );

    expect(find.text('확인이 필요한 내용이에요'), findsOneWidget);
    expect(find.text('고용 형태'), findsNWidgets(2));
    expect(find.text('급여 (공고 안에서 서로 달라요)'), findsOneWidget);
  });

  testWidgets('a deadline far away names its year', (tester) async {
    await open(
      tester,
      _ward.copyWith(receiptCloseDt: '20271231', expiresAt: null),
    );
    expect(findText('D-374  2027년 12월 31일(금)까지 · 5명 모집'), findsOneWidget);
  });

  testWidgets('a deadline that may come sooner says so', (tester) async {
    await open(tester, _ward.copyWith(jobCont: '접수기간 : 채용시까지'));
    expect(findText('채용되면 더 일찍 마감될 수 있어요'), findsOneWidget);
  });

  testWidgets('an old posting still up is not presented as open', (
    tester,
  ) async {
    await open(
      tester,
      _bare.copyWith(
        title: '2023년 신규간호사 모집',
        sourceType: JobSourceType.hospital,
        receiptCloseDt: '상시채용',
        postedAt: DateTime(2026, 12, 20),
        createdAt: DateTime(2026, 12, 20),
      ),
    );
    expect(findText('올라온 지 오래된 공고일 수 있어요. 아직 뽑는지 확인해 보세요.'), findsOneWidget);
    // Nobody knows when it went up.
    expect(findText('처음 확인한 날'), findsOneWidget);
    expect(findText('등록일'), findsNothing);
  });

  testWidgets('several regions are listed, and lead to no map', (tester) async {
    await open(tester, _ward.copyWith(location: '서울, 부산, 경기'));

    expect(
      find.descendant(of: tile('근무지'), matching: findText('서울 외 2곳')),
      findsOneWidget,
    );
    expect(findText('근무 지역이 여러 곳이에요'), findsOneWidget);
    for (final region in ['서울', '부산', '경기']) {
      expect(findText(region), findsOneWidget);
    }
    expect(find.text('지도에서 보기'), findsNothing);
    expect(find.text('주소 복사'), findsNothing);
  });

  testWidgets('a posting on its way is not blamed for blanks', (tester) async {
    await open(tester, _bare, isLoading: true);

    expect(find.byType(SkeletonBox), findsWidgets);
    expect(find.text('공고에 없음'), findsNothing);
    expect(findTextContaining('공고에 없는 내용'), findsNothing);
    expect(find.text('공고를 불러오고 있어요'), findsOneWidget);
  });

  testWidgets('the list\'s copy waits for what it lacks', (tester) async {
    await open(tester, _ward.copyWith(careerDescription: ''), isLoading: true);

    expect(findText('3교대'), findsOneWidget);
    expect(
      find.descendant(of: tile('경력'), matching: find.byType(SkeletonBox)),
      findsOneWidget,
    );
    expect(find.text('공고에 없음'), findsNothing);
    expect(find.text('공고에 없는 내용이에요'), findsNothing);
  });

  testWidgets('a posting that did not come can be asked for again', (
    tester,
  ) async {
    final controller = await open(tester, _bare, hasFailed: true);

    expect(find.text('최신 공고 정보를 불러오지 못했어요.'), findsOneWidget);
    expect(find.text('공고에 없음'), findsNothing);
    expect(find.text('공고를 불러오지 못했어요'), findsOneWidget);

    await tester.tap(find.text('다시 시도'));
    expect(controller.loads, 1);
  });

  testWidgets('a posting taken down offers the way back, not a retry', (
    tester,
  ) async {
    await open(tester, _bare, isGone: true);

    expect(find.text('더 이상 볼 수 없는 공고예요.'), findsOneWidget);
    expect(find.text('돌아가기'), findsOneWidget);
    expect(find.text('다시 시도'), findsNothing);
    expect(find.text('공고에 없음'), findsNothing);
    expect(find.text('공고를 불러오지 못했어요'), findsOneWidget);
  });

  testWidgets('the list\'s copy keeps its answers when the rest fails', (
    tester,
  ) async {
    await open(tester, _ward.copyWith(careerDescription: ''), hasFailed: true);

    expect(findText('3교대'), findsOneWidget);
    expect(find.text('확인하지 못했어요'), findsOneWidget);
    expect(find.text('고용24에서 지원하기'), findsOneWidget);
  });

  testWidgets('long duties open without motion where it is reduced', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await open(
      tester,
      _ward.copyWith(
        jobCont: [for (var i = 1; i <= 20; i++) '- 맡을 일 $i번째'].join('\n'),
      ),
      size: const Size(402, 4000),
    );
    expect(findText('맡을 일 20번째'), findsNothing);

    await tester.tap(find.text('더 보기'));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(findText('맡을 일 20번째'), findsOneWidget);
  });

  testWidgets('a closed posting does not invite anyone', (tester) async {
    await open(tester, _ward.copyWith(receiptCloseDt: '20261219'));

    expect(findText('마감됐어요  12월 19일(토)까지 · 5명 모집'), findsOneWidget);
    expect(find.text('공고 원문 보기'), findsOneWidget);
    expect(findTextContaining('바로 지원할 수 있어요'), findsNothing);
    expect(findText('모집이 끝난 공고예요'), findsOneWidget);
    expect(find.text('공고에 없는 내용이에요'), findsNothing);
  });

  testWidgets('the app bar takes the title over from the page', (tester) async {
    await open(tester, _ward);
    double shown() => tester
        .widget<AnimatedOpacity>(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;
    expect(shown(), 0);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(shown(), 1);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(shown(), 0);
  });

  for (final width in [320.0, 402.0, 1024.0]) {
    for (final textScale in [1.0, 2.0, 3.0]) {
      testWidgets('nothing overflows at ${width}px and ${textScale}x text', (
        tester,
      ) async {
        await open(tester, _ward, size: Size(width, 874), textScale: textScale);
        // A page that overflows throws while it is laid out.
        expect(tester.takeException(), isNull);
        final position = tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position;
        position.jumpTo(position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
