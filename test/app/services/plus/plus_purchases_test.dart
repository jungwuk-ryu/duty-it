import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/plus_shop.dart';

const _path = PlusLine.purchasesPath;

void main() {
  late PlusLine api;
  late FakePlusShop shop;
  late MemoryStorage storage;
  late DateTime now;
  late int changes;

  setUp(() {
    api = PlusLine();
    shop = FakePlusShop();
    storage = MemoryStorage();
    now = DateTime(2026, 12, 8, 12);
    changes = 0;
  });

  /// The app, started anew on the same phone.
  Future<(PlusService, PlusPurchases)> start({
    bool hasShop = true,
    bool isReady = true,
  }) async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    final plus = PlusService(
      api: api,
      box: box,
      isOffered: () => true,
      currentUid: () => api.uid,
      authChanges: api.signIns.stream,
      onChange: () => changes++,
      now: () => now,
    )..onInit();
    final purchases = PlusPurchases(
      plus: plus,
      api: api,
      shop: hasShop ? shop : null,
      box: box,
      now: () => now,
    )..onInit();
    if (isReady) {
      purchases.onReady();
      await plus.check();
    }
    return (plus, purchases);
  }

  /// Lets everything come to rest, and an hour or more go by if need be.
  Future<void> rest(WidgetTester tester, [Duration? time]) async {
    await tester.pump(time);
    await tester.pump();
    await tester.pump();
  }

  void stop((PlusService, PlusPurchases) app) {
    app.$2.onClose();
    app.$1.onClose();
  }

  Future<void> signIn(WidgetTester tester, String? uid) async {
    api.uid = uid;
    api.signIns.add(uid);
    await rest(tester);
  }

  List<Object?> sentReceipts() => [
    for (final it in api.sent) it['verificationData'],
  ];

  testWidgets('knows the price where it can be bought', (tester) async {
    final app = await start();
    await rest(tester);
    expect(app.$2.price.value, FakePlusShop.won);

    // The server takes nothing from this store any more.
    api.answers[PlusLine.plansPath] = {
      ...PlusLine.plans,
      'products': <Object?>[],
    };
    await app.$1.check();
    await rest(tester);
    expect(app.$2.price.value, isNull);
    stop(app);

    final other = await start(hasShop: false);
    await rest(tester);
    expect(other.$2.price.value, isNull);
    expect(await other.$2.buy(), PurchaseEnd.failed);
    expect(await other.$2.manage(), isFalse);
    stop(other);
  });

  testWidgets('asks for the price again until the store answers', (
    tester,
  ) async {
    shop.refuses = ShopRefusal.failed;
    final app = await start();
    await rest(tester);
    expect(app.$2.price.value, isNull);
    shop.refuses = null;
    app.$2.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await rest(tester);
    expect(app.$2.price.value, FakePlusShop.won);

    // It may change while the app lies there for long.
    shop
      ..asked.clear()
      ..price = const PlusPrice(
        shown: '₩2,500',
        amount: '2500',
        currency: 'KRW',
      );
    app.$2.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await rest(tester);
    expect(shop.asked, isEmpty);
    now = now.add(const Duration(hours: 1));
    app.$2.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await rest(tester);
    expect(app.$2.price.value!.text, '2,500원');
    stop(app);
  });

  testWidgets('buys it, and finishes it once the server has it', (
    tester,
  ) async {
    final app = await start();
    await rest(tester);
    shop.asked.clear();
    final buying = app.$2.buy();
    await rest(tester);
    expect(await buying, PurchaseEnd.started);
    expect(api.sent, [
      {'store': 'APPLE', 'verificationData': 'signed-1', 'restore': false},
    ]);
    expect(shop.asked, ['buy duit_plus_monthly', 'finish 1']);
    expect(shop.waiting, isEmpty);
    expect(app.$1.mine.value!.isPlus, isTrue);
    expect(app.$1.itemSlots, 100);
    expect(app.$2.hold.value, isNull);
    // The assistant answers more from now on.
    expect(changes, 1);
    stop(app);

    // It is known at the next start, before anybody answers.
    api.answers
      ..[PlusLine.plansPath] = 503
      ..[PlusLine.minePath] = 503;
    final later = await start(isReady: false);
    expect(later.$1.mine.value!.isPlus, isTrue);
    stop(later);
  });

  testWidgets('leaves everything as it is where nothing is bought', (
    tester,
  ) async {
    final app = await start();
    await rest(tester);
    for (final (refusal, end) in [
      (ShopRefusal.left, PurchaseEnd.left),
      (ShopRefusal.notAllowed, PurchaseEnd.notAllowed),
      (ShopRefusal.failed, PurchaseEnd.failed),
    ]) {
      shop.refuses = refusal;
      final buying = app.$2.buy();
      await rest(tester);
      expect(await buying, end);
      expect(app.$2.hold.value, isNull);
    }
    expect(api.sent, isEmpty);
    expect(storage.saved, isNot(contains('local/plusBuyer')));
    stop(app);
  });

  testWidgets('tries again until the server has confirmed it', (tester) async {
    final app = await start();
    await rest(tester);
    api.answers[_path] = FakeDutyApi.fail(503, 'PLUS_STORE_UNAVAILABLE');
    final buying = app.$2.buy();
    await rest(tester);
    expect(await buying, PurchaseEnd.unconfirmed);
    expect(app.$2.hold.value, PurchaseEnd.unconfirmed);
    expect(shop.waiting, hasLength(1));
    expect(app.$1.mine.value!.isPlus, isFalse);

    // After a quarter of a minute, a minute and five.
    await rest(tester, const Duration(seconds: 14));
    expect(api.sent, hasLength(1));
    await rest(tester, const Duration(seconds: 2));
    expect(api.sent, hasLength(2));
    await rest(tester, const Duration(seconds: 61));
    expect(api.sent, hasLength(3));
    await rest(tester, const Duration(seconds: 61));
    expect(api.sent, hasLength(3));

    // Whoever comes back to the app need not wait.
    api.answers[_path] = PlusLine.paying;
    app.$2.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await rest(tester);
    expect(sentReceipts(), List.filled(4, 'signed-1'));
    expect(shop.waiting, isEmpty);
    expect(app.$2.hold.value, isNull);
    expect(app.$1.mine.value!.isPlus, isTrue);
    await rest(tester, const Duration(hours: 2));
    expect(api.sent, hasLength(4));
    stop(app);
  });

  testWidgets('waits as long as the server asks for', (tester) async {
    final app = await start();
    await rest(tester);
    api.answers[_path] = RequestFail(
      Response(
        statusCode: 429,
        bodyString: jsonEncode({
          'code': 'TOO_MANY_ATTEMPTS',
          'message': '잠시 뒤에 다시 시도해 주세요.',
          'timestamp': '2026-12-08T12:00:00',
          'retryAfterSeconds': 400,
        }),
      ),
    );
    unawaited(app.$2.buy());
    await rest(tester);
    api.answers[_path] = PlusLine.paying;
    await rest(tester, const Duration(seconds: 399));
    expect(api.sent, hasLength(1));
    await rest(tester, const Duration(seconds: 2));
    expect(app.$1.mine.value!.isPlus, isTrue);
    stop(app);
  });

  testWidgets('brings a purchase of last time at the next start', (
    tester,
  ) async {
    api.answers[_path] = 503;
    final first = await start();
    await rest(tester);
    unawaited(first.$2.buy());
    await rest(tester);
    stop(first);

    api
      ..answers[_path] = PlusLine.paying
      ..sent.clear();
    final next = await start();
    await rest(tester);
    expect(sentReceipts(), ['signed-1']);
    expect(shop.waiting, isEmpty);
    expect(next.$1.mine.value!.isPlus, isTrue);
    stop(next);
  });

  testWidgets('gives a purchase to nobody but the one who bought it', (
    tester,
  ) async {
    api.answers[_path] = 503;
    final app = await start();
    await rest(tester);
    unawaited(app.$2.buy());
    await rest(tester);
    api
      ..answers[_path] = PlusLine.paying
      ..sent.clear();

    await signIn(tester, 'B');
    expect(app.$2.hold.value, isNull);
    app.$2.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await rest(tester, const Duration(hours: 2));
    expect(api.sent, isEmpty);
    stop(app);
    // Nor after a restart.
    final next = await start();
    await rest(tester);
    expect(api.sent, isEmpty);

    await signIn(tester, 'A');
    expect(sentReceipts(), ['signed-1']);
    expect(next.$1.mine.value!.isPlus, isTrue);

    // What comes later is anybody's who is signed in: the server knows whose.
    await signIn(tester, 'B');
    api
      ..sent.clear()
      ..answers[_path] = FakeDutyApi.fail(409, 'PLUS_LINKED_TO_OTHER');
    shop
      ..bring()
      ..tell();
    await rest(tester);
    expect(sentReceipts(), ['signed-2']);
    stop(next);
  });

  testWidgets('drops an answer that comes for somebody else', (tester) async {
    final app = await start();
    await rest(tester);
    api.holdsBack = Completer();
    final buying = app.$2.buy();
    await rest(tester);
    await signIn(tester, 'B');
    api.holdsBack!.complete();
    api.holdsBack = null;
    expect(await buying, PurchaseEnd.unconfirmed);
    await rest(tester);
    expect(app.$1.mine.value!.isPlus, isFalse);
    expect(app.$2.hold.value, isNull);
    expect(shop.waiting, hasLength(1));
    stop(app);
  });

  testWidgets('waits for the one who has to allow it', (tester) async {
    final app = await start();
    await rest(tester);
    shop.refuses = ShopRefusal.waiting;
    final buying = app.$2.buy();
    await rest(tester);
    expect(await buying, PurchaseEnd.waiting);
    expect(app.$2.hold.value, PurchaseEnd.waiting);
    expect(api.sent, isEmpty);

    shop
      ..refuses = null
      ..bring()
      ..tell();
    await rest(tester);
    expect(app.$1.mine.value!.isPlus, isTrue);
    expect(app.$2.hold.value, isNull);
    stop(app);
  });

  testWidgets('says that another account uses it, once', (tester) async {
    final app = await start();
    await rest(tester);
    api.answers[_path] = FakeDutyApi.fail(409, 'PLUS_LINKED_TO_OTHER');
    final buying = app.$2.buy();
    await rest(tester);
    expect(await buying, PurchaseEnd.linked);
    expect(app.$2.hold.value, PurchaseEnd.linked);
    app.$2.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await rest(tester, const Duration(hours: 2));
    expect(api.sent, hasLength(1));
    expect(shop.waiting, hasLength(1));

    // Asked for, it is brought over here.
    api.answers[_path] = PlusLine.paying;
    final restoring = app.$2.restore();
    await rest(tester);
    expect(await restoring, (PurchaseEnd.started, null));
    expect(api.sent.last['restore'], isTrue);
    expect(app.$1.mine.value!.isPlus, isTrue);
    expect(app.$2.hold.value, isNull);
    expect(shop.waiting, isEmpty);
    stop(app);
  });

  testWidgets('gets back what was bought before', (tester) async {
    final app = await start();
    await rest(tester);
    Future<(PurchaseEnd, String?)> restore() async {
      final restoring = app.$2.restore();
      await rest(tester);
      return restoring;
    }

    expect(await restore(), (PurchaseEnd.nothing, null));
    expect(api.sent, isEmpty);
    shop.refuses = ShopRefusal.left;
    expect(await restore(), (PurchaseEnd.left, null));
    shop.refuses = null;

    shop.has.add(const PlusReceipt(id: '7', data: 'signed-7'));
    // It is over.
    api.answers[_path] = PlusLine.free;
    expect(await restore(), (PurchaseEnd.nothing, null));
    api.answers[_path] = 503;
    expect(await restore(), (PurchaseEnd.failed, null));
    expect(app.$2.hold.value, isNull);
    api.answers[_path] = FakeDutyApi.fail(409, 'PLUS_LINKED_TO_OTHER');
    // In the words of the server, which here are its code.
    expect(await restore(), (PurchaseEnd.linked, 'PLUS_LINKED_TO_OTHER'));
    expect(app.$2.hold.value, isNull);
    api.answers[_path] = PlusLine.paying;
    expect(await restore(), (PurchaseEnd.started, null));
    stop(app);
  });

  testWidgets('has the server look again after a visit to the store', (
    tester,
  ) async {
    api.answers[PlusLine.minePath] = PlusLine.paying;
    final app = await start();
    await rest(tester);
    changes = 0;
    shop.has.add(const PlusReceipt(id: '7', data: 'signed-7'));
    final ended = {
      ...PlusLine.paying,
      'subscription': {
        ...(PlusLine.paying['subscription']! as Map<String, Object?>),
        'autoRenews': false,
      },
    };
    api.answers[_path] = ended;
    final managing = app.$2.manage();
    await rest(tester);
    expect(await managing, isTrue);
    await rest(tester);
    expect(sentReceipts(), ['signed-7']);
    expect(api.sent.single['restore'], isFalse);
    expect(app.$1.mine.value!.subscription!.autoRenews, isFalse);
    // It is as good as before until it runs out.
    expect(changes, 0);

    shop.canManage = false;
    expect(await app.$2.manage(), isFalse);
    stop(app);
  });

  testWidgets('does nothing for a guest', (tester) async {
    api.uid = null;
    shop.bring();
    final app = await start();
    await rest(tester);
    expect(app.$2.price.value, FakePlusShop.won);
    expect(await app.$2.buy(), PurchaseEnd.failed);
    expect(await app.$2.restore(), (PurchaseEnd.failed, null));
    expect(api.sent, isEmpty);
    // The one who signs in is asked about it.
    await signIn(tester, 'A');
    expect(sentReceipts(), ['signed-1']);
    stop(app);
  });
}
