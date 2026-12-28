import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/invitation_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:flutter/material.dart';

/// The days I meet friends on, or asked them about, soonest first.
class MeetupsSection extends StatelessWidget {
  const MeetupsSection({super.key, required this.meetups, required this.today});

  final Meetups meetups;
  final DateTime today;

  /// Those worth a row: what I asked, and what I did not turn down. What still
  /// waits for my word is told elsewhere.
  static List<Invitation> _agreed(Meetups meetups) => [
    for (final invitation in meetups.invited)
      if (invitation.comes ?? invitation.isSettled) invitation,
  ];

  static bool hasAny(Meetups meetups) =>
      meetups.hosting.isNotEmpty || _agreed(meetups).isNotEmpty;

  /// What the friends asked have said so far.
  static String _answers(Meetup meetup) {
    int count(bool? answer) =>
        meetup.guests.where((guest) => guest.comes == answer).length;
    final (yes, no, open) = (count(true), count(false), count(null));
    return [
      if (yes > 0) '좋아요 $yes',
      if (no > 0) '어려워요 $no',
      if (open > 0 && !meetup.isSettled) '기다리는 답 $open',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final meetup in meetups.hosting)
        (
          day: meetup.day,
          title:
              '${FriendWords.names([
                for (final guest in meetup.guests)
                  if (!meetup.isSettled || guest.comes != false) guest.name,
                // Everybody may have said no.
                if (meetup.isSettled && meetup.guests.every((guest) => guest.comes == false))
                  for (final guest in meetup.guests) guest.name,
              ])}${meetup.isSettled ? '과 만나요' : '에게 물어봤어요'}',
          note: _answers(meetup),
          isSettled: meetup.isSettled,
          open: () => unawaited(MeetupSheet.show(context, meetup.day)),
        ),
      for (final invitation in _agreed(meetups))
        (
          day: invitation.day,
          title: invitation.isSettled
              ? '${invitation.name}님과 만나요'
              : '${invitation.name}님에게 좋다고 했어요',
          note: MeetupHours.spokenOf(invitation.freeFrom, invitation.freeUntil),
          isSettled: invitation.isSettled,
          open: () => unawaited(InvitationSheet.show(context, invitation.day)),
        ),
    ]..sort((a, b) => a.day.compareTo(b.day));
    return RecordSection(
      title: '약속',
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Divider(height: 1, thickness: 1, color: context.colors.border),
          _MeetupRow(
            day: row.day,
            today: today,
            title: row.title,
            note: row.note,
            isSettled: row.isSettled,
            onTap: row.open,
          ),
        ],
      ],
    );
  }
}

class _MeetupRow extends StatelessWidget {
  const _MeetupRow({
    required this.day,
    required this.today,
    required this.title,
    required this.note,
    required this.isSettled,
    required this.onTap,
  });

  final DateTime day;
  final DateTime today;
  final String title;
  final String note;
  final bool isSettled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final left = day.difference(today).inDays;
    final when = switch (left) {
      0 => '오늘',
      1 => '내일',
      _ => '$left일 뒤',
    };
    return Semantics(
      container: true,
      button: true,
      label: [
        DutyWords.dateWithWeekday(day),
        when,
        title,
        if (note.isNotEmpty) note,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: MediaQuery.textScalerOf(context).scale(46).clamp(46, 60),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: isSettled ? duty.okSurface : colors.mutedSurface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: StripDate(day, today: today, size: 17),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppUtils.keepWords(title),
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.2,
                        height: 1.4,
                      ),
                    ),
                    Text(
                      AppUtils.keepWords(
                        [when, if (note.isNotEmpty) note].join(' · '),
                      ),
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 13,
                        height: 1.45,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
