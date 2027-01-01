import 'dart:async';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_measure.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_picture.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_url_launcher.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/plus_shop.dart';
import '../../../helpers/shown_text.dart';

const _month =
    'D D E E O O N N O O D D E O D D E E V O N N N O D D N N O O E E D O O E E O';

/// What the server says of an account that has it.
Map<String, Object?> _having(
  Map<String, Object?> subscription, {
  bool isPlus = true,
}) => {
  'plus': isPlus,
  'itemSlots': isPlus ? 20 : 5,
  'dailyQuestions': isPlus ? 60 : 30,
  'subscription': {
    'store': 'APPLE',
    'status': 'ACTIVE',
    'autoRenews': true,
    'expiresAt': '2027-01-08T09:30:00',
    ...subscription,
  },
};

void main() {
  late DutySpaceFixture duty;
  late PlusLine line;
  late FakePlusShop shop;
  late FakeUrlLauncher launcher;
  late bool isSold;
  bool? result;

  setUp(() {
    LocalBox.storageFactory = (_) => MemoryStorage();
    line = PlusLine();
    shop = FakePlusShop();
    launcher = FakeUrlLauncher.install();
    result = null;
  });

  Future<void> open(
    WidgetTester tester, {
    DutyRole? role = DutyRole.nurse,
    String ids = _month,
    bool goesOn = false,
    bool hasShop = true,
    bool hasAlarms = false,
    double textScale = 1,
    Size size = const Size(390, 1200),
    Future<void> Function()? before,
  }) async {
    isSold = hasShop;
    duty = await DutySpaceFixture.open(
      ids: ids,
      plus: line,
      shop: hasShop ? shop : null,
      wake: hasAlarms ? FakeWakePhone() : null,
    );
    if (role != null) duty.store.saveSettings(DutySpaceSettings(role: role));
    await before?.call();
    await pumpDutyPage(
      tester,
      const Text('뒤'),
      size: size,
      textScale: textScale,
      routes: [GetPage(name: Routes.LOGIN, page: () => const Text('로그인 화면'))],
    );
    unawaited(
      PlusSheet.show(
        tester.element(find.text('뒤')),
        goesOn: goesOn,
      ).then((there) => result = there),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    // A button shows that it works for as long as it does.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    if (isSold) duty.purchases.onClose();
    await tester.pumpWidget(const SizedBox());
    closeDutySpace();
  }

  List<String> opened() => [for (final it in launcher.launches) it.url];

  /// The numbers of a card: what it says large, how many marks it has and how
  /// many of them stand out.
  (String, int, int) measure(WidgetTester tester, String label) {
    final card = tester
        .widgetList<PlusMeasure>(find.byType(PlusMeasure))
        .firstWhere((it) => it.label == label);
    return ('${card.number}${card.unit}', card.count, card.first);
  }

  String said(WidgetTester tester) =>
      tester.widget<PlusPicture>(find.byType(PlusPicture)).says;

  testWidgets('says what it brings and costs, and what stays free', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('월 2,200원 · 언제든 해지해요'), findsOneWidget);
    expect(measure(tester, '내 스티커'), ('100칸', 100, 10));
    expect(measure(tester, 'AI 콩이'), ('하루 60번', 60, 30));
    expect(findText('사진으로 만들어요. 무료는 10칸'), findsOneWidget);
    expect(findText('무료는 하루 30번'), findsOneWidget);
    expect(findText('나머지는 모두 무료예요'), findsOneWidget);
    expect(findText('근무표, 병동과 친구, 기록, 일지, 꾸미기와 기기 사이 동기화까지'), findsOneWidget);
    expect(findText('해지해도 만든 스티커는 그대로예요'), findsOneWidget);
    // All that has to be known before paying.
    expect(
      findText(
        '한 달마다 자동으로 결제돼요. 다음 결제일 하루 전까지 앱스토어의 구독 관리에서 '
        '해지하면 더는 결제되지 않아요. 값을 올릴 땐 30일 전에 알리고 다시 동의를 받아요. '
        '하루 60번을 줄일 때도 30일 전에 알려요.',
      ),
      findsOneWidget,
    );
    await tap(tester, '이용약관');
    await tap(tester, '개인정보 처리방침');
    expect(opened(), [
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
      'https://www.dutyit.net/privacy',
    ]);
    await close(tester);
  });

  testWidgets('speaks of alarms only where the app has them', (tester) async {
    await open(tester, hasAlarms: true);
    expect(
      findText('근무표, 알람, 병동과 친구, 기록, 일지, 꾸미기와 기기 사이 동기화까지'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('things stand on the first days, in their own shape', (
    tester,
  ) async {
    await open(tester);
    final things = find.descendant(
      of: find.byType(PlusPicture),
      matching: find.byType(ItemPicture),
    );
    expect(things, findsNWidgets(3));
    for (final thing in things.evaluate()) {
      final shape = (thing.widget as ItemPicture).item.shape(ItemPose.day);
      final size = thing.size!;
      expect(size.aspectRatio, closeTo(shape.width / shape.height, .01));
      expect(size.longestSide, lessThanOrEqualTo(60));
    }
    await close(tester);
  });

  testWidgets('the assistant says only what is sure', (tester) async {
    await open(tester);
    expect(said(tester), '12월 나이트는 7번이에요');
    final picture = tester.widget<PlusPicture>(find.byType(PlusPicture));
    expect([for (final (day, _) in picture.days) day.day], [8, 9, 10, 11, 12]);
    expect(
      [for (final (_, type) in picture.days) type?.id],
      ['N', 'O', 'O', 'D', 'D'],
    );
    await close(tester);
    // Some days of the month are missing.
    await open(tester, ids: 'D D E E O O N N O O');
    expect(said(tester), '궁금한 건 저한테 물어보세요');
    await close(tester);
    // No nights at all.
    await open(tester, ids: List.filled(31, 'D D D O').join(' '));
    expect(said(tester), startsWith('12월에 쉬는 날은 '));
    await close(tester);
    // A roster somebody had before says nothing to them any more.
    await open(tester, role: DutyRole.student);
    expect(said(tester), '궁금한 건 저한테 물어보세요');
    expect(
      findText('행사와 채용, 북마크, 캘린더, 실습 일지, 꾸미기와 기기 사이 동기화까지'),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('is there as soon as it is paid for', (tester) async {
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    await tester.pumpAndSettle();
    expect(shop.asked, contains('buy duit_plus_monthly'));
    expect(find.text('쓰는 중이에요 · 다음 결제 1월 8일'), findsOneWidget);
    expect(measure(tester, '내 스티커'), ('0 / 100칸', 100, 0));
    expect(findText('나머지는 모두 무료예요'), findsNothing);
    expect(find.text('구독 복원'), findsNothing);
    expect(result, isNull, reason: 'nothing waits for it');
    await tap(tester, '구독 관리 열기');
    expect(shop.asked, contains('manage'));
    expect(opened(), isEmpty);
    shop.canManage = false;
    await tap(tester, '구독 관리 열기');
    expect(opened(), ['https://apps.apple.com/account/subscriptions']);
    await close(tester);
  });

  testWidgets('goes on with what waits for it', (tester) async {
    await open(tester, goesOn: true);
    await tap(tester, '월 2,200원으로 시작하기');
    await tester.pumpAndSettle();
    expect(find.byType(PlusSheet), findsNothing);
    expect(result, isTrue);
    await close(tester);
  });

  testWidgets('somebody who closes it goes on without', (tester) async {
    await open(tester, goesOn: true);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    await close(tester);
  });

  testWidgets('a guest signs in first and goes on by themselves', (
    tester,
  ) async {
    line.uid = null;
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    await tester.pumpAndSettle();
    expect(find.text('로그인하고 시작해요'), findsOneWidget);
    expect(shop.asked, isNot(contains('buy duit_plus_monthly')));
    await tap(tester, '로그인하기');
    await tester.pumpAndSettle();
    expect(find.text('로그인 화면'), findsOneWidget);
    duty.signInFor(line);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('로그인하고 시작해요'), findsNothing);
    expect(shop.asked, contains('buy duit_plus_monthly'));
    expect(find.text('쓰는 중이에요 · 다음 결제 1월 8일'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a guest who has it already does not pay again', (tester) async {
    line
      ..uid = null
      ..answers[PlusLine.minePath] = _having({});
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    await tester.pumpAndSettle();
    await tap(tester, '로그인하기');
    await tester.pumpAndSettle();
    duty.signInFor(line);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(shop.asked, isNot(contains('buy duit_plus_monthly')));
    expect(find.text('구독 관리 열기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nothing is bought before the server has said', (tester) async {
    line
      ..uid = null
      ..answers[PlusLine.minePath] = _having({});
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    await tester.pumpAndSettle();
    await tap(tester, '로그인하기');
    await tester.pumpAndSettle();
    final held = line.holdsBack = Completer();
    duty.signInFor(line);
    Get.back<void>();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('로그인하고 시작해요'), findsNothing);
    expect(shop.asked, isNot(contains('buy duit_plus_monthly')));
    line.holdsBack = null;
    held.complete();
    await tester.pumpAndSettle();
    expect(shop.asked, isNot(contains('buy duit_plus_monthly')));
    expect(find.text('구독 관리 열기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a guest who changes their mind buys nothing', (tester) async {
    line.uid = null;
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    await tester.pumpAndSettle();
    await tap(tester, '로그인하기');
    await tester.pumpAndSettle();
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('로그인하고 시작해요'), findsOneWidget);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(shop.asked, isNot(contains('buy duit_plus_monthly')));
    expect(find.text('월 2,200원으로 시작하기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('says why nothing came of it', (tester) async {
    await open(tester);
    const failed = '앱스토어에서 결제하지 못했어요. 잠시 뒤에 다시 해 주세요';
    shop.refuses = ShopRefusal.failed;
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findText(failed), findsOneWidget);
    shop.refuses = ShopRefusal.notAllowed;
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findText(failed), findsNothing);
    expect(findTextContaining('스크린 타임의 ‘앱 내 구입’'), findsOneWidget);
    // What was before is of no interest while they try again.
    final held = shop.holdsBack = Completer();
    shop.refuses = ShopRefusal.left;
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findTextContaining('스크린 타임'), findsNothing);
    held.complete();
    await tester.pumpAndSettle();
    // Whoever turned back knows that they did.
    expect(findTextContaining('스크린 타임'), findsNothing);
    expect(findText(failed), findsNothing);
    expect(find.text('월 2,200원으로 시작하기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('waits for whoever is to allow it', (tester) async {
    await open(tester);
    shop.refuses = ShopRefusal.waiting;
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findText('허락을 기다리고 있어요'), findsOneWidget);
    expect(find.text('월 2,200원으로 시작하기'), findsOneWidget);
    // They do.
    shop
      ..refuses = null
      ..bring()
      ..tell();
    await tester.pumpAndSettle();
    expect(findText('허락을 기다리고 있어요'), findsNothing);
    expect(find.text('구독 관리 열기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nobody pays twice for what is not confirmed yet', (
    tester,
  ) async {
    line.answers[PlusLine.purchasesPath] = 503;
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findText('결제는 됐어요'), findsOneWidget);
    expect(find.text('월 2,200원으로 시작하기'), findsNothing);
    expect(findText('나머지는 모두 무료예요'), findsNothing);
    await tap(tester, '다시 확인하기');
    expect(findText('결제는 됐어요'), findsOneWidget);
    expect(shop.asked.where((it) => it.startsWith('buy')), hasLength(1));
    line.answers[PlusLine.purchasesPath] = PlusLine.paying;
    await tap(tester, '다시 확인하기');
    await tester.pumpAndSettle();
    expect(find.text('쓰는 중이에요 · 다음 결제 1월 8일'), findsOneWidget);
    await close(tester);
  });

  testWidgets('one in use by another account can be moved', (tester) async {
    line.answers[PlusLine.purchasesPath] = FakeDutyApi.fail(
      409,
      'PLUS_LINKED_TO_OTHER',
    );
    await open(tester);
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findText('다른 듀잇 계정에서 쓰고 있어요'), findsOneWidget);
    expect(find.text('월 2,200원으로 시작하기'), findsNothing);
    line.answers[PlusLine.purchasesPath] = PlusLine.paying;
    await tap(tester, '이 계정으로 옮기기');
    await tester.pumpAndSettle();
    expect(line.sent.last['restore'], isTrue);
    expect(find.text('구독 관리 열기'), findsOneWidget);
    expect(findText('구독을 확인했어요. 그대로 쓰면 돼요'), findsOneWidget);
    await close(tester);
  });

  testWidgets('gives the reason why one cannot be moved', (tester) async {
    line.answers[PlusLine.purchasesPath] = FakeDutyApi.fail(
      409,
      'PLUS_LINKED_TO_OTHER',
    );
    shop.bring();
    await open(tester);
    await tap(tester, '이 계정으로 옮기기');
    await tester.pumpAndSettle();
    expect(line.sent.last['restore'], isTrue);
    // In the server's own words.
    expect(findText('PLUS_LINKED_TO_OTHER'), findsOneWidget);
    expect(find.text('이 계정으로 옮기기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('finds again what was bought before', (tester) async {
    await open(tester);
    await tap(tester, '구독 복원');
    expect(findText('되찾을 구독이 없어요'), findsOneWidget);
    shop.refuses = ShopRefusal.failed;
    await tap(tester, '구독 복원');
    expect(findText('지금은 확인하지 못했어요. 잠시 뒤에 다시 해 주세요'), findsOneWidget);
    shop
      ..refuses = null
      ..bring();
    await tap(tester, '구독 복원');
    await tester.pumpAndSettle();
    expect(findText('구독을 확인했어요. 그대로 쓰면 돼요'), findsOneWidget);
    expect(find.text('구독 관리 열기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('an old trouble is forgotten once it is there', (tester) async {
    await open(tester);
    shop.refuses = ShopRefusal.failed;
    await tap(tester, '월 2,200원으로 시작하기');
    expect(findTextContaining('결제하지 못했어요'), findsOneWidget);
    // It was bought on another phone.
    line.answers[PlusLine.minePath] = _having({});
    unawaited(duty.plus.check());
    await tester.pumpAndSettle();
    expect(find.text('구독 관리 열기'), findsOneWidget);
    expect(findTextContaining('결제하지 못했어요'), findsNothing);
    await close(tester);
  });

  testWidgets('tells whoever could not pay where to mend that', (tester) async {
    line.answers[PlusLine.minePath] = _having({'status': 'GRACE_PERIOD'});
    await open(tester);
    expect(findText('아직은 그대로 쓸 수 있어요'), findsOneWidget);
    await tap(tester, '결제 수단 확인하기');
    expect(shop.asked, contains('manage'));
    await close(tester);

    line.answers[PlusLine.minePath] = _having({
      'status': 'ON_HOLD',
    }, isPlus: false);
    await open(tester);
    expect(findText('결제 수단을 고치면 이어져요'), findsOneWidget);
    expect(measure(tester, '내 스티커'), ('100칸', 100, 10));
    expect(find.text('월 2,200원으로 시작하기'), findsNothing);
    expect(find.text('결제 수단 확인하기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a gift needs nothing more', (tester) async {
    line.answers[PlusLine.minePath] = _having({
      'store': 'GIFT',
      'autoRenews': false,
      'expiresAt': '2027-04-01T00:00:00',
    });
    await open(tester);
    expect(find.text('듀잇이 드린 선물이에요 · 3월 31일까지'), findsOneWidget);
    expect(find.byType(AppNormalButton), findsNothing);
    expect(find.text('구독 관리 열기'), findsNothing);
    expect(findTextContaining('자동으로 결제돼요'), findsNothing);
    await close(tester);
  });

  testWidgets('what was bought elsewhere is ended there', (tester) async {
    line.answers[PlusLine.minePath] = _having({'store': 'GOOGLE'});
    await open(tester);
    expect(findTextContaining('구글 플레이의 구독 관리에서'), findsOneWidget);
    await tap(tester, '구독 관리 열기');
    expect(opened(), ['https://play.google.com/store/account/subscriptions']);
    expect(shop.asked, isNot(contains('manage')));
    await close(tester);

    // A phone that cannot reach the store it is from.
    line.answers[PlusLine.minePath] = _having({});
    await open(tester, hasShop: false);
    expect(find.text('쓰는 중이에요 · 다음 결제 1월 8일'), findsOneWidget);
    expect(find.text('구독 관리 열기'), findsNothing);
    expect(findTextContaining('앱스토어의 구독 관리에서'), findsOneWidget);
    await close(tester);
  });

  testWidgets('has room for large letters on a small phone', (tester) async {
    await open(tester, size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.dragUntilVisible(
      find.text('구독 복원'),
      find.byType(PlusSheet),
      const Offset(0, -120),
    );
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
