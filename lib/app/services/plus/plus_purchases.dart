import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/server_answer.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

/// What came of buying 듀잇 플러스, or of getting it back.
enum PurchaseEnd {
  /// It can be used from now on.
  started,

  /// The person thought better of it.
  left,

  /// Somebody else has to allow it first.
  waiting,

  /// It is paid for, and the server could not be told or could not ask the
  /// store yet. That is tried again without anybody doing anything.
  unconfirmed,

  /// Another account of the app uses it.
  linked,

  /// The store has nothing that could be used.
  nothing,

  /// This phone may not buy anything.
  notAllowed,
  failed,
}

/// Buys 듀잇 플러스 in the store of this phone and brings what was bought to
/// the server, which has to confirm it.
///
/// Nobody may lose what they paid for: a purchase is finished only once the
/// server has it. Until then the store hands it out again, and it is tried
/// again, for the account that bought it and no other.
class PlusPurchases extends GetxService with WidgetsBindingObserver {
  PlusPurchases({
    required this._plus,
    required this._api,
    required this._shop,
    required this._box,
    this._now = DateTime.now,
  });

  factory PlusPurchases.ofThisPhone(PlusService plus) => PlusPurchases(
    plus: plus,
    api: Get.find<ApiClient>(),
    shop: PlusShop.ofThisPhone,
    box: LocalBox(DutyRecords.boxName),
  );

  static PlusPurchases? get current =>
      Get.isRegistered<PlusPurchases>() ? Get.find<PlusPurchases>() : null;

  static const path = '/v1/plus/purchases';

  /// Who bought what is not confirmed yet.
  static const _buyerKey = 'local/plusBuyer';
  static const _staleAfter = Duration(hours: 1);
  static const _waits = [
    Duration(seconds: 15),
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
  ];

  final PlusService _plus;
  final ApiClient _api;

  /// Null on a phone whose store the app cannot sell in.
  final PlusShop? _shop;
  final LocalBox _box;
  final DateTime Function() _now;

  /// What a month costs here. Null where it is not for sale, and as long as
  /// the store has not said.
  final price = Rxn<PlusPrice>();

  /// Why what was bought cannot be used yet: [PurchaseEnd.waiting],
  /// [PurchaseEnd.unconfirmed] or [PurchaseEnd.linked].
  final hold = Rxn<PurchaseEnd>();

  final _lock = Lock();
  final _followers = <Worker>[];

  /// The purchases that another account uses, with whom they were tried for.
  final _linked = <(String, String)>{};
  Future<void>? _pricing;
  DateTime? _pricedAt;
  Timer? _retry;
  int _failures = 0;

  /// The store that this phone buys in.
  PlusStore? get store => _shop?.store;

  /// What 듀잇 플러스 is called there. Null while the server does not take
  /// purchases from it.
  String? get _product => _plus.plans.value?.products[store];

  String? get _buyer => _box.read<String>(_buyerKey);

  set _buyer(String? uid) => unawaited(
    (uid == null ? _box.remove(_buyerKey) : _box.write(_buyerKey, uid))
        .catchError((_) {}),
  );

  @override
  void onInit() {
    super.onInit();
    final shop = _shop;
    if (shop == null) return;
    WidgetsBinding.instance.addObserver(this);
    shop.listen(() => unawaited(_follow()));
    _followers.addAll([
      ever(_plus.plans, (_) => unawaited(look())),
      ever(_plus.account, (_) {
        _rest();
        hold.value = null;
        unawaited(handIn());
      }),
    ]);
  }

  @override
  void onReady() {
    super.onReady();
    if (!isClosed) unawaited(look());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _rest();
    for (final follower in _followers) {
      follower.dispose();
    }
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final at = _pricedAt;
    if (at == null || _now().difference(at).abs() >= _staleAfter) {
      unawaited(_lookAtPrice());
    }
    if (hold.value != null) unawaited(handIn());
  }

  /// Asks the store what it costs now, and brings the server what is left of
  /// earlier purchases.
  Future<void> look() async {
    await _lookAtPrice();
    await handIn();
  }

  Future<void> _lookAtPrice() =>
      _pricing ??= _askPrice().whenComplete(() => _pricing = null);

  Future<void> _askPrice() async {
    final product = _product;
    if (product == null) {
      price.value = null;
      return;
    }
    try {
      final offer = await _shop!.offer(product);
      if (isClosed) return;
      _pricedAt = _now();
      price.value = offer;
    } on ShopRefusal {
      // Without a connection. What it cost a while ago it still costs.
    }
  }

  /// The store has something new.
  Future<void> _follow() async {
    await handIn();
    // It may have ended just as well.
    await _plus.check();
  }

  /// Has the store sell it, to the account that is signed in.
  Future<PurchaseEnd> buy() => _lock.synchronized(() async {
    final (uid, shop, product) = (_plus.account.value, _shop, _product);
    if (isClosed || uid == null || shop == null || product == null) {
      return PurchaseEnd.failed;
    }
    final before = _buyer;
    // The app may be gone before the purchase is through.
    _buyer = uid;
    final PlusReceipt receipt;
    try {
      receipt = await shop.buy(product);
    } on ShopRefusal catch (refusal) {
      if (refusal == ShopRefusal.waiting) {
        if (_isStill(uid)) hold.value = PurchaseEnd.waiting;
      } else {
        _buyer = before;
      }
      return _endOf(refusal);
    }
    final (end, _) = await _send(uid, receipt);
    return end;
  });

  /// Gives the signed-in account what the person has bought before, also when
  /// another account of theirs used it so far. Where the server has a reason
  /// not to, it comes along in its own words.
  Future<(PurchaseEnd, String?)> restore() => _lock.synchronized(() async {
    final (uid, shop) = (_plus.account.value, _shop);
    if (isClosed || uid == null || shop == null) {
      return (PurchaseEnd.failed, null);
    }
    final List<PlusReceipt> receipts;
    try {
      receipts = await shop.restore();
    } on ShopRefusal catch (refusal) {
      return (_endOf(refusal), null);
    }
    var answer = (PurchaseEnd.nothing, null as String?);
    for (final receipt in receipts) {
      answer = await _send(uid, receipt, restores: true);
      if (answer.$1 == PurchaseEnd.started) break;
    }
    return answer;
  });

  /// Brings the server what the store still has for it.
  Future<void> handIn() => _lock.synchronized(() async {
    final (uid, shop) = (_plus.account.value, _shop);
    if (isClosed || uid == null || shop == null || _product == null) return;
    if (_buyer case final buyer? when buyer != uid) return;
    final List<PlusReceipt> receipts;
    try {
      receipts = await shop.unfinished();
    } on ShopRefusal {
      return;
    }
    if (receipts.isEmpty && hold.value == PurchaseEnd.unconfirmed) {
      hold.value = null;
    }
    for (final receipt in receipts) {
      if (_linked.contains((uid, receipt.id))) continue;
      await _send(uid, receipt);
      if (!_isStill(uid)) return;
    }
  });

  /// Shows where the subscription can be ended. False where that is not
  /// possible here.
  Future<bool> manage() async {
    final shop = _shop;
    if (shop == null || !await shop.manage()) return false;
    unawaited(_renew(shop));
    return true;
  }

  /// Has the server look at the store again. By itself it hears of a change a
  /// few minutes later.
  Future<void> _renew(PlusShop shop) => _lock.synchronized(() async {
    final uid = _plus.account.value;
    if (isClosed || uid == null) return;
    try {
      for (final receipt in await shop.owned()) {
        if (!_isStill(uid) || _linked.contains((uid, receipt.id))) return;
        await _send(uid, receipt);
      }
    } on ShopRefusal {
      return;
    }
  });

  bool _isStill(String uid) => !isClosed && _plus.account.value == uid;

  Future<(PurchaseEnd, String?)> _send(
    String uid,
    PlusReceipt receipt, {
    bool restores = false,
  }) async {
    final shop = _shop!;
    final result = await _api.ask(
      'POST',
      path,
      body: {
        'store': shop.store.code,
        'verificationData': receipt.data,
        'restore': restores,
      },
      read: ServerAnswer.one(MyPlus.fromValue),
    );
    // Whoever it was bought for gets it when they are back.
    if (!_isStill(uid)) return (PurchaseEnd.unconfirmed, null);
    switch (result) {
      case RequestSuccess(:final data):
        _rest();
        _buyer = null;
        hold.value = null;
        _plus.take(uid, data);
        try {
          await shop.finish(receipt);
        } on ShopRefusal {
          // It is handed out once more, and the server knows it already.
        }
        return (data.isPlus ? PurchaseEnd.started : PurchaseEnd.nothing, null);
      case RequestFail(:final serverFail)
          when serverFail?.code == 'PLUS_LINKED_TO_OTHER':
        _linked.add((uid, receipt.id));
        _buyer = null;
        if (!restores) hold.value = PurchaseEnd.linked;
        return (PurchaseEnd.linked, restores ? serverFail!.message : null);
      case final RequestFail failure:
        // What somebody gets back is still where it was.
        if (restores) return (PurchaseEnd.failed, null);
        hold.value = PurchaseEnd.unconfirmed;
        _planRetry(_waitAskedBy(failure));
        return (PurchaseEnd.unconfirmed, null);
    }
  }

  void _planRetry(Duration? asked) {
    final wait = _waits[_failures.clamp(0, _waits.length - 1).toInt()];
    _failures++;
    _retry?.cancel();
    _retry = Timer(asked ?? wait, () => unawaited(handIn()));
  }

  void _rest() {
    _retry?.cancel();
    _failures = 0;
  }

  static Duration? _waitAskedBy(RequestFail failure) {
    if (failure.response?.statusCode != 429) return null;
    try {
      final body = jsonDecode(failure.response!.bodyString!) as Map;
      return Duration(seconds: body['retryAfterSeconds'] as int);
    } catch (_) {
      return null;
    }
  }

  static PurchaseEnd _endOf(ShopRefusal refusal) => switch (refusal) {
    ShopRefusal.left => PurchaseEnd.left,
    ShopRefusal.waiting => PurchaseEnd.waiting,
    ShopRefusal.notAllowed => PurchaseEnd.notAllowed,
    ShopRefusal.failed => PurchaseEnd.failed,
  };
}
