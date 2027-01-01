import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/plus/plus.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/modules/plus/plus_now.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_measure.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_picture.dart';
import 'package:duty_it/app/modules/plus/widgets/sign_in_first.dart';
import 'package:duty_it/app/modules/settings/controllers/settings_view_controller.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// 듀잇 플러스: what it brings and what it costs, and once it is there, how
/// much of it is used and where to end it.
class PlusSheet extends StatefulWidget {
  const PlusSheet({super.key, this.goesOn = false});

  /// Gives back whether 듀잇 플러스 is there now for what waits for it. Where
  /// that is why somebody came, the sheet [goesOn] by itself as soon as it is.
  static Future<bool> show(BuildContext context, {bool goesOn = false}) async =>
      await ConditionSheet.show<bool>(
        context,
        (_) => PlusSheet(goesOn: goesOn),
      ) ??
      false;

  final bool goesOn;

  @override
  State<PlusSheet> createState() => _PlusSheetState();
}

class _PlusSheetState extends State<PlusSheet> {
  /// Apple's own, which hold for every app that brings none.
  static const _termsUrl =
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

  final _service = Get.find<PlusService>();
  final _purchases = PlusPurchases.current;
  late final Worker _follower;
  bool _isBuying = false;
  bool _isRestoring = false;

  /// What came of the last thing that was asked for.
  String? _told;

  bool get _isBusy => _isBuying || _isRestoring;

  bool get _isThere => _service.mine.value?.isPlus ?? false;

  @override
  void initState() {
    super.initState();
    _follower = ever(_service.mine, (_) {
      // What did not work out before is of no interest any more.
      if (_isThere && !_isBusy && mounted) setState(() => _told = null);
      _goOn();
    });
    // Not while the sheet is being built: others show the same.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_service.check());
      unawaited(_purchases?.look());
      unawaited(AssistantService.current?.refreshStatus());
    });
  }

  @override
  void dispose() {
    _follower.dispose();
    super.dispose();
  }

  void _goOn() {
    if (!widget.goesOn || !_isThere || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop(true);
    }
  }

  /// Whether there is an account to have it, if need be after signing in.
  Future<bool> _hasAccount() async {
    if (!_service.isSignedIn && !await SignInFirst.show(context)) return false;
    return mounted;
  }

  Future<void> _start() async {
    if (_isBusy || !await _hasAccount()) return;
    setState(() {
      _isBuying = true;
      _told = null;
    });
    // An account that has just come in may have it already.
    if (_service.mine.value == null) await _service.check();
    final end = _isThere
        ? PurchaseEnd.started
        : await _purchases?.buy() ?? PurchaseEnd.failed;
    if (!mounted) return;
    setState(() {
      _isBuying = false;
      _told = switch (end) {
        PurchaseEnd.notAllowed =>
          '이 폰은 앱 안에서 살 수 없게 되어 있어요. 스크린 타임의 ‘앱 내 구입’을 확인해 주세요',
        PurchaseEnd.failed ||
        PurchaseEnd.nothing => '앱스토어에서 결제하지 못했어요. 잠시 뒤에 다시 해 주세요',
        _ => null,
      };
    });
    if (end != PurchaseEnd.started) return;
    unawaited(HapticFeedback.mediumImpact());
    _goOn();
  }

  Future<void> _restore() async {
    if (_isBusy || !await _hasAccount()) return;
    setState(() {
      _isRestoring = true;
      _told = null;
    });
    final (end, words) =
        await _purchases?.restore() ?? (PurchaseEnd.failed, null);
    if (!mounted) return;
    setState(() {
      _isRestoring = false;
      _told = switch (end) {
        PurchaseEnd.started => '구독을 확인했어요. 그대로 쓰면 돼요',
        PurchaseEnd.nothing => '되찾을 구독이 없어요',
        PurchaseEnd.linked => words,
        PurchaseEnd.left => null,
        _ => '지금은 확인하지 못했어요. 잠시 뒤에 다시 해 주세요',
      };
    });
  }

  /// Asks the server once more about what was paid for.
  Future<void> _askAgain() async {
    if (_isBusy) return;
    setState(() => _isBuying = true);
    await _purchases?.handIn();
    if (mounted) setState(() => _isBuying = false);
  }

  Future<void> _manage(PlusStore store) async {
    if (store == _purchases?.store && await _purchases!.manage()) return;
    await WebPage.open(switch (store) {
      PlusStore.google => 'https://play.google.com/store/account/subscriptions',
      _ => 'https://apps.apple.com/account/subscriptions',
    });
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final now = PlusNow.current;
    if (now == null) {
      return const ConditionSheet(
        title: '듀잇 플러스',
        children: [RecordNote('지금은 듀잇 플러스를 시작할 수 없어요', top: 0)],
      );
    }
    final (box, button) = _next(now);
    return ConditionSheet(
      title: '듀잇 플러스',
      note: now.note,
      footer: button == null && _told == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [if (_told case final told?) _Told(told), ?button],
              ),
            ),
      children: [
        // Whoever something is wrong for came for that.
        ?box,
        _scene(now.today),
        const SizedBox(height: 8),
        _measures(now),
        const SizedBox(height: 16),
        if (now.isOffered) ..._facts,
        ..._smallPrint(now),
      ],
    );
  });

  Widget _scene(DateTime today) {
    final store = DutyStore.current;
    final roster = store != null && store.isNurse ? store.roster.value : null;
    final own = [
      ...?DecorBook.current?.decor.value.own.values.where(
        (item) => item.picture != null,
      ),
    ];
    return PlusPicture(
      says: _says(today, roster),
      days: [
        for (var i = 0; i < 5; i++)
          if (DutyRoster.dayAfter(today, i) case final day)
            (day, roster?.typeOn(day)),
      ],
      items: [
        ...own.reversed,
        // Such things people have around them, too.
        DecorItem.coffee,
        DecorItem.bag,
        DecorItem.cake,
      ].take(3).toList(),
    );
  }

  /// Something about the person that is sure to be right.
  static String _says(DateTime today, DutyRoster? roster) {
    if (roster != null) {
      final month = DutyMonthSummary.of(roster, today);
      if (month.knownDays == month.days) {
        final nights = month.countOfKind(DutyKind.night);
        return nights > 0
            ? '${today.month}월 나이트는 $nights번이에요'
            : '${today.month}월에 쉬는 날은 ${month.restDays}일이에요';
      }
    }
    if (HomeWidgetService.current case final service?) {
      final closing = service.schedule.value
          ?.closing(service.readNow().seoulInstant)
          .where((it) => it.$2.daysLeft < 7)
          .length;
      if (closing != null && closing > 0) {
        return '일주일 안에 마감하는 북마크가 $closing개예요';
      }
    }
    return '궁금한 건 저한테 물어보세요';
  }

  Widget _measures(PlusNow now) {
    final isUse = now.standing.isInUse;
    final PlusPlan(:itemSlots, :dailyQuestions) = now.plan;
    final free = now.plans.free;
    final made = DecorBook.current?.decor.value.own.length ?? 0;
    // How often it was asked today is not always known.
    final asked = isUse
        ? AssistantService.current?.status.value?.quota?.used
        : null;
    final cards = [
      PlusMeasure(
        mark: ItemPicture(
          DecorItem.coffee,
          pose: ItemPose.day,
          unit: 18 / DecorItem.coffee.shape(ItemPose.day).height,
        ),
        label: '내 스티커',
        number: isUse ? '$made' : '$itemSlots',
        unit: isUse ? ' / $itemSlots칸' : '칸',
        count: itemSlots,
        first: isUse ? made : free.itemSlots,
        isUse: isUse,
        note: isUse
            ? made < itemSlots
                  ? '${itemSlots - made}칸 남았어요'
                  : '다 찼어요'
            // Whoever has none yet may not know what they are.
            : '${made == 0 ? '사진으로 만들어요. ' : ''}무료는 ${free.itemSlots}칸',
        spoken: isUse
            ? '내 스티커 $itemSlots칸 중 $made칸 썼어요'
            : '내 스티커 $itemSlots칸, 무료는 ${free.itemSlots}칸',
      ),
      PlusMeasure(
        mark: const AssistantFace(size: 16, motion: FaceMotion.still),
        label: asked == null ? 'AI 콩이' : '오늘 AI 콩이',
        number: asked == null ? '하루 $dailyQuestions' : '$asked',
        unit: asked == null ? '번' : ' / $dailyQuestions번',
        count: dailyQuestions,
        first: asked ?? (isUse ? 0 : free.dailyQuestions),
        isUse: asked != null,
        note: isUse ? '매일 다시 채워져요' : '무료는 하루 ${free.dailyQuestions}번',
        spoken: asked != null
            ? '오늘 AI 콩이에게 $dailyQuestions번 중 $asked번 물었어요'
            : isUse
            ? 'AI 콩이 하루 $dailyQuestions번'
            : 'AI 콩이 하루 $dailyQuestions번, 무료는 하루 ${free.dailyQuestions}번',
      ),
    ];
    return stacksForText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: cards,
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [for (final card in cards) Expanded(child: card)],
            ),
          );
  }

  /// What there is to know at the moment, and what to do about it.
  (Widget?, Widget?) _next(PlusNow now) {
    Widget main(String label, VoidCallback onTap) => AppNormalButton(
      text: label,
      loading: _isBuying,
      enabled: !_isRestoring,
      onTap: onTap,
    );
    final store = now.subscription?.store;
    Widget? manage(String label, {bool isMain = false}) => switch (store) {
      null || PlusStore.gift => null,
      // It is ended where it was bought, which is on another phone.
      PlusStore.apple when now.store != PlusStore.apple => null,
      final store when isMain => main(label, () => unawaited(_manage(store))),
      final store => WideButton(
        label: label,
        onTap: () => unawaited(_manage(store)),
      ),
    };
    final where = store?.label ?? '스토어';
    return switch (now.standing) {
      PlusStanding.without => switch (now.hold) {
        PurchaseEnd.unconfirmed => (
          const _News(
            icon: Icons.hourglass_top_rounded,
            title: '결제는 됐어요',
            text: '확인되면 바로 쓸 수 있어요. 앱을 닫아도 계속 확인해요',
          ),
          main('다시 확인하기', () => unawaited(_askAgain())),
        ),
        PurchaseEnd.linked => (
          const _News(
            icon: Icons.switch_account_outlined,
            title: '다른 듀잇 계정에서 쓰고 있어요',
            text: '옮기면 이 계정에서 쓰고, 그 계정에서는 끝나요',
          ),
          main('이 계정으로 옮기기', () => unawaited(_restore())),
        ),
        final hold => (
          hold == PurchaseEnd.waiting
              ? const _News(
                  icon: Icons.family_restroom_rounded,
                  title: '허락을 기다리고 있어요',
                  text: '가족이 허락하면 바로 시작돼요. 앱을 닫아도 괜찮아요',
                )
              : null,
          now.price == null ? null : main(now.start, () => unawaited(_start())),
        ),
      },
      PlusStanding.overdue => (
        _News(
          icon: Icons.credit_card_off_outlined,
          title: '아직은 그대로 쓸 수 있어요',
          text: '$where에서 결제 수단을 확인해 주세요',
        ),
        manage('결제 수단 확인하기', isMain: true),
      ),
      PlusStanding.resting => (
        _News(
          icon: Icons.pause_circle_outline_rounded,
          title: '결제 수단을 고치면 이어져요',
          text: '$where에서 확인해 주세요. 만든 스티커는 그대로 있어요',
        ),
        manage('결제 수단 확인하기', isMain: true),
      ),
      PlusStanding.renewing ||
      PlusStanding.ending => (null, manage('구독 관리 열기')),
      PlusStanding.given || PlusStanding.there => (null, null),
    };
  }

  List<Widget> get _facts {
    // A build without alarms does not speak of them.
    final alarm = WakeKeeper.current == null ? '' : '알람, ';
    final others = switch (DutyStore.current?.settings.value.role) {
      DutyRole.nurse => '근무표, $alarm병동과 친구, 기록, 일지, 꾸미기와 기기 사이 동기화까지',
      DutyRole.student => '행사와 채용, 북마크, 캘린더, 실습 일지, 꾸미기와 기기 사이 동기화까지',
      _ => '행사와 채용, 북마크, 캘린더, 꾸미기와 기기 사이 동기화까지',
    };
    return [
      MarkedLine(
        mark: const IconTile(Icons.favorite_outline_rounded),
        title: '나머지는 모두 무료예요',
        text: others,
      ),
      const SizedBox(height: 12),
      const MarkedLine(
        mark: IconTile(Icons.inventory_2_outlined),
        title: '해지해도 만든 스티커는 그대로예요',
        text: '새로 만들 때만 칸을 비워요',
      ),
    ];
  }

  List<Widget> _smallPrint(PlusNow now) => [
    if (now.isOffered || now.standing == PlusStanding.renewing)
      RecordNote(
        '한 달마다 자동으로 결제돼요. 다음 결제일 하루 전까지 '
        '${(now.subscription?.store ?? now.store)?.label ?? '스토어'}의 구독 관리에서 '
        '해지하면 더는 결제되지 않아요. 값을 올릴 땐 30일 전에 알리고 다시 동의를 받아요. '
        '하루 ${now.plan.dailyQuestions}번을 줄일 때도 30일 전에 알려요.',
        top: now.isOffered ? 14 : 0,
      ),
    Wrap(
      children: [
        _Link('이용약관', onTap: () => unawaited(WebPage.open(_termsUrl))),
        _Link(
          '개인정보 처리방침',
          onTap: () =>
              unawaited(WebPage.open(SettingsViewController.privacyPolicyUrl)),
        ),
        if (now.standing == PlusStanding.without && now.store != null)
          _Link(
            _isRestoring ? '확인하고 있어요' : '구독 복원',
            onTap: () => unawaited(_restore()),
          ),
      ],
    ),
  ];
}

/// What stands between somebody and 듀잇 플러스 just now.
class _News extends StatelessWidget {
  const _News({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.accentSurface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: MarkedLine(
        mark: Icon(icon, size: 26, color: context.colors.accent),
        title: title,
        text: text,
      ),
    ),
  );
}

class _Told extends StatelessWidget {
  const _Told(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      AppUtils.keepWords(text),
      semanticsLabel: text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: context.colors.secondaryText,
        fontSize: 14,
        fontWeight: FontWeight.w500,
        height: 1.5,
      ),
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link(this.label, {required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: context.colors.muted,
      padding: const EdgeInsets.only(right: 16),
      minimumSize: const Size(44, 44),
      alignment: Alignment.centerLeft,
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        decoration: TextDecoration.underline,
      ),
    ),
  );
}
