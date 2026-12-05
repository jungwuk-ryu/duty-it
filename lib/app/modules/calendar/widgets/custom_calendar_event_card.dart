import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_event.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// One event of the selected day, in its calendar color, or, without an
/// event, a quiet note that the day is free. A Duit event opens its page; an
/// event from the device's calendar opens there.
class CustomCalendarEventCard extends StatelessWidget {
  final CalendarEvent? event;

  const CustomCalendarEventCard(this.event, {super.key});

  static const _radius = 16.0;
  static const _minHeight = 64.0;

  @override
  Widget build(BuildContext context) {
    final event = this.event;
    if (event == null) return const _NoEventTile();

    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          color: colors.calendarColor(event.color),
          borderRadius: BorderRadius.circular(_radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _open(context, event),
            splashFactory: NoSplash.splashFactory,
            highlightColor: colors.text.withValues(alpha: .06),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _minHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                child: Row(
                  children: [
                    Expanded(child: _EventMetadataColumn(event)),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: colors.secondaryText.withValues(alpha: .7),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context, CalendarEvent event) {
    final duitEvent = event.event;
    if (duitEvent != null) {
      final eventRx = duitEvent.obs;
      EventDetailView.open(
        context,
        eventRx: eventRx,
        posterHeroTag: ('calendar', ObjectKey(eventRx)),
        onBookmarkTap: () =>
            Get.find<HomeViewController>().onBookmarkButtonClick(eventRx),
      );
      return;
    }
    final url = event.url;
    if (url.startsWith(CalendarViewController.deviceEventScheme)) {
      Get.find<CalendarService>().showEventModal(
        url.replaceFirst(CalendarViewController.deviceEventScheme, ''),
      );
    } else {
      launchUrlString(AppUtils.setDuitUtmSourceString(url));
    }
  }
}

class _NoEventTile extends StatelessWidget {
  const _NoEventTile();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      constraints: const BoxConstraints(
        minHeight: CustomCalendarEventCard._minHeight,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.mutedSurface.withValues(alpha: .7),
        borderRadius: BorderRadius.circular(CustomCalendarEventCard._radius),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              Icons.event_available_outlined,
              size: 20,
              color: colors.muted,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '일정 없음',
              style: TextStyle(
                color: colors.muted,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.40,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EventMetadataColumn extends StatelessWidget {
  final CalendarEvent event;

  const _EventMetadataColumn(this.event);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          event.title,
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
        const SizedBox(height: 4),
        Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.schedule_outlined,
                size: 14,
                color: colors.secondaryText,
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                eventTimeText(event),
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.40,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// When the event runs, as briefly as the selected day allows: the header
/// already names the day, so a one-day event shows only its times.
@visibleForTesting
String eventTimeText(CalendarEvent event) {
  final start = event.startDate;
  final end = event.endDate;
  final allDay = _isMidnight(start) && (_isMidnight(end) || _isLastMinute(end));
  if (AppUtils.isSameDay(start, end)) {
    if (allDay) return '하루 종일';
    if (start == end) return _time(start);
    return '${_time(start)} ~ ${_time(end)}';
  }
  if (allDay) return '${_date(start)} ~ ${_date(end)}';
  return '${_date(start)} ${_time(start)} ~ ${_date(end)} ${_time(end)}';
}

bool _isMidnight(DateTime dt) => dt.hour == 0 && dt.minute == 0;

bool _isLastMinute(DateTime dt) => dt.hour == 23 && dt.minute == 59;

String _date(DateTime dt) =>
    '${dt.month}월 ${dt.day}일 (${AppUtils.weekDay2Text(dt.weekday)})';

String _time(DateTime dt) =>
    '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
