import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:flutter/material.dart';

/// Somebody who would like to come into the ward I look after.
class WardRequestCard extends StatelessWidget {
  const WardRequestCard(this.keeper, this.request, {super.key});

  final WardKeeper keeper;
  final WardJoinRequest request;

  Future<void> _accept() async {
    final name = keeper.ward!.name;
    final result = await keeper.accept(request);
    AppUtils.showSnackBar(switch (result) {
      RequestSuccess() => '${request.name}님이 $name에 들어왔어요',
      final RequestFail fail => WardWords.problem(
        fail,
        '들어오게 하지 못했어요. 잠시 뒤 다시 해 주세요',
      ),
    });
  }

  Future<void> _decline() async {
    final result = await keeper.decline(request);
    AppUtils.showSnackBar(
      result is RequestFail
          ? '거절하지 못했어요. 잠시 뒤 다시 해 주세요'
          : '거절했어요. ${request.name}님에게 알림은 가지 않아요',
    );
  }

  @override
  Widget build(BuildContext context) => AnswerCard(
    face: FriendFace(name: request.name),
    title: '${request.name}님이 ${keeper.ward!.name}에 들어오고 싶어 해요',
    lines: [
      // Without a roster nobody is in it, which says nothing of them.
      if (keeper.ward!.months.isNotEmpty)
        request.isInRoster ? '근무표에 있는 이름' : '근무표에 없는 이름',
      if (!request.isInvited) '초대 없이 찾아온 사람',
    ],
    no: '거절',
    onNo: () => unawaited(_decline()),
    yes: '들어오게 하기',
    onYes: () => unawaited(_accept()),
  );
}
