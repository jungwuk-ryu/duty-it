import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Goes out of the ward. Whoever looks after it hands it on first.
class WardLeaveSheet extends StatefulWidget {
  const WardLeaveSheet({super.key});

  /// Whether I am out.
  static Future<bool> show(BuildContext context) async =>
      await ConditionSheet.show<bool>(context, (_) => const WardLeaveSheet()) ??
      false;

  @override
  State<WardLeaveSheet> createState() => _WardLeaveSheetState();
}

class _WardLeaveSheetState extends State<WardLeaveSheet> {
  final _keeper = Get.find<FriendService>().ward;
  int? _successorId;
  bool _isBusy = false;

  Future<void> _leave(Ward ward, WardMember? successor) async {
    setState(() => _isBusy = true);
    final result = await _keeper.leave(successor: successor);
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess():
        Navigator.of(context).pop(true);
        AppUtils.showSnackBar('${ward.name}에서 나왔어요');
      case final RequestFail fail:
        AppUtils.showSnackBar(
          WardWords.problem(fail, '나가지 못했어요. 잠시 뒤 다시 해 주세요'),
        );
    }
  }

  /// The last look at it: it is gone from the phone as soon as I am out.
  late Ward? _ward = _keeper.ward;

  @override
  Widget build(BuildContext context) => Obx(() {
    final ward = _ward = _keeper.ward ?? _ward;
    if (ward == null) {
      return const ConditionSheet(
        title: '이미 병동에서 나왔어요',
        children: [SizedBox(height: 12)],
      );
    }
    final others = ward.others.toList();
    final isLast = others.isEmpty;
    final handsOn = ward.me.isOwner && !isLast;
    final successor = ward.member(_successorId);
    return ConditionSheet(
      title: '${ward.name}에서 나갈까요?',
      note: handsOn
          ? '나가기 전에 병동을 맡을 사람을 골라 주세요'
          : isLast
          ? '마지막 사람이 나가면 병동이 없어져요'
          : '다시 들어오려면 초대 코드가 필요해요',
      isBusy: _isBusy,
      canApply: !handsOn || successor != null,
      applyLabel: !handsOn
          ? '나가기'
          : successor == null
          ? '맡을 사람을 골라 주세요'
          : '${successor.name}님에게 맡기고 나가기',
      onApply: () => unawaited(_leave(ward, handsOn ? successor : null)),
      rowCount: handsOn ? others.length : 0,
      rowBuilder: (context, index) {
        final member = others[index];
        return FriendRow(
          face: FriendFace(name: member.name),
          name: member.name,
          note: member.isUploader ? '근무표를 올려 주는 사람이에요' : null,
          isChecked: member.id == _successorId,
          onTap: () => setState(() => _successorId = member.id),
        );
      },
      children: [
        _Consequence(Icons.check_rounded, '내 달력의 근무는 그대로 남아요'),
        _Consequence(
          Icons.visibility_off_outlined,
          isLast ? '올린 근무표도 함께 지워져요' : '병동에서는 내 근무가 바로 사라져요',
        ),
        if (handsOn)
          const RowsHeading('누가 맡을까요')
        else
          const SizedBox(height: 8),
      ],
    );
  });
}

/// One thing that comes of it.
class _Consequence extends StatelessWidget {
  const _Consequence(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Icon(icon, size: 18, color: context.colors.icon),
        ),
        const SizedBox(width: 10),
        Expanded(child: RecordNote(text, top: 6)),
      ],
    ),
  );
}
