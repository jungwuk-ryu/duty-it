import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/assistant/widgets/chat_chrome.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/fluid_route_transition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/glass.dart';

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  Future<void> mount(
    WidgetTester tester, {
    bool still = false,
    Widget body = const FluidEntrance(order: 0, child: Text('내용')),
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        initialRoute: '/',
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        getPages: [
          GetPage(
            name: '/',
            page: () => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Get.toNamed('/fluid'),
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
          GetPage(
            name: '/fluid',
            page: () => Scaffold(body: Center(child: body)),
            customTransition: FluidRouteTransition(),
            transitionDuration: FluidRouteTransition.duration,
            showCupertinoParallax: false,
          ),
        ],
      ),
    );
  }

  Iterable<double> opacitiesAbove(WidgetTester tester, String text) => tester
      .widgetList<Opacity>(
        find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
      )
      .map((opacity) => opacity.opacity);

  testWidgets('content arrives after the surface spreads over a blur', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(opacitiesAbove(tester, '내용'), contains(0));

    await tester.pumpAndSettle();
    // Settled, the route covers the screen and drops the blur behind it.
    expect(find.byType(BackdropFilter), findsNothing);
    expect(opacitiesAbove(tester, '내용'), everyElement(1));
    expect(find.text('열기'), findsNothing);

    Get.back();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(BackdropFilter), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('내용'), findsNothing);
    expect(find.text('열기'), findsOneWidget);
  });

  testWidgets('turning back while opening heads back from where it is', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(opacitiesAbove(tester, '내용'), everyElement(greaterThan(.5)));

    Get.back();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    // Still mostly open, rather than jumping to the end of the way back.
    expect(opacitiesAbove(tester, '내용'), everyElement(greaterThan(.5)));
    await tester.pumpAndSettle();
    expect(find.text('내용'), findsNothing);
    expect(find.text('열기'), findsOneWidget);
  });

  testWidgets("the chat's glass is not gray while it opens and closes", (
    tester,
  ) async {
    await mount(
      tester,
      body: ChatHeader(title: '듀잇 AI', onClose: Get.back),
    );
    Future<void> watch() async {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        expectNoGrayGlass(tester);
      }
    }

    await tester.tap(find.text('열기'));
    await watch();
    await tester.pumpAndSettle();
    expect(find.byType(DuitGlass), findsOneWidget);
    await tester.tap(find.byTooltip('닫기'));
    await watch();
    await tester.pumpAndSettle();
    expect(find.byType(DuitGlass), findsNothing);
  });

  testWidgets('reduced motion crossfades without blur or a staggered entry', (
    tester,
  ) async {
    await mount(tester, still: true);
    await tester.tap(find.text('열기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(BackdropFilter), findsNothing);
    final opacities = opacitiesAbove(tester, '내용').toList();
    // Only the route's crossfade is partway; the content inside it is whole.
    expect(opacities.where((opacity) => opacity < 1), hasLength(1));
    await tester.pumpAndSettle();
    expect(opacitiesAbove(tester, '내용'), everyElement(1));
  });
}
