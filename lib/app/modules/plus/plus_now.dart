import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:flutter/foundation.dart';

/// Where somebody stands with 듀잇 플러스.
enum PlusStanding {
  /// Without it.
  without,

  /// It is paid for again when the month is over.
  renewing,

  /// It was ended, and is good until the month is over.
  ending,

  /// It could not be paid for. The store tries again, and it is good until
  /// then.
  overdue,

  /// It could not be paid for, and is of no use until it is.
  resting,

  /// 듀잇 gave it to them.
  given,

  /// It is there, and this version cannot tell how.
  there;

  bool get isInUse => this != without && this != resting;
}

/// 듀잇 플러스 as it is at the moment for whoever holds the phone, and how
/// that is put into words.
@immutable
class PlusNow {
  const PlusNow({
    required this.plans,
    required this.today,
    this.mine,
    this.price,
    this.hold,
    this.store,
  });

  /// Null where there is nothing to say about it: it is neither for sale on
  /// this phone nor had by anybody. Nobody is told of what they cannot have.
  ///
  /// Follows every change within an `Obx`.
  static PlusNow? get current {
    final service = PlusService.current;
    final plans = service?.plans.value;
    if (service == null || plans == null) return null;
    final purchases = PlusPurchases.current;
    final now = PlusNow(
      plans: plans,
      today: service.today,
      mine: service.mine.value,
      price: purchases?.price.value,
      hold: purchases?.hold.value,
      store: purchases?.store,
    );
    final isNews = now.standing != PlusStanding.without || now.hold != null;
    return isNews || now.price != null ? now : null;
  }

  final PlusPlans plans;

  /// In Korea.
  final DateTime today;
  final MyPlus? mine;

  /// What a month costs on this phone; null where it is not for sale.
  final PlusPrice? price;

  /// What is in the way of a purchase that was made.
  final PurchaseEnd? hold;

  /// Where this phone buys, as far as the app can sell there.
  final PlusStore? store;

  PlusSubscription? get subscription => mine?.subscription;

  PlusStanding get standing {
    if (mine?.isPlus != true) {
      return subscription?.status == PlusStatus.onHold
          ? PlusStanding.resting
          : PlusStanding.without;
    }
    return switch (subscription) {
      null => PlusStanding.there,
      PlusSubscription(store: PlusStore.gift) => PlusStanding.given,
      PlusSubscription(status: PlusStatus.gracePeriod) => PlusStanding.overdue,
      PlusSubscription(autoRenews: true) => PlusStanding.renewing,
      _ => PlusStanding.ending,
    };
  }

  /// Whether it can be bought here and now.
  bool get isOffered =>
      standing == PlusStanding.without &&
      price != null &&
      hold != PurchaseEnd.unconfirmed &&
      hold != PurchaseEnd.linked;

  /// How much there is to use: what the account has, and before that what it
  /// would have.
  PlusPlan get plan => switch (mine) {
    MyPlus(isPlus: true, :final plan) => plan,
    _ => plans.plus,
  };

  /// `월 2,200원`.
  String? get perMonth => switch (price) {
    final price? => '월 ${price.text}',
    null => null,
  };

  /// What it says on the button that buys it.
  String get start => switch (price?.text) {
    final price? when price.endsWith('원') => '월 $price으로 시작하기',
    final price => ['시작하기', if (price != null) '월 $price'].join(' · '),
  };

  /// When it is paid for next. The server may not have heard of that yet, and
  /// a day gone by is of no use to anybody.
  String? get paysNext => switch (subscription?.expiresAt) {
    final at? when !at.isBefore(today) => '다음 결제 ${DutyWords.date(at)}',
    _ => null,
  };

  /// `1월 8일까지`, the last day it can be used.
  String? get lasts {
    // What ends at midnight is good for the day before.
    final at = subscription?.expiresAt.subtract(const Duration(seconds: 1));
    if (at == null || at.isBefore(today)) return null;
    final date = '${DutyWords.date(at)}까지';
    final isFarOff = at.difference(today).inDays > 300;
    return isFarOff ? '${at.year}년 $date' : date;
  }

  /// All of it in a few words, beside its name.
  String get line => switch (standing) {
    PlusStanding.without => switch (hold) {
      PurchaseEnd.unconfirmed => '결제를 확인하고 있어요',
      PurchaseEnd.waiting => '결제 허락을 기다리고 있어요',
      PurchaseEnd.linked => '다른 듀잇 계정에서 쓰고 있어요',
      _ => _join([
        '스티커 ${plan.itemSlots}칸과 AI 하루 ${plan.dailyQuestions}번',
        perMonth,
      ]),
    },
    PlusStanding.renewing => _join(['쓰는 중', paysNext]),
    PlusStanding.ending => lasts == null ? '해지했어요' : '$lasts 써요',
    PlusStanding.overdue => '결제 수단을 확인해 주세요',
    PlusStanding.resting => '결제가 되지 않아 쉬고 있어요',
    PlusStanding.given => _join(['듀잇이 드린 선물', lasts]),
    PlusStanding.there => '쓰는 중',
  };

  /// The same under its name on its own page.
  String? get note => switch (standing) {
    PlusStanding.without => _join([perMonth, '언제든 해지해요']),
    PlusStanding.renewing => _join(['쓰는 중이에요', paysNext]),
    PlusStanding.ending => _join([
      '해지했어요',
      if (lasts case final lasts?) '$lasts 써요',
    ]),
    PlusStanding.overdue => '결제가 되지 않았어요',
    PlusStanding.resting => '결제가 되지 않아 쉬고 있어요',
    PlusStanding.given => _join(['듀잇이 드린 선물이에요', lasts]),
    PlusStanding.there => '쓰는 중이에요',
  };

  static String _join(List<String?> parts) => parts.nonNulls.join(' · ');
}
