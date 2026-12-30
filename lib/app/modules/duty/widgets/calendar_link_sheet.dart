import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/extensions/device_calendar_x.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_link_stage.dart';
import 'package:duty_it/app/modules/settings/widgets/calendar_apps_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_segmented_tile.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_phone_calendar.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// The row that leads to [CalendarLinkSheet].
class CalendarLinkTile extends StatelessWidget {
  const CalendarLinkTile({super.key});

  @override
  Widget build(BuildContext context) => Obx(
    () => SettingsTile(
      icon: Icons.sync_alt_rounded,
      title: '캘린더 연결',
      subtitle: Get.find<DutyStore>().phoneCalendarId.value == null
          ? '근무를 폰 캘린더에서도 볼 수 있어요'
          : '근무를 폰 캘린더에도 넣고 있어요',
      trailing: const SettingsChevron(),
      onTap: () => unawaited(CalendarLinkSheet.show(context)),
    ),
  );
}

/// Links the roster and the phone's calendar: what comes in from there, what
/// goes out, and how.
class CalendarLinkSheet extends StatefulWidget {
  const CalendarLinkSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const CalendarLinkSheet());

  @override
  State<CalendarLinkSheet> createState() => _CalendarLinkSheetState();
}

class _CalendarLinkSheetState extends State<CalendarLinkSheet> {
  final _store = Get.find<DutyStore>();
  final _duties = Get.find<DutyPhoneCalendar>();
  final _phone = Get.find<CalendarService>();
  final _appointments = Get.find<DutySpaceController>().deviceCalendar;
  final _today = AppUtils.calendarDay(
    Get.find<DutySpaceController>().readNow(),
  );
  late final _backToApp = AppLifecycleListener(onResume: _look);

  /// What the phone lets us see of this month and the week that is shown, and
  /// the account our own calendar is in.
  List<dcp.Calendar> _calendars = const [];
  List<({CalendarEntry entry, String calendarId})> _found = const [];
  String? _account;
  bool _isBusy = false;

  /// Late in a week the next one tells more.
  DateTime get _week {
    final column = _today.weekday % 7;
    return DutyRoster.dayAfter(_today, (column > 3 ? 7 : 0) - column);
  }

  @override
  void initState() {
    super.initState();
    _backToApp;
    unawaited(_duties.update());
    unawaited(_look());
  }

  @override
  void dispose() {
    _backToApp.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    unawaited(_appointments.checkAccess());
    try {
      if (!await _phone.checkPermission()) return;
      final month = DateTime(_today.year, _today.month);
      final end = DateTime(_today.year, _today.month + 1);
      final weekEnd = DateTime(_week.year, _week.month, _week.day + 7);
      final weekStart = DateTime(_week.year, _week.month, _week.day);
      final (calendars, events) = await (
        _phone.getCalendars(),
        _phone.retrieveEvents(
          weekStart.isBefore(month) ? weekStart : month,
          weekEnd.isAfter(end) ? weekEnd : end,
        ),
      ).wait;
      if (!mounted) return;
      bool isOurs(dcp.Calendar it) => it.name == DutyEntry.calendarName;
      setState(() {
        _calendars = [
          for (final calendar in calendars)
            if (!isOurs(calendar)) calendar,
        ];
        _account = calendars.where(isOurs).firstOrNull?.accountName;
        _found = [
          for (final event in events)
            (
              entry: CalendarEntry.forDeviceEvent(event),
              calendarId: event.calendarId,
            ),
        ]..sort((a, b) => CalendarEntry.compareInDay(a.entry, b.entry));
      });
    } catch (error, stack) {
      // The week stays without appointments.
      unawaited(reportError(error, stack));
    }
  }

  Future<void> _takeIn() async {
    await _appointments.toggle();
    await _look();
  }

  Future<void> _putOut() async {
    if (_isBusy) return;
    _isBusy = true;
    try {
      if (_duties.isOn) {
        AppUtils.showSnackBar(switch (await _duties.disconnect()) {
          DutyCalendarRemoval.removed =>
            '‘${DutyEntry.calendarName}’ 캘린더만 지웠어요. 다른 일정은 그대로예요',
          DutyCalendarRemoval.keptOwnEntries => '근무만 지웠어요. 직접 적은 일정은 그대로 남겼어요',
          DutyCalendarRemoval.notAllowed =>
            '캘린더 접근이 꺼져 있어 ‘${DutyEntry.calendarName}’는 폰에 남아 있어요',
          DutyCalendarRemoval.failed => '지우지 못했어요. 잠시 뒤에 다시 해 주세요',
        });
        return;
      }
      await _duties.connect();
      switch (_duties.status.value) {
        case DutyCalendarStatus.written:
          AppUtils.showSnackBar('‘${DutyEntry.calendarName}’ 캘린더를 만들어 넣었어요');
        case DutyCalendarStatus.refused:
          AppUtils.showSnackBar(
            '캘린더 접근을 허용해야 넣을 수 있어요',
            mainButton: const SnackAction(
              label: '설정 열기',
              onTap: openAppSettings,
            ),
          );
        default:
          AppUtils.showSnackBar('이번엔 넣지 못했어요. 다시 해 주세요');
      }
      await _look();
    } finally {
      _isBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final usual = context.colors.muted;
    final byId = {for (final it in _calendars) it.id: it};
    return Obx(() {
      final takesIn = _appointments.isOn;
      final putsOut = _duties.isOn;
      return ConditionSheet(
        title: '캘린더 연결',
        note: '한 번 이어 두면 서로 알아서 맞춰요',
        children: [
          CalendarLinkStage(
            week: _week,
            today: _today,
            roster: _store.roster.value,
            style: _store.entryStyle.value,
            appointments: [
              for (final (:entry, :calendarId) in _found)
                PhoneAppointment(
                  title: entry.title,
                  firstDay: entry.startDay,
                  lastDay: entry.endDay,
                  color: byId[calendarId]?.color ?? usual,
                  isShownHere: _appointments.shows(
                    calendarId,
                    isHidden: byId[calendarId]?.hidden ?? false,
                  ),
                ),
            ],
            takesIn: takesIn,
            onTakeIn: _takeIn,
            putsOut: putsOut,
            onPutOut: _putOut,
          ),
          if (_duties.isMissing.value)
            const _Note(
              '‘${DutyEntry.calendarName}’ 캘린더가 폰에 없어서 내보내기를 껐어요. '
              '다시 켜면 새로 만들어요.',
            ),
          if (putsOut) ...[const SizedBox(height: 24), ..._going()],
          if (takesIn) ...[const SizedBox(height: 24), _coming(usual)],
          const _Note('폰 캘린더의 일정은 이 기기에서만 보여줘요. 듀잇 서버로 보내지 않아요.'),
          const SizedBox(height: 8),
        ],
      );
    });
  }

  /// How the duties are written in the phone's calendar.
  List<Widget> _going() {
    final style = _store.entryStyle.value;
    final roster = _store.roster.value;
    final night = roster.usable.firstWhere(
      (type) => type.isNight && type.hasTimes,
      orElse: () => DutyType.builtInById['N']!,
    );
    return [
      SettingsGroup(
        title: '폰 캘린더에 이렇게 들어가요',
        children: [
          if (_trouble() case final trouble?) trouble,
          SettingsSegmentedTile<DutyEntryName>(
            icon: Icons.sell_outlined,
            title: '근무 이름',
            segments: [
              for (final naming in DutyEntryName.values)
                AppSegment(value: naming, label: naming.of(night)),
            ],
            selected: style.naming,
            onSelected: (naming) =>
                _store.saveEntryStyle(style.copyWith(naming: naming)),
          ),
          SettingsToggleTile(
            icon: Icons.weekend_outlined,
            title: '쉬는 날도 넣기',
            subtitle: style.includesDaysOff
                ? '오프와 휴가도 함께 보여요'
                : '지금은 일하는 날만 들어가요',
            checked: style.includesDaysOff,
            onToggle: () async => _store.saveEntryStyle(
              style.copyWith(includesDaysOff: !style.includesDaysOff),
            ),
          ),
          SettingsToggleTile(
            icon: Icons.schedule_rounded,
            title: '시간에 맞춰 넣기',
            subtitle: style.isTimed ? '출근부터 퇴근까지로 들어가요' : '지금은 하루 종일 일정으로 들어가요',
            checked: style.isTimed,
            onToggle: () async =>
                _store.saveEntryStyle(style.copyWith(isTimed: !style.isTimed)),
          ),
        ],
      ),
      _Note(_state()),
    ];
  }

  Widget? _trouble() => switch (_duties.status.value) {
    DutyCalendarStatus.refused => const SettingsTile(
      icon: Icons.lock_outline_rounded,
      title: '캘린더 접근이 꺼져 있어요',
      subtitle: '설정에서 허용하면 근무를 다시 맞춰요',
      trailing: SettingsExternalLinkIcon(),
      onTap: openAppSettings,
    ),
    DutyCalendarStatus.failed => SettingsTile(
      icon: Icons.refresh_rounded,
      title: '이번엔 다 맞추지 못했어요',
      subtitle: '눌러서 다시 해 보세요',
      onTap: () => unawaited(_duties.update()),
    ),
    _ => null,
  };

  String _state() {
    if (_duties.status.value == DutyCalendarStatus.writing) {
      return '근무를 넣고 있어요.';
    }
    final count = _duties.count.value;
    if (count == 0) {
      return '이번 달부터 넣은 근무가 아직 없어요. 근무표를 채우면 바로 들어가요.';
    }
    return [
      '${count == null ? '근무가' : '$count일치가'} ‘${DutyEntry.calendarName}’ '
          '캘린더에 따로 들어 있어요.',
      '근무표를 고치면 따라 바뀌고, 끄면 이 캘린더만 지워요.',
      if (_account == 'iCloud') 'iCloud에 있어서 다른 애플 기기에서도 보여요.',
      '쓰는 캘린더 앱에 안 보이면 그 앱 설정에서 ‘${DutyEntry.calendarName}’를 켜 주세요.',
    ].join(' ');
  }

  /// Which of the phone's calendars show in Duit.
  Widget _coming(Color usual) {
    final counts = <String, int>{};
    for (final (:entry, :calendarId) in _found) {
      if (entry.startDay.month != _today.month) continue;
      counts[calendarId] = (counts[calendarId] ?? 0) + 1;
    }
    final calendars = [..._calendars]
      ..sort((a, b) {
        if (a.hidden != b.hidden) return a.hidden ? 1 : -1;
        if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
        final byCount = (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0);
        return byCount != 0 ? byCount : a.name.compareTo(b.name);
      });
    return SettingsGroup(
      title: '듀잇에서 볼 캘린더',
      children: [
        for (final calendar in calendars)
          SettingsToggleTile(
            icon: Icons.calendar_today_rounded,
            iconColor: calendar.color ?? usual,
            title: calendar.name,
            subtitle: [
              if (calendar.hidden)
                '폰에서는 꺼 둔 캘린더예요'
              else if (calendar.isOnlyHere)
                '이 기기에만 있어요'
              else if (calendar.accountName?.trim() case final account?
                  when account.isNotEmpty && account != calendar.name)
                account,
              '${_today.month}월에 ${counts[calendar.id] ?? 0}개',
            ].join(' · '),
            checked: _appointments.shows(
              calendar.id,
              isHidden: calendar.hidden,
            ),
            onToggle: () async => _appointments.toggleCalendar(
              calendar.id,
              isHidden: calendar.hidden,
            ),
          ),
        const CalendarAppsTile(),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
    child: Text(
      AppUtils.keepWords(text),
      semanticsLabel: text,
      style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.55),
    ),
  );
}
