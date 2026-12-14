import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_detail_view.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_tab_bar.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _DetailController extends JobDetailViewController {
  _DetailController(JobPosting job) {
    jobRx = job.obs;
  }

  @override
  // The fixture supplies jobRx without production navigation or Firebase.
  // ignore: must_call_super
  void onInit() {}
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

void main() {
  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<AuthService>(_GuestAuth());
  });
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester, {bool opaque = false}) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = _DetailController(
      const JobPosting(
        id: 7,
        title: '간호직 공개 채용',
        companyName: '서울대학교병원',
        postingUrl: 'https://example.com/jobs/7',
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: const EdgeInsets.only(top: _statusBar, bottom: 34),
            viewPadding: const EdgeInsets.only(top: _statusBar, bottom: 34),
            highContrast: opaque,
          ),
          child: child!,
        ),
        home: JobDetailView(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(JobDetailTabBar),
    matching: find.text(label),
  );

  final headerMaterial = find.descendant(
    of: find.byType(CustomScrollView),
    matching: find.byType(DuitScrollEdgeBlur),
  );

  for (final opaque in [false, true]) {
    testWidgets('pinned tabs share the app bar material (opaque $opaque)', (
      tester,
    ) async {
      await open(tester, opaque: opaque);
      // Below the header, the tabs sit on the page itself.
      expect(headerMaterial, findsNothing);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();

      final tabs = tester.getRect(find.byType(JobDetailTabBar));
      final barBottom = tester.getRect(find.byType(AppBar)).bottom;
      expect(tabs.top, closeTo(barBottom, .5));
      // One material from the screen edge, through the bar and the tabs, to
      // a fade just below them.
      final material = tester.getRect(headerMaterial);
      expect(material.top, 0);
      expect(material.bottom, closeTo(tabs.bottom + 32, .5));
      final blurs = find.descendant(
        of: headerMaterial,
        matching: find.byType(BackdropFilter),
      );
      if (opaque) {
        expect(blurs, findsNothing);
        final fill = find.descendant(
          of: headerMaterial,
          matching: find.byType(ColoredBox),
        );
        expect(tester.getRect(fill).bottom, closeTo(tabs.bottom, .5));
      } else {
        expect(blurs, findsWidgets);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('material comes in as soon as content scrolls under the tabs', (
    tester,
  ) async {
    await open(tester);
    final position = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    final barBottom = tester.getRect(find.byType(AppBar)).bottom;
    final tabsTop = tester.getRect(find.byType(JobDetailTabBar)).top;
    // Where the tabs pin, below the app bar.
    final pinAt = tabsTop - barBottom;
    // Until the tabs' own place leaves the screen, content under them counts
    // only as overlap; the checks below up to +40 must fall in that phase.
    final ownPlaceGone = tabsTop;
    expect(pinAt + 40, lessThan(ownPlaceGone));

    double strength() => tester
        .widget<Opacity>(
          find.ancestor(of: headerMaterial, matching: find.byType(Opacity)),
        )
        .opacity;

    // Content still has the app bar's height to go before the tabs' own
    // place leaves the screen; it is already under the tabs.
    position.jumpTo(pinAt + 16);
    await tester.pump();
    expect(tester.getRect(find.byType(JobDetailTabBar)).top, barBottom);
    expect(strength(), closeTo(.5, .01));

    position.jumpTo(pinAt + 40);
    await tester.pump();
    expect(strength(), 1);

    // Past it, content under the tabs counts as their scroll offset too.
    position.jumpTo(ownPlaceGone + 8);
    await tester.pump();
    expect(tester.getRect(find.byType(JobDetailTabBar)).top, barBottom);
    expect(strength(), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tab lands its section clear of the pinned tabs', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(tab('근무조건'));
    await tester.pumpAndSettle();

    final title = find.descendant(
      of: find.byType(JobDetailSection),
      matching: find.text('근무조건'),
    );
    final covered = tester.getRect(headerMaterial).bottom;
    expect(tester.getRect(title).top, closeTo(covered + 8, 1));
    expect(
      tester.getSemantics(tab('근무조건')),
      matchesSemantics(
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
        label: '근무조건',
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
