import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/widgets/calendar_tone.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/gathering_sheet.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_line.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// One entry of the selected day: what it is and when, with the bookmark of
/// a Duit event or posting at its end. A Duit event or posting opens its
/// page; an event of the device's calendar opens there, and an appointment
/// kept in Duit alone where it was written down.
class CalendarEntryCard extends StatefulWidget {
  const CalendarEntryCard(this.entry, {super.key, this.kind, this.hue});

  static const radius = 20.0;
  static const minHeight = 68.0;

  final CalendarEntry entry;

  /// What screen readers call it, when not its kind of date: an event that
  /// only runs on through the day, say.
  final String? kind;

  /// The color of its sign, when not that of what it asks for.
  final CalendarHue? hue;

  /// What the card lies on the page with. On a picture it has to hide more of
  /// what is behind it to be read.
  static Color groundOf(BuildContext context) {
    final colors = context.colors;
    if (CalendarPaper.isUnder(context)) {
      return colors.surface.withValues(alpha: .8);
    }
    return Theme.of(context).brightness == Brightness.dark
        ? colors.mutedSurface
        : colors.mutedSurface.withValues(alpha: .65);
  }

  @override
  State<CalendarEntryCard> createState() => _CalendarEntryCardState();
}

class _CalendarEntryCardState extends State<CalendarEntryCard> {
  // The card and the page it opens share these, so that a bookmark changed on
  // either shows on both.
  Rx<Event>? _event;
  Rx<JobPosting>? _job;

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(CalendarEntryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.event != widget.entry.event ||
        oldWidget.entry.job != widget.entry.job) {
      _bind();
    }
  }

  void _bind() {
    _event = widget.entry.event?.obs;
    _job = widget.entry.job?.obs;
  }

  void _open() {
    final event = _event;
    final job = _job;
    // What opens is not written on the paper the card may lie on.
    final context = Navigator.of(this.context).context;
    if (event != null) {
      EventDetailView.open(
        context,
        eventRx: event,
        posterHeroTag: ('calendar', ObjectKey(event)),
        onBookmarkTap: () =>
            Get.find<HomeViewController>().onBookmarkButtonClick(event),
      );
    } else if (job != null) {
      Get.toNamed(Routes.JOB_DETAIL, arguments: {'jobRx': job});
    } else if (widget.entry.deviceEventId case final id?) {
      _openInDeviceCalendar(id);
    } else if (widget.entry.planId case final id?) {
      unawaited(PlanSheet.edit(context, id));
    } else if (widget.entry.application case (
      :final posting,
      step: _,
      place: _,
    )) {
      unawaited(CandidacySheet.show(context, posting));
    } else if (widget.entry.gathering case final id?) {
      unawaited(GatheringSheet.show(context, id));
    }
  }

  Future<void> _openInDeviceCalendar(String id) async {
    try {
      await Get.find<CalendarService>().showEventModal(id);
    } catch (_) {
      AppUtils.showSnackBar('일정을 열지 못했어요. 기기 캘린더 앱에서 확인해 주세요.');
    }
  }

  void _toggleBookmark() {
    final event = _event;
    final job = _job;
    if (event != null) {
      Get.find<HomeViewController>().onBookmarkButtonClick(event);
    } else if (job != null) {
      Get.find<JobViewController>().onBookmarkButtonClick(job);
    }
  }

  /// Tells the duty that is in its way, to somebody who has any.
  Widget _besideDuties(Widget Function(String? clash) builder) =>
      DutyStore.current == null
      ? builder(null)
      : Obx(() {
          final clash = OwnDays.clashOf(
            widget.entry,
            isBookmarked: _event?.value.isBookmarked,
          );
          return builder(clash?.words);
        });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final entry = widget.entry;
    final detail = entryDetailText(entry);
    final hasBookmark = _event != null || _job != null;
    return Material(
      color: CalendarEntryCard.groundOf(context),
      borderRadius: BorderRadius.circular(CalendarEntryCard.radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        excludeFromSemantics: true,
        splashFactory: NoSplash.splashFactory,
        highlightColor: colors.text.withValues(alpha: .06),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: CalendarEntryCard.minHeight,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 12, hasBookmark ? 4 : 10, 12),
            child: Row(
              children: [
                _Sign(entry.type, hue: widget.hue ?? entry.type.tone.hue),
                const SizedBox(width: 12),
                Expanded(
                  child: _besideDuties(
                    (clash) => Semantics(
                      button: true,
                      label: [
                        widget.kind ?? entry.type.label,
                        entry.title,
                        if (detail.isNotEmpty) detail,
                        ?clash,
                      ].join(', '),
                      onTap: _open,
                      excludeSemantics: true,
                      child: _Text(
                        title: entry.title,
                        detail: detail,
                        clash: clash,
                      ),
                    ),
                  ),
                ),
                if (hasBookmark)
                  Obx(() {
                    final bookmarked =
                        _event?.value.isBookmarked ?? _job!.value.isBookmarked;
                    return IconButton(
                      tooltip: bookmarked ? '북마크 해제' : '북마크 저장',
                      onPressed: _toggleBookmark,
                      icon: Icon(
                        bookmarked
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        size: 21,
                        color: bookmarked ? colors.accent : colors.muted,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 44,
                        minHeight: 44,
                      ),
                    );
                  })
                else
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: colors.secondaryText.withValues(alpha: .7),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What kind of date it is, in a soft tile like those of the duties.
class _Sign extends StatelessWidget {
  const _Sign(this.type, {required this.hue});

  final CalendarEntryType type;
  final CalendarHue hue;

  static IconData _iconOf(CalendarEntryType type) => switch (type) {
    CalendarEntryType.firstDay => Icons.celebration_rounded,
    CalendarEntryType.application => Icons.assignment_ind_rounded,
    CalendarEntryType.recruitmentEnd => Icons.hourglass_bottom_rounded,
    CalendarEntryType.eventDays => Icons.local_activity_rounded,
    CalendarEntryType.recruitmentStart => Icons.campaign_rounded,
    CalendarEntryType.device => Icons.event_rounded,
    CalendarEntryType.jobDeadline => Icons.work_rounded,
    CalendarEntryType.jobPosted => Icons.auto_awesome_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        gradient: colors.hueBand(hue),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Icon(_iconOf(type), size: 21, color: colors.hueText(hue)),
    );
  }
}

class _Text extends StatelessWidget {
  const _Text({required this.title, required this.detail, this.clash});

  final String title;
  final String detail;
  final String? clash;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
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
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            detail,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.40,
            ),
          ),
        ],
        if (clash case final clash?) ...[
          const SizedBox(height: 6),
          FitWords(
            clash,
            icon: Icons.event_busy_rounded,
            ink: duty.warnSurfaceInk,
            surface: duty.warnSurface,
          ),
        ],
      ],
    );
  }
}

/// What a card says under its title: when, as briefly as the day above it
/// allows, and who.
@visibleForTesting
String entryDetailText(CalendarEntry entry, {DateTime? today}) {
  final event = entry.event;
  final job = entry.job;
  final at = entry.startDate;
  final when = switch (entry.type) {
    CalendarEntryType.recruitmentEnd => [
      if (!isDateOnly(at)) '${_time(at)} 마감',
      if (event?.startAt?.seoulWallTime case final start?
          when !AppUtils.isSameDay(start, at))
        '행사 ${_shortDate(start)}',
    ],
    CalendarEntryType.recruitmentStart => [
      if (!isDateOnly(at)) '${_time(at)} 시작',
      if (event?.recruitmentEndAt?.seoulWallTime case final closes?)
        '${_shortDate(closes)} 마감',
    ],
    CalendarEntryType.eventDays when entry.isProgram => [
      // Its title may well ask for people who cannot come any more.
      if (entry.isClosedBy(today ?? kstToday())) ...[
        '모집 마감',
        '활동 ${_shortDate(entry.endDate)}까지',
      ] else
        '${_shortDate(entry.endDate)}까지',
    ],
    CalendarEntryType.eventDays ||
    CalendarEntryType.device => [eventTimeText(at, entry.endDate)],
    CalendarEntryType.jobPosted => [
      if (job?.expiresAt?.seoulWallTime case final closes?)
        '${_shortDate(closes)} 마감'
      else if (job != null)
        job.closeLabel,
    ],
    CalendarEntryType.jobDeadline => const <String>[],
    CalendarEntryType.firstDay => [?entry.note],
    // Which of the days is theirs, nobody but the place can tell.
    CalendarEntryType.application => [
      if (entry.dayCount > 1) '${_date(at)} ~ ${_date(entry.endDate)}',
      ?entry.note,
    ],
  };
  final host = event?.host.name;
  final who = job?.companyName ?? (host == '?' ? null : host);
  return [...when, ?who].where((part) => part.isNotEmpty).join(' · ');
}

/// When something runs, as briefly as the selected day allows: the header
/// already names the day, so a one-day event shows only its times.
@visibleForTesting
String eventTimeText(DateTime start, DateTime end) {
  final allDay = takesWholeDays(start, end);
  if (AppUtils.isSameDay(start, end)) {
    if (allDay) return '하루 종일';
    if (start == end) return _time(start);
    return '${_time(start)} ~ ${_isLastMinute(end) ? '24:00' : _time(end)}';
  }
  if (allDay) return '${_date(start)} ~ ${_date(end)}';
  return [
    '${_date(start)} ${_time(start)} ~ ${_date(end)}',
    // With the end of its last day, no more than that is known.
    if (!_isLastMinute(end)) _time(end),
  ].join(' ');
}

bool _isLastMinute(DateTime dt) => dt.hour == 23 && dt.minute == 59;

String _shortDate(DateTime dt) => '${dt.month}월 ${dt.day}일';

String _date(DateTime dt) =>
    '${dt.month}월 ${dt.day}일 (${AppUtils.weekDay2Text(dt.weekday)})';

String _time(DateTime dt) =>
    '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
