import 'dart:async';

import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/memory_box.dart';
import '../../../helpers/plus_line.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PlusLine api;
  late MemoryStorage storage;
  late StreamController<String?> accounts;
  late DateTime now;
  String? uid;
  var isOffered = true;

  setUp(() {
    api = PlusLine();
    storage = MemoryStorage();
    accounts = StreamController.broadcast();
    now = DateTime(2026, 12, 8, 12);
    uid = 'A';
    isOffered = true;
  });
  tearDown(() => accounts.close());

  Future<PlusService> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    final service = PlusService(
      api: api,
      box: box,
      isOffered: () => isOffered,
      currentUid: () => uid,
      authChanges: accounts.stream,
      now: () => now,
    )..onInit();
    addTearDown(service.onClose);
    return service;
  }

  Future<void> signIn(String? next) async {
    uid = next;
    accounts.add(next);
    await pumpEventQueue();
  }

  test('knows what there is for everybody and for this account', () async {
    final service = await open();
    expect(service.itemSlots, isNull);
    await service.check();
    expect(service.itemSlots, 10);
    expect(service.mine.value!.isPlus, isFalse);
    expect(service.plans.value!.plus.dailyQuestions, 60);
    // A store this version does not know is none.
    expect(service.plans.value!.products, {
      PlusStore.apple: 'duit_plus_monthly',
    });

    api.answers[PlusLine.minePath] = PlusLine.paying;
    await service.check();
    expect(service.itemSlots, 100);
    final subscription = service.mine.value!.subscription!;
    expect(subscription.status, PlusStatus.active);
    expect(subscription.expiresAt, DateTime.utc(2027, 1, 8, 9, 30));
  });

  test('has the last answer until there is another', () async {
    api.answers[PlusLine.minePath] = PlusLine.paying;
    await (await open()).check();
    await pumpEventQueue();
    api.answers
      ..[PlusLine.plansPath] = 503
      ..[PlusLine.minePath] = 503;
    final service = await open();
    expect(service.itemSlots, 100);
    expect(service.mine.value, MyPlus.fromValue(PlusLine.paying));
    expect(service.plans.value, PlusPlans.fromValue(PlusLine.plans));
    await service.check();
    expect(service.itemSlots, 100);

    // Somebody else's is of no use.
    uid = 'B';
    final others = await open();
    expect(others.plans.value, isNotNull);
    expect(others.itemSlots, isNull);
  });

  test('asks for the account that signs in, and not without one', () async {
    uid = null;
    final service = await open();
    await service.check();
    expect(api.asked, [PlusLine.plansPath]);
    expect(service.itemSlots, 10);

    api.answers[PlusLine.minePath] = PlusLine.paying;
    await signIn('A');
    expect(service.itemSlots, 100);
    await signIn(null);
    expect(service.mine.value, isNull);
    expect(service.itemSlots, 10);
  });

  test('gives no account the answer for another', () async {
    final service = await open();
    api
      ..holdsBack = Completer()
      ..answers[PlusLine.minePath] = PlusLine.paying;
    final checking = service.check();
    await pumpEventQueue();
    api.answers[PlusLine.minePath] = PlusLine.free;
    await signIn('B');
    api.holdsBack!.complete();
    api.holdsBack = null;
    await checking;
    expect(service.mine.value!.isPlus, isFalse);
    expect(service.itemSlots, 10);
  });

  test('believes no answer from before a purchase', () async {
    final service = await open();
    await service.check();
    final paying = MyPlus.fromValue(PlusLine.paying);
    api.holdsBack = Completer();
    final checking = service.check();
    await pumpEventQueue();
    // It is asked again, now that the server knows of it.
    api.answers[PlusLine.minePath] = PlusLine.paying;
    service
      ..take('B', MyPlus.fromValue(PlusLine.free))
      ..take('A', paying);
    expect(service.mine.value, paying);
    api.holdsBack!.complete();
    api.holdsBack = null;
    await checking;
    expect(service.mine.value, paying);
    service.take('B', MyPlus.fromValue(PlusLine.free));
    expect(service.mine.value, paying);
  });

  test('is not there where the server has nothing of it', () async {
    isOffered = false;
    final service = await open();
    await service.check();
    expect(api.asked, isEmpty);
    expect(service.plans.value, isNull);

    isOffered = true;
    await service.check();
    expect(service.plans.value, isNotNull);
    api.answers[PlusLine.plansPath] = 404;
    await service.check();
    expect(service.plans.value, isNull);
    await pumpEventQueue();
    expect((await open()).plans.value, isNull);
  });

  test('looks again when the app comes back after a while', () async {
    final service = await open();
    await service.check();
    api.asked.clear();
    now = now.add(const Duration(minutes: 59));
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(api.asked, isEmpty);
    now = now.add(const Duration(minutes: 1));
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(api.asked, hasLength(2));
  });

  test('reads a subscription of a kind it does not know as none', () {
    PlusSubscription? of(Map<String, Object?> changes) =>
        PlusSubscription.fromValue({
          ...(PlusLine.paying['subscription']! as Map<String, Object?>),
          ...changes,
        });
    expect(of({}), isNotNull);
    expect(of({'store': 'GIFT'})!.store, PlusStore.gift);
    expect(of({'store': 'HUAWEI'}), isNull);
    expect(of({'status': 'PAUSED'}), isNull);
    expect(PlusSubscription.fromValue(null), isNull);
  });
}
