import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/leave_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What others are waiting to hear from me: whether to be friends, and whether
/// I can come on a day. Each goes as soon as it is answered.
class WaitingForMe extends StatelessWidget {
  const WaitingForMe({
    super.key,
    required this.requests,
    required this.invitations,
    required this.together,
  });

  final List<FriendRequest> requests;
  final List<Invitation> invitations;
  final Together together;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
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
  Widget build(BuildContext context) => _Card(
    face: FriendFace(name: request.name, id: request.id),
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
  Widget build(BuildContext context) => _Card(
    face: FriendFace(name: invitation.name, id: invitation.friendId),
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

/// Somebody, what they want, and the two answers to it.
class _Card extends StatelessWidget {
  const _Card({
    required this.face,
    required this.title,
    required this.lines,
    required this.no,
    required this.onNo,
    required this.yes,
    required this.onYes,
    this.trailing,
  });

  final FriendFace face;
  final String title;
  final List<String> lines;
  final Widget? trailing;
  final String no;
  final VoidCallback onNo;
  final String yes;
  final VoidCallback onYes;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DutyCardFrame(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              face,
              const SizedBox(width: 12),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppUtils.keepWords(title),
                        semanticsLabel: title,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.3,
                          height: 1.4,
                        ),
                      ),
                      for (final line in lines)
                        Text(
                          AppUtils.keepWords(line),
                          semanticsLabel: line,
                          style: TextStyle(
                            color: colors.secondaryText,
                            fontSize: 13.5,
                            height: 1.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          TwoAnswers(no: no, onNo: onNo, yes: yes, onYes: onYes),
        ],
      ),
    );
  }
}

/// No and yes, side by side where they fit.
class TwoAnswers extends StatelessWidget {
  const TwoAnswers({
    super.key,
    required this.no,
    required this.onNo,
    required this.yes,
    required this.onYes,
  });

  final String no;
  final VoidCallback onNo;
  final String yes;
  final VoidCallback onYes;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    ButtonStyle style(Color ink, Color ground) => TextButton.styleFrom(
      foregroundColor: ink,
      backgroundColor: ground,
      minimumSize: const Size.fromHeight(44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
    final buttons = [
      TextButton(
        onPressed: onNo,
        style: style(colors.text, colors.mutedSurface),
        child: Text(no),
      ),
      TextButton(
        onPressed: onYes,
        style: style(AppColors.white, AppColors.main),
        child: Text(yes),
      ),
    ];
    return stacksForText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: buttons.reversed.toList(),
          )
        : Row(
            spacing: 8,
            children: [for (final button in buttons) Expanded(child: button)],
          );
  }
}
