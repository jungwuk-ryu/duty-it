import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_access_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

void main() {
  Future<Future<bool>> open(
    WidgetTester tester,
    NearbyAccessFix fix, {
    required TargetPlatform platform,
    bool still = true,
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light.copyWith(platform: platform),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: const Scaffold(),
      ),
    );
    final shown = NearbyAccessSheet.show(fix);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    return shown;
  }

  testWidgets('on iOS it shows the app’s location page and opens settings', (
    tester,
  ) async {
    final shown = await open(
      tester,
      NearbyAccessFix.appPermission,
      platform: TargetPlatform.iOS,
    );

    expect(find.text('위치 접근이 꺼져 있어요'), findsOneWidget);
    expect(
      find.text('설정에서 ‘앱을 사용하는 동안’을 고르고 돌아오면\n바로 내 주변 공고를 보여드려요.'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('설정 › 듀잇 › 위치에서 ‘앱을 사용하는 동안’을 고르는 모습'),
      findsOneWidget,
    );
    // Held still, the page shows the change made: one check, on the choice.
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.text('설정 열기'));
    await tester.pumpAndSettle();
    expect(await shown, isTrue);
  });

  testWidgets('on Android it names Android’s own choice', (tester) async {
    final shown = await open(
      tester,
      NearbyAccessFix.appPermission,
      platform: TargetPlatform.android,
    );

    expect(
      find.text('설정에서 ‘앱 사용 중에만 허용’을 고르고 돌아오면\n바로 내 주변 공고를 보여드려요.'),
      findsOneWidget,
    );
    expect(find.text('앱 사용 중에만 허용'), findsOneWidget);

    await tester.tap(find.text('다음에 할게요'));
    await tester.pumpAndSettle();
    expect(await shown, isFalse);
  });

  testWidgets('location off for the phone shows its switch', (tester) async {
    final shown = await open(
      tester,
      NearbyAccessFix.locationService,
      platform: TargetPlatform.iOS,
    );

    expect(find.text('위치 서비스가 꺼져 있어요'), findsOneWidget);
    expect(
      find.bySemanticsLabel('설정 › 개인정보 보호 및 보안 › 위치 서비스에서 ‘위치 서비스’를 켜는 모습'),
      findsOneWidget,
    );

    await tester.tap(find.text('다음에 할게요'));
    await tester.pumpAndSettle();
    expect(await shown, isFalse);
  });

  testWidgets('the choice to make stays whole in larger text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(
      tester,
      NearbyAccessFix.appPermission,
      platform: TargetPlatform.iOS,
    );

    expect(drawnWhole(tester, find.text('앱을 사용하는 동안')), isTrue);
  });

  testWidgets('with motion on, the finger shows the change over and over', (
    tester,
  ) async {
    final shown = await open(
      tester,
      NearbyAccessFix.appPermission,
      platform: TargetPlatform.iOS,
      still: false,
    );

    // Before the tap the old choice is checked; after it, the new one.
    await tester.pump(const Duration(milliseconds: 2900));
    final rowOf = find.ancestor(
      of: find.byIcon(Icons.check_rounded),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: rowOf.first, matching: find.text('안 함')),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 1600));
    expect(
      find.descendant(
        of: find
            .ancestor(
              of: find.byIcon(Icons.check_rounded),
              matching: find.byType(Row),
            )
            .first,
        matching: find.text('앱을 사용하는 동안'),
      ),
      findsOneWidget,
    );
    expect(tester.hasRunningAnimations, isTrue);

    await tester.tap(find.text('다음에 할게요'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(await shown, isFalse);
  });
}
