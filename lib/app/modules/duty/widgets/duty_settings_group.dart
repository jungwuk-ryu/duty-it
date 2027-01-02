import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_types_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/wage_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_entry.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The roster's part of the app settings: who it is for, and for a nurse how
/// the app opens and what the ward's letters and hours are.
class DutySettingsGroup extends StatelessWidget {
  const DutySettingsGroup({super.key});

  /// Without a roster, saving matters only while there is a question about it.
  static bool _speaksOf(DutySyncStatus saving, DutyRole? role) =>
      switch (saving) {
        DutySyncStatus.off => false,
        DutySyncStatus.undecided => true,
        _ => role == DutyRole.nurse,
      };

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final settings = store.settings.value;
      final timing = store.timing.value;
      final alarms = wakeEntry();
      return SettingsGroup(
        title: switch (settings.role) {
          // Neither has a roster.
          DutyRole.student || DutyRole.waiting => '캘린더',
          DutyRole.nurse || null => '근무표',
        },
        children: [
          SettingsTile(
            icon: Icons.badge_outlined,
            title: '내 화면',
            subtitle: settings.role?.label ?? '캘린더에 근무표 쓰기',
            trailing: const SettingsChevron(),
            onTap: () =>
                unawaited(DutyRoleSheet.show(context, staysHere: true)),
          ),
          if (settings.role == DutyRole.nurse) ...[
            SettingsToggleTile(
              icon: Icons.start_rounded,
              title: '앱을 열면 근무표부터',
              checked: settings.opensFirst,
              onToggle: () async => store.saveSettings(
                DutySpaceSettings(
                  role: settings.role,
                  opensFirst: !settings.opensFirst,
                ),
              ),
            ),
            SettingsTile(
              icon: Icons.sell_outlined,
              title: '근무 종류',
              subtitle: '병동 근무표의 글자와 시간',
              trailing: const SettingsChevron(),
              onTap: () => unawaited(DutyTypesSheet.show(context)),
            ),
            if (alarms != null)
              SettingsTile(
                icon: alarms.icon,
                title: alarms.title,
                subtitle: alarms.note,
                trailing: const SettingsChevron(),
                onTap: () => unawaited(WakeSheet.show(context)),
              )
            else
              SettingsTile(
                icon: Icons.directions_walk_rounded,
                title: '출발 시각',
                subtitle: timing.commuteMinutes == null
                    ? '출발 · 기상 시각 계산용'
                    : '집에서 병원까지 ${DutyWords.length(timing.commuteMinutes!)}',
                trailing: const SettingsChevron(),
                onTap: () => unawaited(DutyTimingSheet.show(context)),
              ),
            // The amount stays out of sight, as on the records.
            SettingsTile(
              icon: Icons.payments_outlined,
              title: '급여 기준',
              subtitle: store.wage.value.perHour == null
                  ? '야간 · 휴일 수당 계산용'
                  : '이 기기에만 저장',
              trailing: const SettingsChevron(),
              onTap: () => unawaited(
                WageSheet.show(
                  context,
                  Get.find<DutySpaceController>().readNow(),
                ),
              ),
            ),
            const CalendarLinkTile(),
          ],
          if (DutySyncService.current case final sync?
              when _speaksOf(sync.status.value, settings.role))
            SettingsTile(
              icon: DutySyncWords.icon(sync.status.value),
              title: '저장과 동기화',
              subtitle: DutySyncWords.status(
                sync.status.value,
                sync.unsent.value,
              ),
              trailing: const SettingsChevron(),
              onTap: () => unawaited(DutySyncSheet.show(context)),
            ),
        ],
      );
    });
  }
}
