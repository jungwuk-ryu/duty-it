import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/main/widgets/calendar_tray.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';

void main() {
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  testWidgets('a bar on its way is not there for screen readers', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final duty = await DutySpaceFixture.open();
    // With motion, unlike the other tests.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          extendBody: true,
          bottomNavigationBar: CalendarTraySwitcher(
            child: SafeArea(
              minimum: const EdgeInsets.all(12),
              child: MainTabBar(selectedIndex: 3, onSelected: (_) {}),
            ),
          ),
        ),
      ),
    );
    final tab = find.bySemanticsLabel('캘린더');
    expect(tab, findsOneWidget);

    Future<void> watch() async {
      for (var frame = 0; frame < 40; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        // A bar whose tabs are below the screen already would be an empty one.
        expect(tester.takeException(), isNull, reason: 'in frame $frame');
      }
    }

    duty.space.startPainting();
    await tester.pump();
    await watch();
    expect(tab, findsNothing);

    duty.space.stopPainting();
    await tester.pump();
    await watch();
    expect(tab, findsOneWidget);
    semantics.dispose();
  });
}
