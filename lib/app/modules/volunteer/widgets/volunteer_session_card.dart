import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/volunteer_program_detail.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:flutter/material.dart';

/// One session of a program: when it runs, where, how many it takes, and
/// the portal's page to apply on.
class VolunteerSessionCard extends StatelessWidget {
  const VolunteerSessionCard({
    super.key,
    required this.session,
    required this.programTitle,
    required this.onOpen,
  });

  final VolunteerSession session;

  /// The program's own title, left out when the session repeats it.
  final String programTitle;

  /// Opens the session's posting. Null when it has no page to open.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final status = VolunteerText.recruitment(
      session.status,
      start: session.recruitStartDate,
      end: session.recruitEndDate,
    );
    final counting = VolunteerText.isCountingDown(status);
    final when =
        VolunteerText.period(
          session.activityStartDate,
          session.activityEndDate,
        ) ??
        session.scheduleText ??
        '일정은 공고에서 확인해 주세요';
    final rhythm = [
      if (session.scheduleText != when)
        session.scheduleText ?? VolunteerText.days(session.weekdays),
      VolunteerText.timeRange(
        session.activityStartTime,
        session.activityEndTime,
      ),
    ].nonNulls.join(' · ');
    final facts = [
      if (rhythm.isNotEmpty) (Icons.schedule_outlined, rhythm),
      if (session.place case final place?) (Icons.place_outlined, place),
      if (VolunteerText.headcount(session.recruitCount, session.appliedCount)
          case final headcount?)
        (Icons.groups_outlined, headcount),
    ];
    final title = session.title;
    final showsTitle = title.isNotEmpty && title != programTitle;
    final closed = session.isClosed;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (status.isNotEmpty)
                Text(
                  status,
                  style: TextStyle(
                    color: counting ? colors.accent : colors.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              const Spacer(),
              if (session.source case final source?)
                Text(
                  source.shortName,
                  style: TextStyle(color: colors.muted, fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            when,
            style: TextStyle(
              color: closed ? colors.secondaryText : colors.text,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          if (showsTitle) ...[
            const SizedBox(height: 2),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
          for (final (icon, text) in facts) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(icon, size: 15, color: colors.muted),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (onOpen != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: closed || session.status == VolunteerStatus.upcoming
                  ? OutlinedButton(
                      onPressed: onOpen,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.text,
                        side: BorderSide(color: colors.border),
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('공고 보기'),
                    )
                  : FilledButton(
                      onPressed: onOpen,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.main,
                        foregroundColor: AppColors.white,
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        '신청하기',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
