import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/notifications/controllers/notifications_view_controller.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/modules/notifications/models/notification_summary.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:get/get.dart';

/// One alarm: an icon in the color of the date it is about, what happened and
/// why, the event or posting, and where that stands now. An unread alarm has
/// a dot on its icon. Swiping it away deletes it.
class NotificationItem extends StatelessWidget {
  const NotificationItem(
    this.noti, {
    super.key,
    required this.summary,
    this.divider = true,
  });

  static const _padding = 20.0;
  static const _iconGap = 14.0;

  /// Where the row's text starts, so dividers line up beneath it.
  static const textInset = _padding + IconTile.size + _iconGap;

  final AppNotification noti;
  final NotificationSummary summary;

  /// Draws a hairline under the row, for all but the last of its day.
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final facts = summary.facts;
    return Dismissible(
      key: ValueKey(noti.id),
      direction: DismissDirection.endToStart,
      background: const _DeleteBackground(),
      confirmDismiss: (_) => _delete(),
      child: Semantics(
        button: true,
        label: [
          if (!noti.isRead) '읽지 않음',
          summary.headline,
          summary.title,
          for (final fact in facts) fact.text,
          if (summary.time.isNotEmpty) summary.time,
        ].join(', '),
        onTap: _open,
        customSemanticsActions: {
          const CustomSemanticsAction(label: '삭제'): () => unawaited(_delete()),
        },
        excludeSemantics: true,
        child: InkWell(
          onTap: _open,
          splashFactory: NoSplash.splashFactory,
          highlightColor: colors.text.withValues(alpha: .05),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(_padding, 15, _padding, 15),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KindIcon(kind: summary.kind, unread: !noti.isRead),
                    const SizedBox(width: _iconGap),
                    Expanded(child: _Text(summary)),
                  ],
                ),
              ),
              if (divider)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: textInset,
                  color: colors.border.withValues(alpha: .7),
                ),
            ],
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
    final event = noti.event;
    if (event != null) {
      unawaited(EventDeepLinkService.ensureRegistered().openEvent(event.id));
      return;
    }
    final job = noti.jobPosting;
    if (job != null) {
      Get.toNamed(Routes.JOB_DETAIL, arguments: {'jobRx': job.obs});
    }
  }
}

class _KindIcon extends StatelessWidget {
  const _KindIcon({required this.kind, required this.unread});

  final NotificationKind kind;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tone = kind.tone;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconTile(
          kind.icon,
          background: tone == null ? null : colors.toneFill(tone),
          color: tone == null ? null : colors.toneInk(tone),
        ),
        if (unread)
          Positioned(
            top: -3,
            right: -3,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: colors.accent,
                shape: BoxShape.circle,
                border: Border.all(color: colors.canvas, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

class _Text extends StatelessWidget {
  const _Text(this.summary);

  final NotificationSummary summary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final facts = summary.facts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                summary.headline,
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
            fontWeight: FontWeight.w600,
            letterSpacing: -.2,
            height: 1.40,
          ),
        ),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                for (final (index, fact) in facts.indexed) ...[
                  if (index > 0)
                    TextSpan(
                      text: '  ·  ',
                      style: TextStyle(color: colors.disabled),
                    ),
                  TextSpan(
                    text: fact.text,
                    style: TextStyle(
                      color: fact.past
                          ? colors.muted
                          : fact.tone == null
                          ? colors.secondaryText
                          : colors.toneInk(fact.tone!),
                      fontWeight: fact.tone != null && !fact.past
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, height: 1.40),
          ),
        ],
      ],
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
