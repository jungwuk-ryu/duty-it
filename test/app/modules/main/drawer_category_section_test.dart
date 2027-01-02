import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_tile.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/end_drawer.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/glass.dart';
import '../../../helpers/shown_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  testWidgets('a nurse finds the hospitals among the rest, others large', (
    tester,
  ) async {
    final duty = await DutySpaceFixture.open();
    await pumpDutyPage(tester, const DrawerCategorySection());
    for (final role in DutyRole.values) {
      duty.store.saveSettings(DutySpaceSettings(role: role));
      await tester.pumpAndSettle();
      expect(findText('병원 찾기'), findsOneWidget);
      expect(
        find.byType(DrawerTile),
        role == DutyRole.nurse ? findsNothing : findsOneWidget,
        reason: role.code,
      );
    }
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

  testWidgets('the button that closes it is there at once, and never gray', (
    tester,
  ) async {
    await DutySpaceFixture.open();
    final menu = GlobalKey<DuitSidebarState>();
    await pumpDutyPage(
      tester,
      DuitSidebar(
        key: menu,
        menu: const EndDrawer(),
        child: const SizedBox.expand(),
      ),
      moves: true,
    );
    menu.currentState!.open();
    await tester.pump();
    Offset? place;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expectNoGrayGlass(tester);
      final now = tester.getCenter(find.byIcon(Icons.close_rounded));
      expect(now, place ??= now);
    }
    expect(place, const Offset(390 - 16 - 26, 8 + 26));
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
