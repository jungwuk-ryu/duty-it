import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  tearDown(closeDutySpace);

  Future<DutySpaceFixture> open(
    WidgetTester tester, {
    DutyRole? role,
    String? section,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isDark = false,
  }) async {
    final duty = await DutySpaceFixture.open();
    duty.store.saveSettings(DutySpaceSettings(role: role));
    await pumpDutyPage(
      tester,
      Scaffold(
        body: Column(
          children: [
            SizedBox(
              height: DuitTopAppBar.height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: HomeAppBar(section: section),
              ),
            ),
          ],
        ),
      ),
      size: size,
      textScale: textScale,
      isDark: isDark,
    );
    return duty;
  }

  testWidgets('says in the middle of the bar whom the app is set up for', (
    tester,
  ) async {
    await open(tester, role: DutyRole.nurse);
    expect(find.text('간호사'), findsOneWidget);
    expect(find.bySemanticsLabel('간호사 화면, 바꾸기'), findsOneWidget);
    expect(tester.getCenter(find.byType(BarPill)).dx, closeTo(195, .5));
  });

  testWidgets('changes it with a tap', (tester) async {
    final duty = await open(tester, role: DutyRole.nurse);
    await tester.tap(find.text('간호사'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyRoleSheet), findsOneWidget);
    await tester.tap(findText('간호학생'));
    await tester.pumpAndSettle();
    expect(duty.store.settings.value.role, DutyRole.student);
    expect(find.text('간호학생'), findsOneWidget);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.waiting));
    await tester.pumpAndSettle();
    expect(find.text('발령 대기'), findsOneWidget);
    // Until what it said is gone.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('asks whoever never said', (tester) async {
    final duty = await open(tester);
    expect(find.bySemanticsLabel('화면 고르기'), findsOneWidget);
    await tester.tap(find.text('화면 고르기'));
    await tester.pumpAndSettle();
    await tester.tap(findText('간호사'));
    await tester.pumpAndSettle();
    expect(duty.store.settings.value.role, DutyRole.nurse);
    expect(find.text('간호사'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('leaves the bar of the duty space to the next duty', (
    tester,
  ) async {
    await open(tester, role: DutyRole.nurse, section: '근무');
    expect(find.byType(BarPill), findsNothing);
    expect(find.text('듀잇 근무', findRichText: true), findsOneWidget);
  });

  testWidgets('keeps clear of the name and the buttons', (tester) async {
    for (final role in [null, ...DutyRole.values]) {
      for (final width in [320.0, 360.0, 430.0, 844.0]) {
        for (final textScale in [1.0, 1.4, 3.0]) {
          await open(
            tester,
            role: role,
            size: Size(width, 844),
            textScale: textScale,
            isDark: width == 360,
          );
          final reason = '$role at $width, letters $textScale times as large';
          expect(tester.takeException(), isNull, reason: reason);
          final pill = find.byType(BarPill);
          expect(pill, findsOneWidget, reason: reason);
          final box = tester.getRect(pill);
          expect(
            box.left,
            greaterThanOrEqualTo(tester.getRect(find.text('듀잇')).right),
            reason: reason,
          );
          expect(
            box.right,
            lessThanOrEqualTo(
              tester.getRect(find.byType(DuitAppBarActions)).left,
            ),
            reason: reason,
          );
          await tester.pumpWidget(const SizedBox());
          closeDutySpace();
        }
      }
    }
  });
}
