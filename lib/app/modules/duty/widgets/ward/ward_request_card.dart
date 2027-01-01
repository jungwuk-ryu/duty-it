import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Somebody who would like to come into the ward I look after.
class WardRequestCard extends StatelessWidget {
  const WardRequestCard(this.ward, this.request, {super.key});

  final Ward ward;
  final WardJoinRequest request;

  Future<void> _accept() async {
    final result = await Get.find<FriendService>().ward.accept(request);
    AppUtils.showSnackBar(switch (result) {
      RequestSuccess() => '${request.name}님이 ${ward.name}에 들어왔어요',
      final RequestFail fail => WardWords.problem(
        fail,
        '들어오게 하지 못했어요. 잠시 뒤 다시 해 주세요',
      ),
    });
  }

  Future<void> _decline() async {
    final result = await Get.find<FriendService>().ward.decline(request);
    AppUtils.showSnackBar(
      result is RequestFail
          ? '거절하지 못했어요. 잠시 뒤 다시 해 주세요'
          : '거절했어요. ${request.name}님에게 알림은 가지 않아요',
    );
  }

  @override
  Widget build(BuildContext context) => AnswerCard(
    face: FriendFace(name: request.name),
    title: '${request.name}님이 ${ward.name}에 들어오고 싶어 해요',
    lines: [
      // Without a roster nobody is in it, which says nothing of them.
      if (ward.months.isNotEmpty)
        request.isInRoster ? '근무표에 있는 이름이에요' : '근무표에 없는 이름이에요',
      if (!request.isInvited) '초대 없이 병동 이름으로 찾아왔어요',
    ],
    no: '거절',
    onNo: () => unawaited(_decline()),
    yes: '들어오게 하기',
    onYes: () => unawaited(_accept()),
  );
}
