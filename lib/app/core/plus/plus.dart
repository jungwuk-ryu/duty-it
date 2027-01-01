import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:flutter/foundation.dart';

/// How much an account may use of what the server has to pay for.
@immutable
class PlusPlan {
  const PlusPlan({required this.itemSlots, required this.dailyQuestions});

  PlusPlan.fromValue(Map<String, dynamic> value)
    : this(
        itemSlots: value['itemSlots'] as int,
        dailyQuestions: value['dailyQuestions'] as int,
      );

  /// How many items of one's own there is room for.
  final int itemSlots;

  /// How often the assistant can be asked in a day.
  final int dailyQuestions;

  Map<String, dynamic> toValue() => {
    'itemSlots': itemSlots,
    'dailyQuestions': dailyQuestions,
  };

  @override
  bool operator ==(Object other) =>
      other is PlusPlan &&
      other.itemSlots == itemSlots &&
      other.dailyQuestions == dailyQuestions;

  @override
  int get hashCode => Object.hash(itemSlots, dailyQuestions);
}

/// Where 듀잇 플러스 comes from.
enum PlusStore {
  apple('APPLE', '앱스토어'),
  google('GOOGLE', '구글 플레이'),

  /// Given by 듀잇. No store knows of it.
  gift('GIFT', null);

  const PlusStore(this.code, this.label);

  final String code;

  /// What people know the store by.
  final String? label;

  static PlusStore? fromCode(Object? code) =>
      values.where((store) => store.code == code).firstOrNull;
}

/// What there is for everybody and with 듀잇 플러스, and where that is sold.
@immutable
class PlusPlans {
  const PlusPlans({
    required this.free,
    required this.plus,
    this.products = const {},
  });

  factory PlusPlans.fromValue(Map<String, dynamic> value) => PlusPlans(
    free: PlusPlan.fromValue(value['free'] as Map<String, dynamic>),
    plus: PlusPlan.fromValue(value['plus'] as Map<String, dynamic>),
    products: {
      for (final product
          in (value['products'] as List).cast<Map<String, dynamic>>())
        ?PlusStore.fromCode(product['store']): product['productId'] as String,
    },
  );

  final PlusPlan free;
  final PlusPlan plus;

  /// What it is called in each store that sells it.
  final Map<PlusStore, String> products;

  Map<String, dynamic> toValue() => {
    'free': free.toValue(),
    'plus': plus.toValue(),
    'products': [
      for (final MapEntry(key: store, value: id) in products.entries)
        {'store': store.code, 'productId': id},
    ],
  };

  @override
  bool operator ==(Object other) =>
      other is PlusPlans &&
      other.free == free &&
      other.plus == plus &&
      mapEquals(other.products, products);

  @override
  int get hashCode => Object.hash(free, plus, products.length);
}

/// How a subscription is.
enum PlusStatus {
  active('ACTIVE'),

  /// It could not be paid for, and goes on while the store tries again.
  gracePeriod('GRACE_PERIOD'),

  /// It could not be paid for, or rests, and is of no use until then.
  onHold('ON_HOLD'),
  ended('ENDED');

  const PlusStatus(this.code);

  final String code;

  static PlusStatus? fromCode(Object? code) =>
      values.where((status) => status.code == code).firstOrNull;
}

@immutable
class PlusSubscription {
  const PlusSubscription({
    required this.store,
    required this.status,
    required this.autoRenews,
    required this.expiresAt,
  });

  /// Null for one of a kind this version does not know.
  static PlusSubscription? fromValue(Object? value) => switch (value) {
    {
      'store': final Object store,
      'status': final Object status,
      'autoRenews': final bool autoRenews,
      'expiresAt': final String expiresAt,
    } =>
      switch ((PlusStore.fromCode(store), PlusStatus.fromCode(status))) {
        (final store?, final status?) => PlusSubscription(
          store: store,
          status: status,
          autoRenews: autoRenews,
          expiresAt: ServerValue.time(expiresAt),
        ),
        _ => null,
      },
    _ => null,
  };

  final PlusStore store;
  final PlusStatus status;

  /// Whether it is paid for again when it runs out.
  final bool autoRenews;

  /// By Korea's clock.
  final DateTime expiresAt;

  Map<String, dynamic> toValue() => {
    'store': store.code,
    'status': status.code,
    'autoRenews': autoRenews,
    'expiresAt': ServerValue.writeTime(expiresAt),
  };

  @override
  bool operator ==(Object other) =>
      other is PlusSubscription &&
      other.store == store &&
      other.status == status &&
      other.autoRenews == autoRenews &&
      other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(store, status, autoRenews, expiresAt);
}

/// What somebody's own account may use now.
@immutable
class MyPlus {
  const MyPlus({required this.isPlus, required this.plan, this.subscription});

  factory MyPlus.fromValue(Map<String, dynamic> value) => MyPlus(
    isPlus: value['plus'] as bool,
    plan: PlusPlan.fromValue(value),
    subscription: PlusSubscription.fromValue(value['subscription']),
  );

  final bool isPlus;
  final PlusPlan plan;
  final PlusSubscription? subscription;

  Map<String, dynamic> toValue() => {
    'plus': isPlus,
    ...plan.toValue(),
    'subscription': subscription?.toValue(),
  };

  @override
  bool operator ==(Object other) =>
      other is MyPlus &&
      other.isPlus == isPlus &&
      other.plan == plan &&
      other.subscription == subscription;

  @override
  int get hashCode => Object.hash(isPlus, plan, subscription);
}
