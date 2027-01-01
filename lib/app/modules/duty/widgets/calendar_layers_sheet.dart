import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_segmented_tile.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the roster's calendar shows besides duties, and how large.
class CalendarLayersSheet extends StatefulWidget {
  const CalendarLayersSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const CalendarLayersSheet());

  @override
  State<CalendarLayersSheet> createState() => _CalendarLayersSheetState();
}

class _CalendarLayersSheetState extends State<CalendarLayersSheet> {
  final _calendar = Get.find<CalendarViewController>();
  final _store = Get.find<DutyStore>();
  final _deviceCalendar = Get.find<DutySpaceController>().deviceCalendar;

  @override
  void initState() {
    super.initState();
    unawaited(_deviceCalendar.checkAccess());
  }

  @override
  Widget build(BuildContext context) {
    Widget layer(CalendarLayer layer, IconData icon, String what) => Obx(
      () => SettingsToggleTile(
        icon: icon,
        title: layer.label,
        subtitle: what,
        checked: _calendar.layers.contains(layer),
        onToggle: () async => _calendar.toggleLayer(layer),
      ),
    );
    List<Widget> rows() => [
      // A wide window shows as many as the days have room for.
      if (!AdaptiveLayout.isWideWindow(context))
        Obx(
          () => SettingsSegmentedTile<int>(
            icon: Icons.short_text_rounded,
            title: '일정 이름',
            subtitle: switch (_store.nameLines.value) {
              0 => '점으로만 보여요',
              1 => '달력을 두 손가락으로 벌려도 늘어나요',
              _ => '달력을 두 손가락으로 모아도 줄어들어요',
            },
            segments: const [
              AppSegment(value: 0, label: '점만'),
              AppSegment(value: 1, label: '한 줄'),
              AppSegment(value: 3, label: '세 줄'),
            ],
            selected: _store.nameLines.value,
            onSelected: _store.saveNameLines,
          ),
        ),
      layer(CalendarLayer.recruitment, Icons.flag_outlined, '모집 시작과 마감'),
      layer(CalendarLayer.eventDays, Icons.event_outlined, '행사가 열리는 날'),
      layer(CalendarLayer.jobs, Icons.work_outline_rounded, '새 공고와 채용 마감'),
      if (_calendar.layers.any)
        SettingsToggleTile(
          icon: Icons.bookmark_border_rounded,
          title: '북마크만 보기',
          subtitle: '끄면 모든 행사와 공고가 들어와요',
          checked: _calendar.showsBookmarksOnly,
          onToggle: () async => _calendar.toggleBookmarksOnly(),
        ),
      Obx(
        () => SettingsToggleTile(
          icon: Icons.calendar_month_outlined,
          title: '내 일정',
          subtitle: '휴대폰 캘린더에서 가져온 일정',
          checked: _deviceCalendar.isOn,
          onToggle: _deviceCalendar.toggle,
        ),
      ),
      if (BesideMeTile.isOffered) const BesideMeTile(),
      const CalendarLinkTile(),
    ];
    return ConditionSheet(
      title: '달력에 보일 것',
      note: '근무는 늘 보여요',
      children: [
        SettingsCard(
          child: Obx(
            () => Column(
              children: [
                for (final (index, row) in rows().indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: SettingsTile.textInset,
                      color: context.colors.border.withValues(alpha: .7),
                    ),
                  row,
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
