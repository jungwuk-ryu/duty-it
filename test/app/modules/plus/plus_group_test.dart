import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_group.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/plus_shop.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late DutySpaceFixture duty;

  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  Future<void> open(
    WidgetTester tester, {
    PlusLine? plus,
    FakePlusShop? shop,
  }) async {
    duty = await DutySpaceFixture.open(plus: plus, shop: shop);
    await pumpDutyPage(
      tester,
      const Column(
        children: [
          PlusGroup(margin: EdgeInsets.only(top: 32)),
          Text('일반'),
        ],
      ),
    );
  }

  testWidgets('is not there where it cannot be had', (tester) async {
    void expectNothing(String reason) {
      expect(find.byType(SettingsGroup), findsNothing, reason: reason);
      // Nor does it leave a gap.
      expect(tester.getTopLeft(find.text('일반')).dy, 0, reason: reason);
    }

    await open(tester);
    expectNothing('no such server');
    await tester.pumpWidget(const SizedBox());
    closeDutySpace();

    await open(tester, plus: PlusLine());
    expectNothing('nothing to buy it in');
    await tester.pumpWidget(const SizedBox());
    closeDutySpace();

    await open(tester, plus: PlusLine(), shop: FakePlusShop()..price = null);
    expectNothing('the store does not sell it');
    duty.purchases.onClose();
  });

  testWidgets('says what it is, and then how it is', (tester) async {
    final shop = FakePlusShop();
    await open(tester, plus: PlusLine(), shop: shop);
    expect(find.text('듀잇 플러스'), findsOneWidget);
    expect(findText('스티커 100칸과 AI 하루 60번 · 월 2,200원'), findsOneWidget);
    await tester.tap(find.text('듀잇 플러스'));
    await tester.pumpAndSettle();
    expect(find.byType(PlusSheet), findsOneWidget);
    shop.refuses = ShopRefusal.waiting;
    await tester.tap(find.text('월 2,200원으로 시작하기'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(PlusSheet))).pop();
    await tester.pumpAndSettle();
    expect(findText('결제 허락을 기다리고 있어요'), findsOneWidget);
    shop
      ..refuses = null
      ..bring()
      ..tell();
    await tester.pumpAndSettle();
    expect(findText('쓰는 중 · 다음 결제 1월 8일'), findsOneWidget);
    duty.purchases.onClose();
  });

  testWidgets('is there for whoever has it from elsewhere', (tester) async {
    await open(
      tester,
      plus: PlusLine()..answers[PlusLine.minePath] = PlusLine.paying,
    );
    expect(findText('쓰는 중 · 다음 결제 1월 8일'), findsOneWidget);
  });
}
