import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/memory_box.dart';

const _plans = {
  'free': {'itemSlots': 5, 'dailyQuestions': 30},
  'plus': {'itemSlots': 20, 'dailyQuestions': 60},
  'products': [
    {'store': 'APPLE', 'productId': 'duit_plus_monthly'},
    {'store': 'HUAWEI', 'productId': 'duit_plus_monthly'},
  ],
};

const _free = {
  'plus': false,
  'itemSlots': 5,
  'dailyQuestions': 30,
  'subscription': null,
};

const _paying = {
  'plus': true,
  'itemSlots': 20,
  'dailyQuestions': 60,
  'subscription': {
    'store': 'APPLE',
    'status': 'ACTIVE',
    'autoRenews': true,
    'expiresAt': '2027-01-08T09:30:00',
  },
};

class _Api extends GetxService implements ApiClient {
  /// By path; a number is the status of a failure.
  final answers = <String, Object>{'/v1/plus/plans': _plans, '/v1/plus': _free};
  final asked = <String>[];
  Completer<void>? holdsBack;

  @override
  Future<RequestResult<T>> ask<T>(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    required T Function(Object? answer) read,
  }) async {
    asked.add(path);
    final answer = answers[path];
    await holdsBack?.future;
    return answer is int
        ? FakeDutyApi.fail(answer)
        : RequestSuccess(read(answer));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Api api;
  late MemoryStorage storage;
  late StreamController<String?> accounts;
  late DateTime now;
  String? uid;
  var isOffered = true;

  setUp(() {
    api = _Api();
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
    expect(service.itemSlots, 5);
    expect(service.mine.value!.isPlus, isFalse);
    expect(service.plans.value!.plus.dailyQuestions, 60);
    // A store this version does not know is none.
    expect(service.plans.value!.products, {
      PlusStore.apple: 'duit_plus_monthly',
    });

    api.answers['/v1/plus'] = _paying;
    await service.check();
    expect(service.itemSlots, 20);
    final subscription = service.mine.value!.subscription!;
    expect(subscription.status, PlusStatus.active);
    expect(subscription.expiresAt, DateTime.utc(2027, 1, 8, 9, 30));
  });

  test('has the last answer until there is another', () async {
    api.answers['/v1/plus'] = _paying;
    await (await open()).check();
    await pumpEventQueue();
    api.answers
      ..['/v1/plus/plans'] = 503
      ..['/v1/plus'] = 503;
    final service = await open();
    expect(service.itemSlots, 20);
    expect(service.mine.value, MyPlus.fromValue(_paying));
    expect(service.plans.value, PlusPlans.fromValue(_plans));
    await service.check();
    expect(service.itemSlots, 20);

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
    expect(api.asked, ['/v1/plus/plans']);
    expect(service.itemSlots, 5);

    api.answers['/v1/plus'] = _paying;
    await signIn('A');
    expect(service.itemSlots, 20);
    await signIn(null);
    expect(service.mine.value, isNull);
    expect(service.itemSlots, 5);
  });

  test('gives no account the answer for another', () async {
    final service = await open();
    api
      ..holdsBack = Completer()
      ..answers['/v1/plus'] = _paying;
    final checking = service.check();
    await pumpEventQueue();
    api.answers['/v1/plus'] = _free;
    await signIn('B');
    api.holdsBack!.complete();
    api.holdsBack = null;
    await checking;
    expect(service.mine.value!.isPlus, isFalse);
    expect(service.itemSlots, 5);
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
    api.answers['/v1/plus/plans'] = 404;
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
          ...(_paying['subscription']! as Map<String, Object?>),
          ...changes,
        });
    expect(of({}), isNotNull);
    expect(of({'store': 'GIFT'})!.store, PlusStore.gift);
    expect(of({'store': 'HUAWEI'}), isNull);
    expect(of({'status': 'PAUSED'}), isNull);
    expect(PlusSubscription.fromValue(null), isNull);
  });
}
