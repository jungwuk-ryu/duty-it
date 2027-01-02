import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Goes out of the ward, which whoever looks after it hands on first. They may
/// as well hand it on and stay.
class WardLeaveSheet extends StatefulWidget {
  const WardLeaveSheet(
    this.keeper, {
    super.key,
    this.stays = false,
    this.successorId,
  });

  /// Whether I am out of the ward [of], or of the one that is looked at.
  static Future<bool> show(BuildContext context, {WardKeeper? of}) async {
    final keeper = of ?? Get.find<FriendService>().ward;
    return await ConditionSheet.show<bool>(
          context,
          (_) => WardLeaveSheet(keeper),
        ) ??
        false;
  }

  /// Hands the ward [of] on without leaving it, to the member [to] unless
  /// somebody else is picked.
  static Future<void> handOver(
    BuildContext context, {
    WardKeeper? of,
    int? to,
  }) {
    final keeper = of ?? Get.find<FriendService>().ward;
    return ConditionSheet.show(
      context,
      (_) => WardLeaveSheet(keeper, stays: true, successorId: to),
    );
  }

  final WardKeeper keeper;
  final bool stays;
  final int? successorId;

  @override
  State<WardLeaveSheet> createState() => _WardLeaveSheetState();
}

class _WardLeaveSheetState extends State<WardLeaveSheet> {
  WardKeeper get _keeper => widget.keeper;
  final _search = TextEditingController();
  late int? _successorId = widget.successorId;
  bool _isBusy = false;

  /// So many can be looked over without searching.
  static const _few = 12;

  /// The last look at it: it is gone from the phone as soon as I am out.
  late Ward? _ward = _keeper.ward;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _apply(Ward ward, WardMember? successor) async {
    setState(() => _isBusy = true);
    final result = widget.stays
        ? await _keeper.handOver(successor!)
        : await _keeper.leave(successor: successor);
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess():
        Navigator.of(context).pop(true);
        AppUtils.showSnackBar(
          widget.stays
              ? '${successor!.name}님이 ${ward.name} 담당이 됐어요'
              : '${ward.name}에서 나왔어요',
        );
      case final RequestFail fail:
        AppUtils.showSnackBar(
          WardWords.problem(
            fail,
            widget.stays
                ? '넘기지 못했어요. 잠시 뒤 다시 해 주세요'
                : '나가지 못했어요. 잠시 뒤 다시 해 주세요',
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final ward = _ward = _keeper.ward ?? _ward;
    if (ward == null) {
      return const ConditionSheet(
        title: '이미 병동에서 나왔어요',
        children: [SizedBox(height: 12)],
      );
    }
    final stays = widget.stays;
    final others = ward.others.toList();
    final isLast = others.isEmpty;
    final handsOn = stays || ward.me.isOwner && !isLast;
    final successor = ward.member(_successorId);
    final query = _search.text.trim();
    final found = [
      if (handsOn)
        for (final member in others)
          if (HangulSearch.finds(query, member.name)) member,
    ];
    return ConditionSheet(
      title: stays ? '${ward.name} 담당을 넘길까요?' : '${ward.name}에서 나갈까요?',
      note: stays
          ? null
          : handsOn
          ? '나가기 전에 병동을 맡을 사람을 골라 주세요'
          : isLast
          ? '마지막 사람이 나가면 병동이 없어져요'
          : '다시 들어오려면 초대 코드 필요',
      isBusy: _isBusy,
      canApply: !handsOn || successor != null,
      applyLabel: !handsOn
          ? '나가기'
          : successor == null
          ? '맡을 사람을 골라 주세요'
          : stays
          ? '${successor.name}님에게 넘기기'
          : '${successor.name}님에게 맡기고 나가기',
      onApply: () => unawaited(_apply(ward, handsOn ? successor : null)),
      rowCount: found.length,
      rowBuilder: (context, index) {
        final member = found[index];
        return FriendRow(
          face: FriendFace(name: member.name),
          name: member.name,
          note: member.isUploader ? '근무표 담당' : null,
          isChecked: member.id == _successorId,
          onTap: () => setState(() => _successorId = member.id),
        );
      },
      children: [
        if (stays) ...const [
          _Consequence(Icons.check_rounded, '나는 병동에 그대로'),
          _Consequence(
            Icons.admin_panel_settings_outlined,
            '들어올 사람 확인과 내보내기, 병동 설정은 새 담당만',
          ),
          _Consequence(Icons.undo_rounded, '되찾기는 새 담당이 다시 넘겨줄 때만'),
        ] else ...[
          const _Consequence(Icons.check_rounded, '내 달력의 근무는 그대로'),
          _Consequence(
            Icons.visibility_off_outlined,
            isLast ? '올린 근무표도 함께 삭제' : '병동에서는 내 근무 삭제',
          ),
        ],
        if (handsOn) const RowsHeading('다음 담당') else const SizedBox(height: 8),
        if (handsOn && others.length > _few)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: HomeSearchBar(
              controller: _search,
              hintText: '이름, 초성으로 찾기',
              filled: true,
            ),
          ),
        if (handsOn && found.isEmpty)
          RecordNote(
            query.isEmpty ? '함께 보는 사람 없음' : '‘$query’님을 못 찾았어요',
            top: 12,
          ),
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
