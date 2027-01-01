import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What a month of 듀잇 플러스 costs in the store of this phone.
@immutable
class PlusPrice {
  const PlusPrice({
    required this.shown,
    required this.amount,
    required this.currency,
  });

  /// As the store writes it.
  final String shown;
  final String amount;
  final String currency;

  /// `2,200원`, and as the store writes it where one pays in something else.
  String get text => switch ((currency, int.tryParse(amount))) {
    ('KRW', final won?) => '${DutyWords.grouped(won)}원',
    _ => shown,
  };

  @override
  bool operator ==(Object other) =>
      other is PlusPrice &&
      other.shown == shown &&
      other.amount == amount &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(shown, amount, currency);
}

/// A purchase as the store hands it out.
@immutable
class PlusReceipt {
  const PlusReceipt({required this.id, required this.data});

  final String id;

  /// Signed by the store, for the server alone to read.
  final String data;
}

/// Why the store hands out nothing, or not yet.
enum ShopRefusal implements Exception {
  /// The person closed its sheet.
  left,

  /// Somebody else has to allow it first, as a parent.
  waiting,

  /// This phone may not buy anything.
  notAllowed,
  failed,
}

/// The store of this phone. It alone knows what a month costs and who has
/// paid; whether that is good is for the server to say.
class PlusShop {
  PlusShop({
    this.store = PlusStore.apple,
    this._channel = const MethodChannel('com.dutyit.app/plus'),
  });

  /// Null on a phone whose store the app cannot sell in.
  static PlusShop? get ofThisPhone =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? PlusShop()
      : null;

  final PlusStore store;
  final MethodChannel _channel;

  /// Is called whenever the store has something nobody bought here just now: a
  /// renewal, or a purchase that was made elsewhere or had to be allowed.
  void listen(void Function() onChanged) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') onChanged();
      });

  /// What the subscription [id] costs a month. Null while the store does not
  /// sell it.
  Future<PlusPrice?> offer(String id) async =>
      switch (await _ask('offer', id)) {
        {
          'price': final String shown,
          'amount': final String amount,
          'currency': final String currency,
        } =>
          PlusPrice(shown: shown, amount: amount, currency: currency),
        _ => null,
      };

  /// Has the store sell [id]. Throws a [ShopRefusal] where that comes to
  /// nothing.
  Future<PlusReceipt> buy(String id) async =>
      _receipt(await _ask('buy', id)) ?? (throw ShopRefusal.failed);

  /// What was bought and is not [finish]ed.
  Future<List<PlusReceipt>> unfinished() async =>
      _receipts(await _ask('unfinished'));

  /// What the account of the phone's store has now, as far as the phone knows.
  Future<List<PlusReceipt>> owned() async => _receipts(await _ask('owned'));

  /// The same, but where the phone knows of nothing the store has a look, for
  /// which it may ask to sign in.
  Future<List<PlusReceipt>> restore() async => _receipts(await _ask('restore'));

  /// Tells the store that the server has [receipt]. Until then it is handed
  /// out again and again.
  Future<void> finish(PlusReceipt receipt) => _ask('finish', receipt.id);

  /// Shows where the subscription can be ended, and is done when that is
  /// closed. False where it cannot be shown.
  Future<bool> manage() async => await _ask('manage') == true;

  Future<Object?> _ask(String method, [String? id]) async {
    try {
      final answer = await _channel.invokeMethod<Object?>(method, {'id': ?id});
      return switch (answer) {
        'cancelled' => throw ShopRefusal.left,
        'waiting' => throw ShopRefusal.waiting,
        _ => answer,
      };
    } on PlatformException catch (error) {
      throw error.code == 'notAllowed'
          ? ShopRefusal.notAllowed
          : ShopRefusal.failed;
    } on MissingPluginException {
      throw ShopRefusal.failed;
    }
  }

  static PlusReceipt? _receipt(Object? value) => switch (value) {
    {'id': final String id, 'data': final String data} => PlusReceipt(
      id: id,
      data: data,
    ),
    _ => null,
  };

  static List<PlusReceipt> _receipts(Object? value) => [
    if (value is List)
      for (final item in value) ?_receipt(item),
  ];
}
