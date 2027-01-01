import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What somebody bookmarked and can still apply for, the next to close on top.
/// A posting they applied for is left to their applications.
class DeadlineSection extends StatefulWidget {
  const DeadlineSection({
    super.key,
    this.margin = const EdgeInsets.fromLTRB(16, 12, 16, 0),
  });

  final EdgeInsets margin;

  /// How many are shown before the rest is asked for.
  static const shown = 3;

  @override
  State<DeadlineSection> createState() => _DeadlineSectionState();
}

class _DeadlineSectionState extends State<DeadlineSection> {
  bool _isWhole = false;

  @override
  Widget build(BuildContext context) {
    // It has the bookmarks at hand for the home screen.
    final service = HomeWidgetService.current;
    if (service == null) return const SizedBox.shrink();
    return DutyClock(
      builder: (context, now) => Obx(() {
        final schedule = service.schedule.value;
        // Not known yet, or not to be had right now.
        if (schedule == null) return const SizedBox.shrink();
        final applications = CandidacyBook.current?.candidacies.value;
        final ahead = [
          for (final (item, closes) in schedule.closing(now.seoulInstant))
            if (item.isEvent || applications?[item.id]?.hasApplied != true)
              (item, closes),
        ];
        if (ahead.isEmpty) {
          return switch (DutyStore.current?.settings.value.role) {
            DutyRole.student || DutyRole.waiting => DutyCardFrame(
              margin: widget.margin,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: _Hint(isSignedIn: schedule.isSignedIn),
            ),
            _ => const SizedBox.shrink(),
          };
        }
        // One left over is told of as well: a button takes as much room.
        final isWhole = _isWhole || ahead.length <= DeadlineSection.shown + 1;
        return DutyCardFrame(
          margin: widget.margin,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Heading(count: ahead.length),
              const SizedBox(height: 4),
              for (final (item, closes)
                  in isWhole ? ahead : ahead.take(DeadlineSection.shown))
                _Deadline(
                  item,
                  closes,
                  key: ValueKey((item.isEvent, item.id)),
                  now: now,
                ),
              if (!isWhole)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: WideButton(
                    label: '${ahead.length - DeadlineSection.shown}개 더 보기',
                    onTap: () => setState(() => _isWhole = true),
                  ),
                ),
              // A server that asks when to tell of them.
              if (Get.isRegistered<AuthService>() &&
                  Get.find<AuthService>().listsDevices) ...[
                Divider(
                  height: 17,
                  thickness: 1,
                  color: context.colors.border.withValues(alpha: .7),
                ),
                RecordLink(
                  icon: Icons.notifications_none_rounded,
                  title: '마감 알림',
                  note: '며칠 전에 알려드릴지 골라 보세요',
                  onTap: () => Get.toNamed(Routes.NOTIFICATION_SETTINGS),
                ),
              ],
            ],
          ),
        );
      }),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      header: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              '다가오는 마감',
              style: TextStyle(
                color: context.colors.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                height: 1.4,
              ),
            ),
          ),
          Text(
            '$count개',
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ],
      ),
    ),
  );
}

/// One deadline: how far it is, and of what. Opens its page, where one
/// applies.
class _Deadline extends StatelessWidget {
  const _Deadline(this.item, this.closes, {super.key, required this.now});

  final WidgetScheduleItem item;
  final WidgetNextDate closes;

  /// Korea's wall clock.
  final DateTime now;

  /// From here on it is time to hurry, as in the list of postings.
  static const _soon = 3;

  void _open(BuildContext context) {
    if (item.event?.obs case final event?) {
      EventDetailView.open(
        context,
        eventRx: event,
        posterHeroTag: ('deadline', event),
        onBookmarkTap: () =>
            Get.find<HomeViewController>().onBookmarkButtonClick(event),
      );
    } else if (item.job?.obs case final job?) {
      Get.toNamed(Routes.JOB_DETAIL, arguments: {'jobRx': job});
    }
  }

  /// The kind of event or who hires, and when on that day it closes. What
  /// takes no applications yet says from when on.
  String get _about {
    final event = item.event;
    final opens = event?.recruitmentStartAt?.seoulWallTime;
    final time = closes.timeText;
    return [
      event == null
          ? item.job?.companyName ?? ''
          : compactEventTypeName(event.typeName),
      if (opens != null && now.isBefore(opens))
        '${DutyWords.date(opens)}'
            '${isDateOnly(opens) ? '' : ' ${DutyWords.clockOf(opens)}'}부터 모집'
      else
        '${event == null ? '채용 마감' : '모집 마감'}${time.isEmpty ? '' : ' $time'}',
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final days = closes.daysLeft;
    final day = closes.date.at;
    final weekday = AppUtils.weekDay2Text(day.weekday);
    final title = item.event?.title ?? item.job?.title ?? item.title;
    final left = Text(
      WidgetDayText.relative(days),
      semanticsLabel: switch (days) {
        0 => '오늘 마감',
        1 => '내일 마감',
        _ => '$days일 뒤 마감',
      },
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: TextStyle(
        color: days <= _soon ? colors.accent : colors.text,
        fontSize: 17,
        fontWeight: FontWeight.w800,
        letterSpacing: -.3,
        height: 1.35,
      ),
    );
    final date = Text(
      '${DutyWords.shortDate(day)} $weekday',
      semanticsLabel: '${DutyWords.date(day)} $weekday요일',
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: TextStyle(
        color: colors.muted,
        fontSize: 13,
        fontWeight: FontWeight.w500,
        height: 1.4,
      ),
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppUtils.keepWords(title),
          semanticsLabel: title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.text,
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: -.2,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _about,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w500,
            height: 1.4,
          ),
        ),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => _open(context),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: stacksForText(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [left, date],
                      ),
                      const SizedBox(height: 2),
                      words,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: MediaQuery.textScalerOf(context).scale(58),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [left, const SizedBox(height: 1), date],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: words),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Says what will stand here, to somebody who looks for work or courses.
class _Hint extends StatelessWidget {
  const _Hint({required this.isSignedIn});

  final bool isSignedIn;

  @override
  Widget build(BuildContext context) => RecordLink(
    icon: Icons.bookmark_border_rounded,
    title: '다가오는 마감',
    note: isSignedIn ? '행사와 공고를 북마크하면 마감일이 여기 모여요' : '로그인하고 북마크하면 마감일이 여기 모여요',
    onTap: () => isSignedIn
        ? MainViewController.showTab(MainViewController.events)
        : unawaited(Get.toNamed(Routes.LOGIN)),
  );
}
