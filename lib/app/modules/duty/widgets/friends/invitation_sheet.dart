import 'dart:async';

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What friends asked me about a day, or put down with me. An answer can be
/// changed until the day is over.
class InvitationSheet extends StatelessWidget {
  const InvitationSheet({super.key, required this.day});

  static Future<void> show(BuildContext context, DateTime day) =>
      ConditionSheet.show(context, (_) => InvitationSheet(day: day));

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final service = Get.find<FriendService>();
    final store = Get.find<DutyStore>();
    return DutyClock(
      builder: (context, now) => Obx(() {
        final book = service.book.value;
        final invitations = [
          for (final invitation in book.meetups.invited)
            if (invitation.day == day) invitation,
        ];
        final together = Together(
          now: now,
          roster: store.roster.value,
          rosters: book.rosters,
        );
        return ConditionSheet(
          title: '${DutyWords.dateWithWeekday(day)} 약속',
          children: [
            if (invitations.isEmpty)
              const RecordNote('취소됐거나 이미 지난 약속이에요', top: 0),
            for (final (index, invitation) in invitations.indexed) ...[
              if (index > 0) const RecordDivider(space: 16),
              _Asked(invitation, together: together),
            ],
            const SizedBox(height: 12),
          ],
        );
      }),
    );
  }
}

class _Asked extends StatelessWidget {
  const _Asked(this.invitation, {required this.together});

  final Invitation invitation;
  final Together together;

  @override
  Widget build(BuildContext context) {
    void answer({required bool comes}) =>
        unawaited(answerInvitation(context, invitation, comes: comes));
    final comes = invitation.comes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            FriendFace(
              name: invitation.name,
              id: invitation.friendId,
              size: 44,
            ),
            Expanded(
              child: MergeSemantics(
                child: RecordHeadline(
                  invitation.isSettled
                      ? '${invitation.name}님과 만나는 날이에요'
                      : '${invitation.name}님이 볼지 물어봤어요',
                  note: InvitationWords.linesOf(
                    invitation,
                    together,
                  ).join('\n'),
                ),
              ),
            ),
          ],
        ),
        if (comes == null)
          TwoButtons(
            quiet: '어려워요',
            onQuiet: () => answer(comes: false),
            main: '좋아요',
            onMain: () => answer(comes: true),
          )
        else
          AppSegmentedControl<bool>(
            segments: const [
              AppSegment(value: false, label: '어려워요'),
              AppSegment(value: true, label: '좋아요'),
            ],
            selected: comes,
            onSelected: (next) {
              if (next != comes) answer(comes: next);
            },
          ),
        if (comes ?? invitation.isSettled)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: DutyCardButton(
              icon: Icons.edit_calendar_rounded,
              label: '캘린더에 저장',
              onTap: () =>
                  unawaited(saveInvitationToPhone(context, invitation)),
            ),
          ),
      ],
    );
  }
}
