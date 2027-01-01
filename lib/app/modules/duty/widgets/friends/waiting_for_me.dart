import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/leave_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_request_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_request_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_requests_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What others are waiting to hear from me: whether I would call them when they
/// do not get up, whether they may come into my [ward], whether to be friends,
/// and whether I can come on a day. Each goes as soon as it is answered.
class WaitingForMe extends StatelessWidget {
  const WaitingForMe({
    super.key,
    required this.now,
    this.ward,
    this.wakes = const [],
    required this.requests,
    required this.invitations,
    required this.together,
  });

  /// What there is in the [book] to answer, with nothing to see without any.
  factory WaitingForMe.from(FriendBook book, {required DateTime now}) =>
      WaitingForMe(
        now: now,
        wakes: WakeHelp.current?.waitingAt(now.seoulInstant) ?? const [],
        requests: book.requests.received,
        invitations: book.meetups.unanswered,
        together: Together(
          now: now,
          roster: Get.find<DutyStore>().roster.value,
          rosters: book.rosters,
        ),
      );

  /// By the clock in Korea.
  final DateTime now;
  final Ward? ward;

  /// Those I am to call when they do not get up, and where.
  final List<(WakeRequest, WakeContact?)> wakes;
  final List<FriendRequest> requests;
  final List<Invitation> invitations;
  final Together together;

  @override
  Widget build(BuildContext context) => CardColumns(
    least: 360,
    children: [
      // Somebody may be late for work.
      for (final (request, contact) in wakes)
        WakeRequestCard(
          request,
          key: ValueKey(('wake', request.id)),
          contact: contact,
          now: now,
          onAccepted: () =>
              unawaited(WakeRequestsSheet.show(context, hasAccepted: true)),
        ),
      if (ward case final ward?)
        for (final request in ward.requests)
          WardRequestCard(ward, request, key: ValueKey(('ward', request.id))),
      for (final request in requests)
        _RequestCard(request, key: ValueKey(('request', request.id))),
      for (final invitation in invitations)
        _InvitationCard(
          invitation,
          together: together,
          key: ValueKey(('invitation', invitation.id)),
        ),
    ],
  );
}

class _RequestCard extends StatelessWidget {
  const _RequestCard(this.request, {super.key});

  final FriendRequest request;

  Future<void> _accept() async {
    final service = Get.find<FriendService>();
    final result = await service.acceptRequest(request);
    AppUtils.showSnackBar(switch (result) {
      RequestSuccess() => '${request.name}님과 친구가 됐어요',
      RequestFail(:final serverFail) =>
        serverFail?.message ?? '친구가 되지 못했어요. 잠시 뒤 다시 해 주세요',
    });
  }

  Future<void> _drop() async {
    final result = await Get.find<FriendService>().dropRequest(request);
    AppUtils.showSnackBar(
      result is RequestFail
          ? '거절하지 못했어요. 잠시 뒤 다시 해 주세요'
          : '거절했어요. ${request.name}님에게 알림은 가지 않아요',
    );
  }

  @override
  Widget build(BuildContext context) => AnswerCard(
    face: FriendFace(name: request.name),
    title: '${request.name}님이 친구가 되고 싶어 해요',
    lines: const ['받으면 근무와 쉬는 날이 서로 보여요'],
    trailing: IconButton(
      tooltip: '${request.name}님 차단이나 신고',
      onPressed: () => unawaited(LeaveFriendSheet.showFor(context, request)),
      icon: Icon(
        Icons.more_horiz_rounded,
        size: 22,
        color: context.colors.icon,
      ),
    ),
    no: '거절',
    onNo: () => unawaited(_drop()),
    yes: '친구 받기',
    onYes: () => unawaited(_accept()),
  );
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard(this.invitation, {super.key, required this.together});

  final Invitation invitation;
  final Together together;

  @override
  Widget build(BuildContext context) => AnswerCard(
    face: FriendFace(name: invitation.name),
    title: '${DutyWords.dateWithWeekday(invitation.day)}에 볼래요?',
    lines: InvitationWords.linesOf(invitation, together),
    no: '어려워요',
    onNo: () => unawaited(answerInvitation(context, invitation, comes: false)),
    yes: '좋아요',
    onYes: () => unawaited(answerInvitation(context, invitation, comes: true)),
  );
}

/// What to know of an invitation before answering it.
abstract final class InvitationWords {
  static List<String> linesOf(Invitation invitation, Together together) {
    final day = invitation.day;
    final mine = together.mine.typeOn(day);
    final common = together.on(day, [invitation.friendId]);
    final hours = MeetupHours.spokenOf(
      invitation.freeFrom,
      invitation.freeUntil,
    );
    return [
      '${invitation.name}님은 $hours 비어요',
      switch (mine) {
        null => '내 근무를 아직 모르는 날이에요',
        final mine => [
          '나는 ${mine.name}',
          switch (common.time) {
            final time? when time.isWholeDay => '종일 같이 쉬어요',
            final time? => '${FriendWords.free(time)} 같이 비어요',
            null when common.isKnown => '같이 비는 때가 없어요',
            null => null,
          },
        ].nonNulls.join(' · '),
      },
    ];
  }
}

/// Tells the one who asked, and offers to keep the day where the phone keeps
/// others.
Future<void> answerInvitation(
  BuildContext context,
  Invitation invitation, {
  required bool comes,
}) async {
  final navigator = Navigator.of(context);
  final result = await Get.find<FriendService>().answer(
    invitation,
    comes: comes,
  );
  if (result is RequestFail) {
    AppUtils.showSnackBar('답을 보내지 못했어요. 잠시 뒤 다시 해 주세요');
    return;
  }
  AppUtils.showSnackBar(
    '${invitation.name}님에게 알렸어요',
    duration: Duration(seconds: comes ? 5 : 2),
    mainButton: !comes
        ? null
        : SnackAction(
            label: '캘린더에 저장',
            onTap: () {
              if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
              if (navigator.mounted) {
                unawaited(saveInvitationToPhone(navigator.context, invitation));
              }
            },
          ),
  );
}
