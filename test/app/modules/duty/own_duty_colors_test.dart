import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/memory_box.dart';

void main() {
  late LocalBox box;

  setUp(() async {
    box = LocalBox.open(MemoryStorage());
    await box.initStorage;
  });
  tearDown(Get.reset);

  DutyStore roster(String? color) {
    final store = Get.put(DutyStore(box: box));
    store.saveType(DutyType.builtInById['N']!.wearing(color));
    return store;
  }

  // As in main.dart: the colors are over the navigator, the roster comes with
  // a page under it, and another one with the next page after signing out.
  testWidgets('are there with the page that brings the roster', (tester) async {
    final worn = <String?>[];
    GetPage<void> page(String name, String? color) => GetPage(
      name: name,
      page: () => Builder(
        builder: (context) {
          worn.add(OwnDutyColors.of(context)[DutyKind.night]);
          return const SizedBox.expand();
        },
      ),
      binding: BindingsBuilder(() => roster(color)),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: '/first',
        getPages: [page('/first', 'pink'), page('/next', null)],
        builder: (context, child) => OwnDutyColors(child: child!),
      ),
    );
    expect(tester.takeException(), isNull);
    // Never the usual color first.
    expect(worn.toSet(), {'pink'});
    await tester.pumpAndSettle();

    Get.find<DutyStore>().saveType(
      DutyType.builtInById['N']!.wearing('purple'),
    );
    await tester.pumpAndSettle();
    expect(worn.last, 'purple');

    await Get.deleteAll(force: true);
    await tester.pumpAndSettle();
    expect(worn.last, isNull);
    Get.offAllNamed('/next')!.ignore();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // What came with the next page is what is followed from now on.
    Get.find<DutyStore>().saveType(DutyType.builtInById['N']!.wearing('blue'));
    await tester.pumpAndSettle();
    expect(worn.last, 'blue');
  });
}
