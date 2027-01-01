import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.dutyit.app/plus');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final asked = <(String, Object?)>[];
  Object? answer;

  setUp(() {
    asked.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add((call.method, (call.arguments as Map)['id']));
      if (answer case final Exception error) throw error;
      return answer;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Matcher refuses(ShopRefusal refusal) => throwsA(refusal);

  test('says what a month costs the way it is said in Korean', () async {
    answer = {'price': '₩2,200', 'amount': '2200', 'currency': 'KRW'};
    final price = await PlusShop().offer('duit_plus_monthly');
    expect(price!.text, '2,200원');
    expect(asked, [('offer', 'duit_plus_monthly')]);

    // Where one pays in something else, the store knows better how.
    answer = {'price': r'$1.99', 'amount': '1.99', 'currency': 'USD'};
    expect((await PlusShop().offer('duit_plus_monthly'))!.text, r'$1.99');
    answer = {'price': '₩2,200.50', 'amount': '2200.5', 'currency': 'KRW'};
    expect((await PlusShop().offer('duit_plus_monthly'))!.text, '₩2,200.50');

    answer = null;
    expect(await PlusShop().offer('duit_plus_monthly'), isNull);
  });

  test('hands on what the store has signed', () async {
    answer = {'id': '7', 'data': 'signed'};
    final receipt = await PlusShop().buy('duit_plus_monthly');
    expect((receipt.id, receipt.data), ('7', 'signed'));

    answer = [
      {'id': '7', 'data': 'signed'},
      {'id': '8'},
      'something else',
    ];
    for (final ask in [
      PlusShop().unfinished,
      PlusShop().owned,
      PlusShop().restore,
    ]) {
      expect([for (final it in await ask()) it.id], ['7']);
    }
    answer = null;
    expect(await PlusShop().unfinished(), isEmpty);
    await PlusShop().finish(receipt);
    expect(asked.last, ('finish', '7'));
  });

  test('says why nothing came of it', () async {
    answer = 'cancelled';
    await expectLater(PlusShop().buy('id'), refuses(ShopRefusal.left));
    await expectLater(PlusShop().restore(), refuses(ShopRefusal.left));
    answer = 'waiting';
    await expectLater(PlusShop().buy('id'), refuses(ShopRefusal.waiting));
    answer = PlatformException(code: 'notAllowed');
    await expectLater(PlusShop().buy('id'), refuses(ShopRefusal.notAllowed));
    answer = PlatformException(code: 'failed', message: 'StoreKitError');
    await expectLater(PlusShop().buy('id'), refuses(ShopRefusal.failed));
    answer = null;
    await expectLater(PlusShop().buy('id'), refuses(ShopRefusal.failed));
    messenger.setMockMethodCallHandler(channel, null);
    await expectLater(PlusShop().unfinished(), refuses(ShopRefusal.failed));
  });

  test('tells of what comes from the store by itself', () async {
    var changes = 0;
    PlusShop().listen(() => changes++);
    Future<void> say(String method) => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method)),
      (_) {},
    );
    await say('changed');
    await say('something');
    expect(changes, 1);
  });

  test('is there where the app can sell something', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(PlusShop.ofThisPhone, isNotNull);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(PlusShop.ofThisPhone, isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}
