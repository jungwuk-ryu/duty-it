import 'dart:async';

import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';

/// The store of a phone, which sells for no money.
class FakePlusShop implements PlusShop {
  static const won = PlusPrice(
    shown: '₩2,200',
    amount: '2200',
    currency: 'KRW',
  );

  @override
  PlusStore store = PlusStore.apple;

  /// Null while the store does not sell it.
  PlusPrice? price = won;

  /// Why nothing comes of what it is asked for.
  ShopRefusal? refuses;

  /// What it still hands out, and what the account of the phone has.
  final waiting = <PlusReceipt>[];
  final has = <PlusReceipt>[];

  final asked = <String>[];
  bool canManage = true;

  /// Keeps whoever buys busy with it.
  Completer<void>? holdsBack;
  void Function()? _onChanged;
  int _sold = 0;

  /// Something comes that nobody bought here just now.
  PlusReceipt bring({bool isOwned = true}) {
    final receipt = PlusReceipt(id: '${++_sold}', data: 'signed-$_sold');
    waiting.add(receipt);
    if (isOwned) has.add(receipt);
    return receipt;
  }

  void tell() => _onChanged?.call();

  T _answer<T>(String method, T answer) {
    asked.add(method);
    if (refuses case final refusal?) throw refusal;
    return answer;
  }

  @override
  void listen(void Function() onChanged) => _onChanged = onChanged;

  @override
  Future<PlusPrice?> offer(String id) async => _answer('offer $id', price);

  @override
  Future<PlusReceipt> buy(String id) async {
    await holdsBack?.future;
    _answer('buy $id', null);
    return bring();
  }

  @override
  Future<List<PlusReceipt>> unfinished() async =>
      _answer('unfinished', [...waiting]);

  @override
  Future<List<PlusReceipt>> owned() async => _answer('owned', [...has]);

  @override
  Future<List<PlusReceipt>> restore() async => _answer('restore', [...has]);

  @override
  Future<void> finish(PlusReceipt receipt) async {
    _answer('finish ${receipt.id}', null);
    waiting.removeWhere((it) => it.id == receipt.id);
  }

  @override
  Future<bool> manage() async => _answer('manage', canManage);
}
