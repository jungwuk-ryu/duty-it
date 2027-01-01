import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/end_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  testWidgets('offers the roster to all who do not have it yet', (
    tester,
  ) async {
    final duty = await DutySpaceFixture.open();
    await pumpDutyPage(tester, const DrawerCategorySection());
    await tester.tap(findText('근무표 쓰기'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyRoleSheet), findsOneWidget);
    await tester.tap(findText('간호사'));
    await tester.pumpAndSettle();
    expect(duty.store.settings.value.role, DutyRole.nurse);
    expect(findText('근무표 쓰기'), findsNothing);
    expect(find.text('앱 설정'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  testWidgets('a nurse finds the hospitals there, and the roster on its tab', (
    tester,
  ) async {
    final duty = await DutySpaceFixture.open(ids: 'D E N');
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await pumpDutyPage(tester, const DrawerCategorySection());
    expect(findText('병원 찾기'), findsOneWidget);
    expect(findText('근무표 쓰기'), findsNothing);
  });

  testWidgets('the menu closes where it was opened', (tester) async {
    await DutySpaceFixture.open();
    await pumpDutyPage(tester, const EndDrawer());
    final tabs = Get.find<MainViewController>() as FakeTabs;
    final button = find.byIcon(Icons.close_rounded);
    // As in the bar below it.
    expect(tester.getCenter(button), const Offset(390 - 16 - 26, 8 + 26));
    await tester.tap(button);
    expect(tabs.menuClosures, 1);
    expect(find.text('나이트요정'), findsOneWidget);
  });

  for (final (size, textScale) in const [
    (Size(320, 568), 2.0),
    (Size(390, 844), 1.0),
    (Size(1180, 820), 1.0),
  ]) {
    testWidgets('the menu fits $size with text at $textScale', (tester) async {
      await DutySpaceFixture.open();
      await pumpDutyPage(
        tester,
        const EndDrawer(),
        size: size,
        textScale: textScale,
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('피드백 남기기'));
      await tester.pumpAndSettle();
      expect(find.text('피드백 남기기').hitTestable(), findsOneWidget);
    });
  }
}
