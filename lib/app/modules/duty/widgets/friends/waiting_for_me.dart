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
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/answer_many_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/face_stack.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/leave_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_request_card.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_request_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_requests_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What others are waiting to hear from me: whether I would call them when they
/// do not get up, whether they may come into one of my [wards], to be friends,
/// and whether I can come on a day. Each goes as soon as it is answered.
class WaitingForMe extends StatelessWidget {
  const WaitingForMe({
    super.key,
    required this.now,
    this.wards = const [],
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
  final List<WardKeeper> wards;

  /// Those I am to call when they do not get up, and where.
  final List<(WakeRequest, WakeContact?)> wakes;
  final List<FriendRequest> requests;
  final List<Invitation> invitations;
  final Together together;

  /// So many of a kind have a card each. More would leave no room for what
  /// the tab is for.
  static const _most = 2;

  @override
  Widget build(BuildContext context) {
    // One more fits in the place of the button that would show it.
    final shown = invitations.length <= _most + 1 ? invitations.length : _most;
    return CardColumns(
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
        for (final keeper in wards)
          if (keeper.ward case Ward(:final name, requests: final asking))
            if (asking.length > _most)
              _ManyCard(
                key: ValueKey(('ward requests', keeper.id)),
                title: '$name 참여 요청',
                names: [for (final request in asking) request.name],
                onTap: () =>
                    unawaited(AnswerManySheet.showWard(context, keeper)),
              )
            else
              for (final request in asking)
                WardRequestCard(
                  keeper,
                  request,
                  key: ValueKey(('ward', request.id)),
                ),
        if (requests.length > _most)
          _ManyCard(
            key: const ValueKey('requests'),
            title: '친구 요청',
            names: [for (final request in requests) request.name],
            onTap: () => unawaited(AnswerManySheet.showFriends(context)),
          )
        else
          for (final request in requests)
            _RequestCard(request, key: ValueKey(('request', request.id))),
        // Each is about a day of its own, and is read by itself.
        for (final invitation in invitations.take(shown))
          _invitation(invitation),
        if (shown < invitations.length)
          _MoreInvitations(
            count: invitations.length - shown,
            builder: (_) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: invitations.skip(shown).map(_invitation).toList(),
            ),
          ),
      ],
    );
  }

  Widget _invitation(Invitation invitation) => _InvitationCard(
    invitation,
    together: together,
    key: ValueKey(('invitation', invitation.id)),
  );
}

/// Several who asked for the same, in the place of one.
class _ManyCard extends StatelessWidget {
  const _ManyCard({
    super.key,
    required this.title,
    required this.names,
    required this.onTap,
  });

  final String title;
  final List<String> names;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final who = FriendWords.names(names);
    return DutyCardFrame(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: EdgeInsets.zero,
      child: Semantics(
        container: true,
        button: true,
        label: '$title ${names.length}명, $who',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              children: [
                FaceStack(
                  faces: [
                    for (final name in names.take(FaceStack.most))
                      FriendFace(name: name, size: FaceStack.size),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: AppUtils.keepWords('$title '),
                          children: [
                            TextSpan(
                              text: '${names.length}',
                              style: TextStyle(color: colors.accent),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.3,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        AppUtils.keepWords(who),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SettingsChevron(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The days that do not fit yet, once they are asked for.
class _MoreInvitations extends StatefulWidget {
  const _MoreInvitations({required this.count, required this.builder});

  final int count;
  final WidgetBuilder builder;

  @override
  State<_MoreInvitations> createState() => _MoreInvitationsState();
}

class _MoreInvitationsState extends State<_MoreInvitations> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) => _isOpen
      ? widget.builder(context)
      : Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: WideButton(
            label: '받은 약속 ${widget.count}개 더 보기',
            onTap: () => setState(() => _isOpen = true),
          ),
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
    lines: const ['서로 근무와 쉬는 날 공개'],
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
        null => '내 근무 미입력',
        final mine => [
          '나는 ${mine.name}',
          switch (common.time) {
            final time? when time.isWholeDay => '종일 같이 쉼',
            final time? => '${FriendWords.free(time)} 같이 비는 시간',
            null when common.isKnown => '같이 비는 때 없음',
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
