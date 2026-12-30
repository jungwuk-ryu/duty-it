import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/drawer_category_section.dart';
import 'package:flutter_test/flutter_test.dart';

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
    await tester.tap(find.text('근무표 쓰기'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyRoleSheet), findsOneWidget);
    await tester.tap(findText('병원에서 일해요'));
    await tester.pumpAndSettle();
    expect(duty.store.settings.value.role, DutyRole.nurse);
    expect(find.text('근무표 쓰기'), findsNothing);
    expect(find.text('앱 설정'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}
