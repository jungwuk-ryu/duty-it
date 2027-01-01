import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/modules/plus/plus_now.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:duty_it/app/services/plus/plus_shop.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/plus_shop.dart';

const _free = PlusPlan(itemSlots: 10, dailyQuestions: 30);
const _plus = PlusPlan(itemSlots: 100, dailyQuestions: 60);

MyPlus _having({
  PlusStore store = PlusStore.apple,
  PlusStatus status = PlusStatus.active,
  bool autoRenews = true,
  String until = '2027-01-08T09:30:00Z',
  bool isPlus = true,
  PlusPlan plan = _plus,
}) => MyPlus(
  isPlus: isPlus,
  plan: plan,
  subscription: PlusSubscription(
    store: store,
    status: status,
    autoRenews: autoRenews,
    expiresAt: DateTime.parse(until),
  ),
);

PlusNow _now({
  MyPlus? mine,
  PlusPrice? price = FakePlusShop.won,
  PurchaseEnd? hold,
}) => PlusNow(
  plans: const PlusPlans(free: _free, plus: _plus),
  today: DateTime.utc(2026, 12, 8),
  mine: mine,
  price: price,
  hold: hold,
  store: PlusStore.apple,
);

void main() {
  test('says what it brings and costs to whoever is without it', () {
    for (final mine in [null, const MyPlus(isPlus: false, plan: _free)]) {
      final now = _now(mine: mine);
      expect(now.standing, PlusStanding.without);
      expect(now.standing.isInUse, isFalse);
      expect(now.isOffered, isTrue);
      expect(now.plan, _plus);
      expect(now.line, '스티커 100칸과 AI 하루 60번 · 월 2,200원');
      expect(now.note, '월 2,200원 · 언제든 해지해요');
      expect(now.start, '월 2,200원으로 시작하기');
    }
  });

  test('leaves an amount in another currency as the store writes it', () {
    final now = _now(
      price: const PlusPrice(shown: r'$1.99', amount: '1.99', currency: 'USD'),
    );
    expect(now.perMonth, r'월 $1.99');
    expect(now.start, r'시작하기 · 월 $1.99');
  });

  test('is not offered where the store has no price', () {
    final now = _now(price: null);
    expect(now.isOffered, isFalse);
    expect(now.line, '스티커 100칸과 AI 하루 60번');
    expect(now.note, '언제든 해지해요');
  });

  test('tells what is in the way of a purchase', () {
    final waiting = _now(hold: PurchaseEnd.waiting);
    expect(waiting.line, '결제 허락을 기다리고 있어요');
    // Whoever is to allow it may never do so.
    expect(waiting.isOffered, isTrue);
    final unconfirmed = _now(hold: PurchaseEnd.unconfirmed);
    expect(unconfirmed.line, '결제를 확인하고 있어요');
    expect(unconfirmed.isOffered, isFalse, reason: 'nobody pays twice');
    final linked = _now(hold: PurchaseEnd.linked);
    expect(linked.line, '다른 듀잇 계정에서 쓰고 있어요');
    expect(linked.isOffered, isFalse);
  });

  test('says when it is paid for next, as long as that is ahead', () {
    final now = _now(mine: _having());
    expect(now.standing, PlusStanding.renewing);
    expect(now.standing.isInUse, isTrue);
    expect(now.isOffered, isFalse);
    expect(now.line, '쓰는 중 · 다음 결제 1월 8일');
    expect(now.note, '쓰는 중이에요 · 다음 결제 1월 8일');

    final late = _now(mine: _having(until: '2026-12-07T09:30:00Z'));
    expect(late.line, '쓰는 중');
    expect(late.note, '쓰는 중이에요');
    // It is paid for today.
    final today = _now(mine: _having(until: '2026-12-08T00:00:00Z'));
    expect(today.paysNext, '다음 결제 12월 8일');
  });

  test('says how long it lasts once it is ended', () {
    final now = _now(mine: _having(autoRenews: false));
    expect(now.standing, PlusStanding.ending);
    expect(now.line, '1월 8일까지 써요');
    expect(now.note, '해지했어요 · 1월 8일까지 써요');
    // The server goes on for a while where it could not ask the store.
    final over = _now(
      mine: _having(autoRenews: false, until: '2026-12-07T09:30:00Z'),
    );
    expect(over.line, '해지했어요');
    expect(over.note, '해지했어요');
  });

  test('a gift is good for the whole of its last day', () {
    MyPlus gift(String until) =>
        _having(store: PlusStore.gift, autoRenews: false, until: until);
    final now = _now(mine: gift('2027-04-01T00:00:00Z'));
    expect(now.standing, PlusStanding.given);
    expect(now.line, '듀잇이 드린 선물 · 3월 31일까지');
    expect(now.note, '듀잇이 드린 선물이에요 · 3월 31일까지');
    // Its last day.
    expect(_now(mine: gift('2026-12-09T00:00:00Z')).lasts, '12월 8일까지');
    // So far off that the date alone would be taken for a near one.
    expect(_now(mine: gift('2028-01-01T00:00:00Z')).lasts, '2027년 12월 31일까지');
  });

  test('tells whoever could not pay', () {
    final overdue = _now(mine: _having(status: PlusStatus.gracePeriod));
    expect(overdue.standing, PlusStanding.overdue);
    expect(overdue.standing.isInUse, isTrue);
    expect(overdue.line, '결제 수단을 확인해 주세요');
    expect(overdue.note, '결제가 되지 않았어요');

    final resting = _now(
      mine: _having(status: PlusStatus.onHold, isPlus: false, plan: _free),
    );
    expect(resting.standing, PlusStanding.resting);
    expect(resting.standing.isInUse, isFalse);
    expect(resting.isOffered, isFalse, reason: 'they have it already');
    expect(resting.line, '결제가 되지 않아 쉬고 있어요');
    expect(resting.plan, _plus);
  });

  test('can be had again once it is over', () {
    final now = _now(
      mine: _having(
        status: PlusStatus.ended,
        autoRenews: false,
        until: '2026-11-08T09:30:00Z',
        isPlus: false,
        plan: _free,
      ),
    );
    expect(now.standing, PlusStanding.without);
    expect(now.isOffered, isTrue);
    expect(now.note, '월 2,200원 · 언제든 해지해요');
  });

  test('one this version does not know the kind of is there all the same', () {
    final now = _now(mine: const MyPlus(isPlus: true, plan: _plus));
    expect(now.standing, PlusStanding.there);
    expect(now.standing.isInUse, isTrue);
    expect(now.line, '쓰는 중');
    expect(now.note, '쓰는 중이에요');
  });

  test('what was promised holds for whoever has it', () {
    const kept = PlusPlan(itemSlots: 100, dailyQuestions: 80);
    expect(_now(mine: _having(plan: kept)).plan, kept);
  });
}
