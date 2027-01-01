import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/modules/settings/models/deadline_alarm.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/filter_switch.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Chooses when bookmarked deadlines are told, and shows what comes next by
/// that choice.
class DeadlineAlarmSheet extends StatefulWidget {
  const DeadlineAlarmSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const DeadlineAlarmSheet());

  @override
  State<DeadlineAlarmSheet> createState() => _DeadlineAlarmSheetState();
}

class _DeadlineAlarmSheetState extends State<DeadlineAlarmSheet> {
  final _controller = Get.find<NotificationSettingsController>();

  @override
  void initState() {
    super.initState();
    unawaited(_controller.fetchUpcoming());
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final settings = _controller.deadlines.value;
    // Signed out meanwhile.
    if (settings == null) return const SizedBox.shrink();
    void change(DeadlineAlarmSettings next) =>
        unawaited(_controller.changeDeadlines(next));
    final days = settings.daysBefore;
    return ConditionSheet(
      title: '마감 알림',
      note: '북마크한 행사·채용공고·봉사에 똑같이 적용돼요',
      children: [
        const _Heading('언제 알려줄까요'),
        Wrap(
          spacing: 8,
          children: [
            for (final day in DeadlineAlarmSettings.days)
              // As wide as its words, where a pill would take the whole row.
              IntrinsicWidth(
                child: FilterSwitch(
                  label: DeadlineAlarmSettings.dayName(day),
                  spoken: '마감 ${DeadlineAlarmSettings.dayName(day)}',
                  isOn: days.contains(day),
                  onTap: () => change(
                    settings.copyWith(
                      daysBefore: days.contains(day)
                          ? days.difference({day})
                          : {...days, day},
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        AppSegmentedControl<int>(
          segments: [
            for (final hour in DeadlineAlarmSettings.hours)
              AppSegment(
                value: hour,
                label: DeadlineAlarmSettings.hourName(hour),
              ),
          ],
          selected: settings.hour,
          onSelected: (hour) => change(settings.copyWith(hour: hour)),
        ),
        if (days.contains(0) && settings.hour > 9)
          _Note(
            '${DeadlineAlarmSettings.hourName(settings.hour)} 전에 마감하는 공고는 '
            '당일 알림이 오지 않아요',
          ),
        const _Heading('이럴 때도'),
        SettingsCard(
          child: Column(
            children: [
              SettingsToggleTile(
                icon: Icons.flag_outlined,
                title: '접수가 시작될 때',
                subtitle: '열리는 날 아침 9시에 알려요',
                checked: settings.applicationStart,
                onToggle: () => _controller.changeDeadlines(
                  settings.copyWith(
                    applicationStart: !settings.applicationStart,
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                indent: SettingsTile.textInset,
                color: context.colors.border.withValues(alpha: .7),
              ),
              SettingsToggleTile(
                icon: Icons.published_with_changes_rounded,
                title: '공고가 바뀔 때',
                subtitle: '마감일이나 지원 자격이 바뀌면 바로',
                checked: settings.postingChanged,
                onToggle: () => _controller.changeDeadlines(
                  settings.copyWith(postingChanged: !settings.postingChanged),
                ),
              ),
            ],
          ),
        ),
        if (settings.postingChanged) const _Note('밤에 바뀐 소식은 아침에 모아서 보내요'),
        const _Heading('다음에 올 알림'),
        if (!_controller.pushNoti)
          SettingsCard(
            child: SettingsToggleTile(
              icon: Icons.notifications_off_outlined,
              title: '푸시 알림이 꺼져 있어요',
              subtitle: '켜야 알림이 와요',
              checked: false,
              onToggle: () async {
                await _controller.togglePushNoti();
                await _controller.fetchUpcoming();
              },
            ),
          )
        else
          switch (_controller.upcoming.value) {
            null => const SizedBox(height: 48),
            [] => const _Note('지금 고른 때에는 올 알림이 없어요'),
            final alarms => Column(
              children: [for (final alarm in alarms) _UpcomingRow(alarm)],
            ),
          },
        const SizedBox(height: 8),
      ],
    );
  });
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          color: context.colors.text,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -.2,
          height: 1.4,
        ),
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      AppUtils.keepWords(text),
      semanticsLabel: text,
      style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.45),
    ),
  );
}

/// When it comes, and what it says. Opens what it is about.
class _UpcomingRow extends StatelessWidget {
  const _UpcomingRow(this.alarm);

  final UpcomingDeadlineAlarm alarm;

  static String _dayOf(DateTime at) =>
      switch (at.difference(kstToday()).inDays) {
        0 => '오늘',
        1 => '내일',
        _ => '${at.month}월 ${at.day}일 (${AppUtils.weekDay2Text(at.weekday)})',
      };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget pair(String first, String second, {FontWeight? weight}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          first,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: colors.text,
            fontSize: 14,
            fontWeight: weight ?? FontWeight.w600,
            letterSpacing: -.2,
            height: 1.45,
          ),
        ),
        Text(
          second,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: colors.muted, fontSize: 12.5, height: 1.45),
        ),
      ],
    );
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => unawaited(
            PushNavigationService.ensureRegistered().open(alarm.push),
          ),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 96),
                  child: pair(
                    _dayOf(alarm.at),
                    DeadlineAlarmSettings.hourName(alarm.at.hour),
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: pair(alarm.title, alarm.body)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
