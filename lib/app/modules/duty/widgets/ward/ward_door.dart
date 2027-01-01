import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_create_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_join_sheet.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// For somebody in no ward: what one is good for and the ways in, or how it
/// stands with the one they asked to be let into.
class WardDoor extends StatelessWidget {
  const WardDoor(this.application, {super.key});

  final WardApplication? application;

  Future<void> _drop() async {
    final result = await Get.find<FriendService>().ward.dropApplication();
    if (result is RequestFail) {
      AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
    }
  }

  @override
  Widget build(BuildContext context) => switch (application) {
    null => DutyCard(
      title: '우리 병동을 만들어 볼까요?',
      note:
          '근무표 사진 한 장이면 모두의 달력이 한 번에 채워져요. '
          '오늘 누가 일하는지, 언제 같이 쉬는지도 보여요.',
      child: _Buttons([
        DutyCardButton(
          icon: WardHead.icon,
          label: '병동 만들기',
          onTap: () => unawaited(WardCreateSheet.show(context)),
        ),
        DutyCardButton(
          icon: Icons.vpn_key_outlined,
          label: '초대 코드 넣기',
          onTap: () => unawaited(WardJoinSheet.show(context)),
        ),
      ]),
    ),
    final application when application.isDeclined => DutyCard(
      title: '${application.name}에 들어가지 못했어요',
      note: '병동 이름과 내 이름을 확인하고 다시 요청할 수 있어요.',
      child: _Buttons([
        DutyCardButton(
          icon: Icons.refresh_rounded,
          label: '다시 요청하기',
          onTap: () => unawaited(
            WardCreateSheet.show(
              context,
              hospital: application.hospital,
              name: application.name,
            ),
          ),
        ),
        DutyCardButton(
          icon: Icons.close_rounded,
          label: '지우기',
          onTap: () => unawaited(_drop()),
        ),
      ]),
    ),
    final application => DutyCard(
      title: '${application.name}에서 확인하고 있어요',
      note:
          '${application.hospital} · '
          '${application.ownerName ?? '병동을 맡은 분'}'
          '${application.ownerName == null ? '이' : '님이'} 확인하면 알려드려요.',
      child: _Buttons([
        DutyCardButton(
          icon: Icons.close_rounded,
          label: '요청 거두기',
          onTap: () => unawaited(_drop()),
        ),
      ]),
    ),
  };
}

class _Buttons extends StatelessWidget {
  const _Buttons(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: children);
}
