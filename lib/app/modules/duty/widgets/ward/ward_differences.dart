import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Tells that the roster of the ward says something else than my calendar on
/// [days].
class WardDifferencesCard extends StatelessWidget {
  const WardDifferencesCard(this.days, {super.key});

  final List<DateTime> days;

  @override
  Widget build(BuildContext context) => DutyCard(
    title: '근무표와 다른 날 ${days.length}일',
    note: '${DutyWords.datesList(days)} · 내 달력 그대로',
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: DutyCardButton(
        icon: Icons.compare_arrows_rounded,
        label: '견줘 보기',
        onTap: () => unawaited(WardDifferencesSheet.show(context, days)),
      ),
    ),
  );
}

/// The days on which the two differ, one under the other, to take over what
/// the roster says or to leave them alone.
class WardDifferencesSheet extends StatefulWidget {
  const WardDifferencesSheet(this.keeper, {super.key, required this.days});

  /// To the roster of the ward that is looked at.
  static Future<void> show(BuildContext context, List<DateTime> days) {
    final keeper = Get.find<FriendService>().ward;
    return ConditionSheet.show(
      context,
      (_) => WardDifferencesSheet(keeper, days: days),
    );
  }

  final WardKeeper keeper;
  final List<DateTime> days;

  @override
  State<WardDifferencesSheet> createState() => _WardDifferencesSheetState();
}

class _WardDifferencesSheetState extends State<WardDifferencesSheet> {
  WardKeeper get _keeper => widget.keeper;
  final _store = Get.find<DutyStore>();
  late final _picked = {...widget.days};

  void _follow(List<DateTime> days) {
    Navigator.of(context).pop();
    final before = _keeper.follow(days);
    // What was looked at and not picked is meant to stay.
    _keeper.keepOwn(widget.days);
    HapticFeedback.mediumImpact();
    AppUtils.showSnackBar(
      '${days.length}일을 근무표대로 바꿨어요',
      duration: const Duration(seconds: 6),
      mainButton: SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          _store.setDuties(before);
        },
      ),
    );
  }

  void _keep() {
    Navigator.of(context).pop();
    _keeper.keepOwn(widget.days);
    AppUtils.showSnackBar('내 달력 그대로 둘게요');
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final roster = _store.roster.value;
    final differences = _keeper.differencesOn(widget.days);
    final picked = [
      for (final day in differences.keys)
        if (_picked.contains(day)) day,
    ];
    return ConditionSheet(
      title: '근무표와 다른 날',
      note: '왼쪽은 내 달력, 오른쪽은 병동 근무표',
      canApply: picked.isNotEmpty,
      applyLabel: picked.isEmpty
          ? '바꿀 날을 골라 주세요'
          : '${picked.length}일 근무표대로 바꾸기',
      onApply: () => _follow(picked),
      footer: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DutyCardButton(
          icon: Icons.push_pin_outlined,
          label: '내 달력 그대로 두기',
          onTap: _keep,
        ),
      ),
      children: [
        for (final MapEntry(key: day, value: typeId) in differences.entries)
          _Difference(
            day: day,
            mine: roster.typeOn(day),
            theirs: roster.types[typeId] ?? DutyType.unknown(typeId),
            isPicked: _picked.contains(day),
            onTap: () => setState(
              () => _picked.contains(day)
                  ? _picked.remove(day)
                  : _picked.add(day),
            ),
          ),
      ],
    );
  });
}

/// A day with my duty and the one the roster has for me.
class _Difference extends StatelessWidget {
  const _Difference({
    required this.day,
    required this.mine,
    required this.theirs,
    required this.isPicked,
    required this.onTap,
  });

  final DateTime day;
  final DutyType? mine;
  final DutyType theirs;
  final bool isPicked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final mine = this.mine?.name ?? '비어 있음';
    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    return Semantics(
      container: true,
      checked: isPicked,
      enabled: true,
      label:
          '${DutyWords.dateWithWeekday(day)}, 내 달력 $mine, '
          '근무표 ${theirs.name}',
      hint: '근무표대로 바꿀지 고르기',
      excludeSemantics: true,
      onTap: tap,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      DutyWords.dateWithWeekday(day),
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.2,
                        height: 1.4,
                      ),
                    ),
                    Text(
                      '$mine → ${theirs.name}',
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              DutyTile(this.mine, size: 34),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: colors.muted,
                ),
              ),
              DutyTile(theirs, size: 34),
              const SizedBox(width: 14),
              RowCheck(isChecked: isPicked),
            ],
          ),
        ),
      ),
    );
  }
}
