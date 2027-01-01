import 'package:device_calendar_plus/device_calendar_plus.dart' as device;
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/event_actions.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// How saving to the phone's calendar ended.
enum DeviceCalendarOutcome {
  /// Saved now, as [DeviceCalendarSaveResult.eventId].
  saved,

  /// It was in the calendar already, as [DeviceCalendarSaveResult.eventId].
  alreadySaved,

  /// The user did not go on, or the screen that asked went away.
  declined,
  failed,
}

class DeviceCalendarSaveResult {
  const DeviceCalendarSaveResult(this.outcome, [this.eventId]);

  final DeviceCalendarOutcome outcome;

  /// The calendar's own id for the saved entry.
  final String? eventId;
}

/// Saves something to the phone's calendar, asking on the way for what that
/// takes: the permission, which calendar to save to, or a new one when the
/// phone has none.
abstract final class DeviceCalendarSave {
  /// Saves [draft] once under [id]: a second save finds the first. [noun]
  /// names it in the questions, such as 행사. [stillThere] says whether the
  /// screen that asked is still there, between the steps that wait.
  static Future<DeviceCalendarSaveResult> save(
    BuildContext context, {
    required String id,
    required EventCalendarDraft draft,
    String noun = '행사',
    Offset? anchor,
    bool Function()? stillThere,
  }) async {
    bool away() => !(stillThere?.call() ?? true);
    const declined = DeviceCalendarSaveResult(DeviceCalendarOutcome.declined);
    final object = '$noun${KoreanParticle.object(noun)}';
    try {
      final service = Get.find<CalendarService>();
      if (!await service.requestPermission()) {
        if (!context.mounted || away()) return declined;
        final openSettings = await showDialog<bool>(
          context: context,
          anchorPoint: anchor,
          builder: (dialogContext) => AlertDialog(
            title: const Text('캘린더 접근을 허용해 주세요'),
            content: Text('기기 캘린더에 $object 저장하려면 캘린더 권한이 필요해요.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('닫기'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('설정 열기'),
              ),
            ],
          ),
        );
        if (openSettings == true) await openAppSettings();
        return declined;
      }

      final existingId = await service.findRegisteredEventId(id);
      if (!context.mounted || away()) return declined;
      if (existingId != null) {
        return DeviceCalendarSaveResult(
          DeviceCalendarOutcome.alreadySaved,
          existingId,
        );
      }
      final calendars = await service.getWritableCalendars();
      if (!context.mounted || away()) return declined;
      String? calendarId;
      if (calendars.isEmpty) {
        final create = await showDialog<bool>(
          context: context,
          anchorPoint: anchor,
          builder: (dialogContext) => AlertDialog(
            title: const Text('저장할 캘린더가 없어요'),
            content: Text('이 기기에 ‘듀잇’ 캘린더를 만들고 $object 추가할까요?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('취소'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('만들고 추가'),
              ),
            ],
          ),
        );
        if (create != true || !context.mounted || away()) return declined;
        calendarId = await service.createLocalCalendar();
      } else {
        calendarId = await showDuitBottomSheet<String>(
          context: context,
          anchorPoint: anchor,
          useRootNavigator: true,
          showDragHandle: true,
          builder: (_) => _CalendarPicker(calendars: calendars, draft: draft),
        );
      }
      if (calendarId == null || away()) return declined;
      final saved = await service.addEvent(
        calendarId: calendarId,
        title: draft.title,
        startDate: draft.start,
        endDate: draft.end,
        id: id,
        description: draft.description,
        isAllDay: draft.isAllDay,
      );
      return DeviceCalendarSaveResult(
        saved.created
            ? DeviceCalendarOutcome.saved
            : DeviceCalendarOutcome.alreadySaved,
        saved.eventId,
      );
    } catch (_) {
      return const DeviceCalendarSaveResult(DeviceCalendarOutcome.failed);
    }
  }

  /// Opens an entry [save] made, in the phone's calendar.
  static Future<void> show(String eventId) =>
      Get.find<CalendarService>().showEventModal(eventId);
}

class _CalendarPicker extends StatefulWidget {
  final List<device.Calendar> calendars;
  final EventCalendarDraft draft;

  const _CalendarPicker({required this.calendars, required this.draft});

  @override
  State<_CalendarPicker> createState() => _CalendarPickerState();
}

class _CalendarPickerState extends State<_CalendarPicker> {
  late String _selected = widget.calendars.first.id;

  String? _accountLabel(device.Calendar calendar) {
    final name = calendar.accountName?.trim();
    if (name == null || name.isEmpty) return null;
    return calendar.isOnlyHere ? '이 기기에 저장' : name;
  }

  String _date(DateTime utc) {
    final kst = utc.seoulWallTime;
    return '${kst.year}.${kst.month}.${kst.day} ${kst.hour.toString().padLeft(2, '0')}:${kst.minute.toString().padLeft(2, '0')}';
  }

  String get _when {
    final EventCalendarDraft(:start, :end, :isAllDay) = widget.draft;
    if (!isAllDay) return '${_date(start)} – ${_date(end)} (KST)';
    return '${start.year}.${start.month}.${start.day} 하루 종일';
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              // What it says of the event scrolls too: in large text that
              // alone can fill the sheet, with no room for the calendars.
              child: ListView(
                shrinkWrap: true,
                children: [
                  const Text(
                    '캘린더에 추가',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.draft.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _when,
                    style: TextStyle(fontSize: 12, color: context.colors.muted),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    '저장할 캘린더',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  for (final calendar in widget.calendars)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      selected: _selected == calendar.id,
                      selectedColor: context.colors.accent,
                      leading: const Icon(Icons.calendar_month_outlined),
                      title: Text(calendar.name),
                      subtitle: _accountLabel(calendar) == null
                          ? null
                          : Text(_accountLabel(calendar)!),
                      trailing: Icon(
                        _selected == calendar.id
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                      ),
                      onTap: () => setState(() => _selected = calendar.id),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: AppColors.main,
                foregroundColor: AppColors.white,
              ),
              onPressed: () => Navigator.pop(context, _selected),
              child: const Text('선택한 캘린더에 추가'),
            ),
          ],
        ),
      ),
    ),
  );
}
