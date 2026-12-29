import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/notifications/controllers/notifications_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/notifications/models/notification_summary.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/app/widgets/event_poster_image.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';

/// One alarm: the poster of its event, what happened and why, and where the
/// event or posting stands now, tagged in the calendar's colors when it is
/// close or under way. An alarm that came since the last visit is washed in
/// the brand color, with a dot on its poster and a bolder title. Swiping it
/// away deletes it.
class NotificationItem extends StatelessWidget {
  const NotificationItem(this.noti, {super.key, required this.summary});

  final AppNotification noti;
  final NotificationSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final unread = !noti.isRead;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final wash = unread
        ? colors.accent.withValues(alpha: dark ? .12 : .05)
        : Colors.transparent;
    return Dismissible(
      key: ValueKey(noti.id),
      direction: DismissDirection.endToStart,
      background: const _DeleteBackground(),
      confirmDismiss: (_) => _delete(),
      child: Semantics(
        button: true,
        label: [
          if (unread) '읽지 않음',
          summary.headline,
          summary.title,
          ?summary.status?.text,
          for (final fact in summary.details) fact.text,
          if (summary.time.isNotEmpty) summary.time,
        ].join(', '),
        onTap: _open,
        customSemanticsActions: {
          const CustomSemanticsAction(label: '삭제'): () => unawaited(_delete()),
        },
        excludeSemantics: true,
        // The wash is a Material, so a press shows on it.
        child: Material(
          color: wash,
          child: InkWell(
            onTap: _open,
            splashFactory: NoSplash.splashFactory,
            highlightColor: colors.text.withValues(alpha: .05),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Thumbnail(noti, ring: Color.alphaBlend(wash, colors.canvas)),
                  const SizedBox(width: 14),
                  Expanded(child: _Text(summary, unread: unread)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _delete() =>
      Get.find<NotificationsViewController>().deleteNotification(noti.id);

  /// Opens what the alarm is about, as tapping its push does: an event is
  /// loaded afresh, since an alarm does not carry the user's bookmark of it.
  void _open() {
    if (AppLink.of(noti.link, type: noti.type) case final link?) {
      AppLinkService.ensureRegistered().open(link);
      return;
    }
    final event = noti.event;
    if (event != null) {
      unawaited(EventDeepLinkService.ensureRegistered().openEvent(event.id));
      return;
    }
    final job = noti.jobPosting;
    if (job != null) {
      Get.toNamed(Routes.JOB_DETAIL, arguments: {'jobRx': job.obs});
      return;
    }
    // Its page loads the program afresh, the user's bookmark of it included.
    final program = noti.volunteerProgram;
    if (program != null) {
      Get.toNamed(
        Routes.VOLUNTEER_DETAIL,
        arguments: {'program': program},
        preventDuplicates: false,
      );
    }
  }
}

/// What the alarm is about, at a glance: the event's own poster, as the event
/// lists show it, or the jobs tab's icon for a posting. A volunteer program
/// shows its poster when it has one. A dot marks it unread.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail(this.noti, {required this.ring});

  static const _size = 52.0;
  static const _radius = 13.0;

  final AppNotification noti;

  /// The row's color, around the unread dot.
  final Color ring;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final event = noti.event;
    final program = event == null ? noti.volunteerProgram : null;
    // An event always has its poster, or the poster's placeholder.
    final poster = event?.thumbnail ?? program?.thumbnail;
    final icon = switch (NotificationKind.of(noti)) {
      NotificationKind.friendRequest ||
      NotificationKind.friendAdded => Icons.group_outlined,
      NotificationKind.meetup => Icons.event_available_outlined,
      NotificationKind.ward ||
      NotificationKind.wardRequest => Icons.local_hospital_outlined,
      NotificationKind.wardRoster => Icons.calendar_month_outlined,
      NotificationKind.documentResult ||
      NotificationKind.interview ||
      NotificationKind.finalResult ||
      NotificationKind.applicationChanged => Icons.event_note_outlined,
      NotificationKind.wakeOthers => Icons.call_outlined,
      NotificationKind.wakeHelper ||
      NotificationKind.wakeAlarm => Icons.alarm_rounded,
      _ when program != null => Icons.volunteer_activism_outlined,
      _ => null,
    };
    return SizedBox.square(
      dimension: _size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: poster != null
                ? EventPosterImage(
                    imageUrl: poster,
                    radius: _radius,
                    placeholderSize: 26,
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.mutedSurface,
                      borderRadius: BorderRadius.circular(_radius),
                    ),
                    child: Center(
                      child: icon != null
                          ? Icon(icon, size: 22, color: colors.icon)
                          : AppAssetIcon(
                              asset: noti.jobPosting != null
                                  ? Assets.icons.job.path
                                  : Assets.icons.bell.path,
                              width: 22,
                              height: 22,
                              color: colors.icon,
                            ),
                    ),
                  ),
          ),
          // A hairline keeps a pale poster from melting into the page.
          if (poster != null)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_radius),
                  border: Border.all(color: colors.text.withValues(alpha: .06)),
                ),
              ),
            ),
          if (!noti.isRead)
            Positioned(
              top: -3,
              right: -3,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: colors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: ring, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Text extends StatelessWidget {
  const _Text(this.summary, {required this.unread});

  final NotificationSummary summary;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final reason = summary.reason;
    final status = summary.status;
    final details = summary.details;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: summary.kind.label,
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (reason.isNotEmpty) TextSpan(text: ' · $reason'),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.40,
                ),
              ),
            ),
            if (summary.time.isNotEmpty) ...[
              const SizedBox(width: 10),
              Text(
                summary.time,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.40,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 3),
        Text(
          AppUtils.keepWords(summary.title),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.text,
            fontSize: 15,
            // Read alarms step back, so the new ones lead.
            fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: -.2,
            height: 1.40,
          ),
        ),
        if (status != null || details.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                if (status != null)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: EdgeInsets.only(right: details.isEmpty ? 0 : 8),
                      child: _StatusTag(status),
                    ),
                  ),
                for (final (index, fact) in details.indexed) ...[
                  if (index > 0)
                    TextSpan(
                      text: ' · ',
                      style: TextStyle(color: colors.disabled),
                    ),
                  TextSpan(
                    text: summary.isMessage
                        ? AppUtils.keepWords(fact.text)
                        : fact.text,
                    style: TextStyle(
                      color: fact.past ? colors.muted : colors.secondaryText,
                    ),
                  ),
                ],
              ],
            ),
            maxLines: summary.isMessage ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.40,
            ),
          ),
        ],
      ],
    );
  }
}

/// What matters about an alarm now, marked as the calendar marks a date.
class _StatusTag extends StatelessWidget {
  const _StatusTag(this.fact);

  final NotificationFact fact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tone = fact.tone!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.toneFill(tone),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          fact.text,
          style: TextStyle(
            color: colors.toneText(tone),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            height: 1.40,
          ),
        ),
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: AppColors.main,
    child: Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: EdgeInsets.only(right: 24),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.white, size: 20),
            SizedBox(width: 6),
            Text(
              '삭제',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.40,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
