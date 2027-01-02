import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_timing_rows.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/duty/widgets/wide_button.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/mission_words.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/ringer_look.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_alarm_card.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_care.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_check_sheet.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_mission_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// When the phone rings for which duty, and what that is counted back from.
/// Every change holds at once.
class WakeSheet extends StatefulWidget {
  const WakeSheet({super.key, this.alarm, this.kind, this.turnsOn = false});

  /// Opens on the [alarm] with this key, or on the next one, and on what holds
  /// for duties of [kind], or for the one of that alarm. Whoever has asked for
  /// alarms already [turnsOn] those of this phone with it.
  static Future<void> show(
    BuildContext context, {
    String? alarm,
    DutyKind? kind,
    bool turnsOn = false,
  }) => ConditionSheet.show(
    context,
    (_) => WakeSheet(alarm: alarm, kind: kind, turnsOn: turnsOn),
  );

  final String? alarm;
  final DutyKind? kind;
  final bool turnsOn;

  static const _kinds = [
    DutyKind.day,
    DutyKind.evening,
    DutyKind.night,
    DutyKind.education,
  ];

  @override
  State<WakeSheet> createState() => _WakeSheetState();
}

class _WakeSheetState extends State<WakeSheet> with RingerLook {
  final _keeper = WakeKeeper.current!;
  final _store = Get.find<DutyStore>();
  late final DateTime _openedAt = Get.find<DutySpaceController>().readNow();

  /// The one that is shown.
  String? _key;
  late DutyKind _kind = _firstKind();

  DutyKind _firstKind() {
    final asked = widget.alarm;
    final shift =
        (asked == null ? null : _keeper.alarmOf(asked)?.shift) ??
        _store.roster.value.shiftAfter(_openedAt);
    final kind = widget.kind ?? shift?.type.kind;
    return WakeSheet._kinds.contains(kind) ? kind! : DutyKind.day;
  }

  @override
  void initState() {
    super.initState();
    if (!widget.turnsOn || !_store.timing.value.knowsCommute) return;
    // The page under the sheet shows it as well.
    WidgetsBinding.instance.addPostFrameCallback((_) => _comeOn());
  }

  void _comeOn() {
    if (_keeper.standing == WakeStanding.off) unawaited(_keeper.turnOn());
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final standing = _keeper.standing;
      final ringer = WakeReporter.ringer;
      final timing = _store.timing.value;
      final settings = _store.wake.value;
      final roster = _store.roster.value;
      final hasAlarms = standing != WakeStanding.timesOnly || ringer != null;
      final isWanted = hasAlarms && standing != WakeStanding.off;
      // Nothing may look switched on while nothing is to be heard.
      final rings = isWanted && !_isSilent(ringer);
      final alarm = _shown(now, _keeper.plan.value);
      return ConditionSheet(
        title: hasAlarms ? '근무별 알람' : '근무별 기상 시각',
        note: ringer == null
            ? '출근 시각에서 거꾸로 계산해요'
            : settings.ringsOnTablet
            ? '여기서 바꾸면 ${ringer.name}에서 울리는 알람이 바뀌어요'
            : '여기서 바꾸면 알람도 바뀌고, 소리는 ${ringer.name}에서만 나요',
        children: [
          if (!timing.knowsCommute)
            _WayQuestion(
              onAnswer: (minutes) {
                _store.saveTimes(timing.copyWith(commuteMinutes: minutes));
                if (widget.turnsOn) _comeOn();
              },
            ),
          // One thing at a time: first the question, then the alarms.
          if (alarm != null && (timing.knowsCommute || _keeper.isOn.value)) ...[
            if (!timing.knowsCommute) const SizedBox(height: 10),
            _card(alarm, now, standing, ringer),
          ] else if (timing.knowsCommute) ...[
            _Nothing(hasWork: roster.shiftAfter(now) != null),
            if (standing == WakeStanding.off) ...[
              const SizedBox(height: 10),
              _turnOnButton,
            ],
          ],
          if (isWanted) ...[
            const SizedBox(height: 14),
            ..._links(settings, standing, ringer),
          ],
          const SizedBox(height: 22),
          _byKind(roster, timing, settings, rings: rings),
          if (rings) ...[
            const SizedBox(height: 26),
            FilterSection(
              title: '예비 알람',
              note: '알람을 끄면 남은 예비 알람도 꺼져요',
              child: SettingsCard(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                  child: _BackupRows(
                    settings: settings,
                    onChanged: _store.saveWake,
                  ),
                ),
              ),
            ),
          ],
          if (timing.knowsCommute) ...[
            const SizedBox(height: 26),
            FilterSection(
              title: '모든 근무에 같이',
              note: rings ? '근무표가 바뀌면 알람도 같이 옮겨져요' : null,
              child: SettingsCard(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                  child: DutyTimingRows(
                    timing: timing,
                    onChange: (change) =>
                        _store.saveTimes(change(_store.timing.value)),
                  ),
                ),
              ),
            ),
          ],
          if (standing == WakeStanding.on ||
              standing == WakeStanding.refused) ...[
            const SizedBox(height: 24),
            WideButton(label: '이 폰에서 알람 모두 끄기', onTap: _turnOff),
          ],
          const SizedBox(height: 8),
        ],
      );
    }),
  );

  /// The one it was opened for, or else the next to ring. One that was turned
  /// off here stays, so that it can be turned on again.
  WakeAlarm? _shown(DateTime now, WakePlan plan) {
    WakeAlarm? find(String? key) {
      final alarm = key == null ? null : _keeper.alarmOf(key);
      return alarm != null && alarm.ringsAt.isAfter(now) ? alarm : null;
    }

    final last = find(_key);
    final isOff =
        last != null &&
        (last.isSkipped || !plan.alarms.any((alarm) => alarm.key == last.key));
    final shown =
        find(widget.alarm) ?? (isOff ? last : null) ?? plan.after(now);
    _key = shown?.key;
    return shown;
  }

  /// Whether the phone that is asked to ring has no leave to.
  bool _isSilent(AccountPhone? ringer) =>
      ringer?.isSilent ?? _keeper.trouble?.isSilent ?? false;

  /// Where [ringer] rings, it is that phone's alarm, changed from here.
  Widget _card(
    WakeAlarm alarm,
    DateTime now,
    WakeStanding? standing,
    AccountPhone? ringer,
  ) {
    final plan = _keeper.plan.value;
    final isPlanned = plan.alarms.any((it) => it.key == alarm.key);
    final rings = isPlanned && !alarm.isSkipped;
    final trouble = _keeper.trouble;
    final isSilent = _isSilent(ringer);
    final isTimeOnly = standing == WakeStanding.timesOnly && ringer == null;
    final isTaken =
        ringer == null || _isTaken(alarm.key, rings ? alarm.ringsAt : null);
    final once = _OnceSwitch(
      isOn: rings,
      words: switch ((rings, isTaken)) {
        (true, true) => '끄면 이번만 안 울려요',
        (true, false) => '폰에서 듀잇을 열면 이 시각에 울려요',
        (false, false) => '폰에서 듀잇을 열면 꺼져요',
        _ when isPlanned => '이번만 꺼 뒀어요. 다음부턴 다시 울려요',
        _ when alarm.kind == WakeKind.wake =>
          '${_nameOf(alarm.shift.type.kind)} 알람을 꺼 뒀어요',
        _ => '${alarm.label}을 꺼 뒀어요',
      },
      onTap: () => _toggle(alarm, isPlanned: isPlanned),
    );
    final mission = ringer == null ? alarm.mission : _missionOn(ringer, alarm);
    return WakeAlarmCard(
      alarm: alarm,
      now: now,
      heading: isTimeOnly
          ? '다음 기상'
          : standing == WakeStanding.off || isSilent
          ? '알람 꺼짐'
          : plan.after(now)?.key == alarm.key
          ? '다음 알람'
          : '이 알람',
      isLit: rings && !isSilent && standing != WakeStanding.off,
      mission: isTimeOnly ? null : mission,
      foot: (context, sky) => switch (standing) {
        WakeStanding.timesOnly when isTimeOnly => _Line(
          _keeper.phone.value?.isTablet ?? false
              ? '알람은 폰에서만 울려요'
              : '알람은 iOS 26부터 울려요. 지금은 시각만 알려 드려요',
        ),
        WakeStanding.timesOnly when isSilent => WakeCare(
          title: WakeTrouble.silent.title,
          note: '폰에서 듀잇을 열고 알람 권한을 켜 주세요',
          action: null,
          onAction: () {},
          isOnSky: true,
        ),
        WakeStanding.timesOnly || WakeStanding.on => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            once,
            if (rings && alarm.kind == WakeKind.wake)
              _OnceSwitch(
                isOn: alarm.mission != null,
                words: '일어나게 만들기',
                onTap: () => _toggleMission(alarm),
              ),
          ],
        ),
        WakeStanding.off || null => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [const _Line('지금은 울리지 않아요. 켜면 근무마다 울려요'), _turnOnButton],
        ),
        WakeStanding.refused => WakeCare(
          title: trouble!.title,
          note: trouble.note,
          action: trouble.fix.label,
          onAction: () => _keeper.mend(trouble.fix),
          isOnSky: true,
        ),
      },
    );
  }

  /// Whether the phone that rings for this device already does so [at] that
  /// time for the alarm of [key], or not at all for null.
  bool _isTaken(String key, DateTime? at) {
    final there = WakeReporter.current?.account.value?.timeOf(key);
    return there == null
        ? at == null
        : at != null && there.isAtSameMomentAs(at.seoulInstant);
  }

  /// Which one another phone is going to ask for. Each day another one is
  /// drawn from what that phone is able to give, which it does not tell.
  WakeMission? _missionOn(AccountPhone ringer, WakeAlarm alarm) {
    final mission = _store.wake.value.mission;
    if (alarm.mission == null || mission == WakeMission.mix) return null;
    return WakeMission.on(isIPhone: ringer.isIPhone).contains(mission)
        ? mission
        : WakeMission.duty;
  }

  static String _nameOf(DutyKind kind) => switch (kind) {
    DutyKind.evening => '이브닝',
    DutyKind.night => '나이트',
    DutyKind.education => '교육',
    _ => '데이',
  };

  void _toggle(WakeAlarm alarm, {required bool isPlanned}) {
    HapticFeedback.selectionClick();
    if (!isPlanned) {
      final settings = _store.wake.value;
      _store.saveWake(switch (alarm.kind) {
        WakeKind.nap => settings.ringingAtNight(fromNap: true),
        WakeKind.afterNight => settings.ringingAtNight(afterNight: true),
        WakeKind.wake => settings.ringing(alarm.shift.type.kind, isOn: true),
      });
      if (!alarm.isSkipped) return;
    }
    _store.setAlarmSkipped(
      alarm.day,
      alarm.kind,
      isPlanned && !alarm.isSkipped,
    );
  }

  void _toggleMission(WakeAlarm alarm) {
    HapticFeedback.selectionClick();
    _keeper.toggleMission(alarm);
  }

  Widget get _turnOnButton => WideButton(
    label: '알람 켜기',
    spoken: '이 폰에서 알람 켜기',
    isMain: true,
    onTap: _turnOn,
  );

  void _turnOn() {
    HapticFeedback.selectionClick();
    unawaited(_keeper.turnOn());
  }

  void _turnOff() {
    HapticFeedback.selectionClick();
    unawaited(_keeper.turnOff());
    AppUtils.showSnackBar(
      '이 폰에서는 이제 울리지 않아요',
      mainButton: SnackAction(label: '되돌리기', onTap: _keeper.turnOn),
      duration: const Duration(seconds: 6),
    );
  }

  List<Widget> _links(
    WakeSettings settings,
    WakeStanding? standing,
    AccountPhone? ringer,
  ) {
    final check = ringer?.check ?? _keeper.check;
    return [
      if (check != null && standing != WakeStanding.off)
        RecordLink(
          icon: Icons.fact_check_outlined,
          title: '알람 점검',
          note: ringer == null
              ? check.headline
              : ringer.isUpToDate
              ? '${ringer.name} · ${check.headline}'
              : '폰에서 듀잇을 열면 바뀐 알람이 들어가요',
          needsCare: !check.isDone,
          onTap: () => unawaited(WakeCheckSheet.show(context)),
        ),
      RecordLink(
        icon: Icons.directions_run_rounded,
        title: '일어나게 만들기',
        note: '${settings.missionDays.label} · ${settings.mission.label}',
        onTap: () => unawaited(WakeMissionSheet.show(context)),
      ),
    ];
  }

  Widget _byKind(
    DutyRoster roster,
    DutyTiming timing,
    WakeSettings settings, {
    required bool rings,
  }) {
    final kinds = [
      for (final kind in WakeSheet._kinds)
        // The fixed time of an evening duty is that of an alarm alone.
        if (rings || kind != DutyKind.evening) kind,
    ];
    final kind = kinds.contains(_kind) ? _kind : kinds.first;
    final types = roster.usualOf(kind);
    final others = [for (final type in types.skip(1)) type.name];
    return FilterSection(
      title: '근무마다',
      note: others.isEmpty ? null : '${others.join(', ')}도 이 설정을 같이 써요',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          AppSegmentedControl<DutyKind>(
            segments: [
              for (final kind in kinds)
                AppSegment(value: kind, label: _nameOf(kind)),
            ],
            selected: kind,
            onSelected: (kind) => setState(() => _kind = kind),
          ),
          SettingsCard(
            child: _KindRows(
              key: ValueKey(kind),
              name: _nameOf(kind),
              shift: DutyShift.timed(DateTime.utc(2026), types.first),
              timing: timing,
              settings: settings,
              hasSwitch: rings,
              onTiming: _store.saveTimes,
              onSettings: _store.saveWake,
            ),
          ),
        ],
      ),
    );
  }
}

/// Asked before anything else: without it there is no time to get up.
class _WayQuestion extends StatelessWidget {
  const _WayQuestion({required this.onAnswer});

  final ValueChanged<int> onAnswer;

  @override
  Widget build(BuildContext context) => DutyCard(
    margin: EdgeInsets.zero,
    title: '집에서 병원까지 얼마나 걸려요?',
    note: '알려 주면 근무마다 일어날 시각을 계산해요',
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final minutes in const [15, 30, 45, 60, 90])
          RecordButton(
            label: DutyWords.length(minutes),
            onTap: () {
              HapticFeedback.selectionClick();
              onAnswer(minutes);
            },
          ),
      ],
    ),
  );
}

class _Nothing extends StatelessWidget {
  const _Nothing({required this.hasWork});

  final bool hasWork;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
    decoration: BoxDecoration(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      spacing: 12,
      children: [
        Icon(Icons.alarm_off_rounded, size: 24, color: context.colors.icon),
        Expanded(
          child: Text(
            hasWork ? '앞으로 울릴 알람이 없어요' : '앞으로 들어온 근무가 없어요',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 1.45,
            ),
          ),
        ),
      ],
    ),
  );
}

/// A sentence at the foot of the card.
class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    AppUtils.keepWords(text),
    semanticsLabel: text,
    style: const TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      height: 1.45,
    ),
  );
}

/// Changes something about this one alarm, and nothing else.
class _OnceSwitch extends StatelessWidget {
  const _OnceSwitch({
    required this.isOn,
    required this.words,
    required this.onTap,
  });

  final bool isOn;
  final String words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: isOn,
      enabled: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            spacing: 12,
            children: [
              Expanded(child: _Line(words)),
              IgnorePointer(
                child: ExcludeSemantics(
                  child: AppToggleButton(
                    checked: isOn,
                    busy: false,
                    onTap: onTap,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// How often it rings again for who did not hear it, and how soon.
class _BackupRows extends StatelessWidget {
  const _BackupRows({required this.settings, required this.onChanged});

  final WakeSettings settings;
  final ValueChanged<WakeSettings> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StepperRow(
        title: '횟수',
        value: settings.backupCount,
        words: (count) => count == 0 ? '없음' : '$count번',
        step: 1,
        max: WakeSettings.mostBackups,
        onChanged: (count) => onChanged(settings.copyWith(backupCount: count)),
      ),
      if (settings.backupCount > 0)
        StepperRow(
          title: '간격',
          value: settings.backupMinutes,
          words: (minutes) => '$minutes분',
          step: 1,
          min: WakeSettings.shortestBackup,
          max: WakeSettings.longestBackup,
          onChanged: (minutes) =>
              onChanged(settings.copyWith(backupMinutes: minutes)),
        ),
    ],
  );
}

/// When the alarms for duties of one kind ring.
class _KindRows extends StatelessWidget {
  const _KindRows({
    super.key,
    required this.name,
    required this.shift,
    required this.timing,
    required this.settings,
    required this.hasSwitch,
    required this.onTiming,
    required this.onSettings,
  });

  final String name;

  /// The usual one of its kind, on any day.
  final DutyShift shift;
  final DutyTiming timing;
  final WakeSettings settings;

  /// Without one there are only the times to see to.
  final bool hasSwitch;
  final ValueChanged<DutyTiming> onTiming;
  final ValueChanged<WakeSettings> onSettings;

  DutyKind get _kind => shift.type.kind;

  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final (:switchTile, :row) in _parts)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?switchTile,
            AppAnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: row == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: EdgeInsets.fromLTRB(
                        switchTile == null ? 16 : SettingsTile.textInset,
                        2,
                        12,
                        2,
                      ),
                      child: row,
                    ),
            ),
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, part) in parts.indexed) ...[
          if (index > 0)
            Divider(
              height: 1,
              thickness: 1,
              indent: 16,
              color: context.colors.border,
            ),
          part,
        ],
      ],
    );
  }

  /// Each alarm of the kind with its own switch, where it has one, and when it
  /// rings. A night has two.
  List<({Widget? switchTile, Widget? row})> get _parts {
    ({Widget? switchTile, Widget? row}) part(
      IconData icon,
      String title, {
      required bool isOn,
      required Widget? row,
      required WakeSettings Function() toggled,
      String? note,
    }) => (
      switchTile: hasSwitch
          ? SettingsToggleTile(
              icon: icon,
              title: title,
              subtitle: note,
              checked: isOn,
              onToggle: () async => onSettings(toggled()),
            )
          : null,
      row: !hasSwitch || isOn ? row : null,
    );

    if (_kind == DutyKind.night) {
      return [
        part(
          Icons.hotel_outlined,
          '낮잠 기상',
          note: '첫 나이트 가기 전',
          isOn: settings.ringsFromNap,
          row: _nap,
          toggled: () =>
              settings.ringingAtNight(fromNap: !settings.ringsFromNap),
        ),
        part(
          Icons.nights_stay_outlined,
          '나이트 뒤 기상',
          isOn: settings.ringsAfterNight,
          row: _afterNight,
          toggled: () =>
              settings.ringingAtNight(afterNight: !settings.ringsAfterNight),
        ),
      ];
    }
    final isOn = settings.ringsFor(_kind);
    return [
      part(
        switch (_kind) {
          DutyKind.evening => Icons.wb_twilight_rounded,
          DutyKind.education => Icons.school_outlined,
          _ => Icons.wb_sunny_outlined,
        },
        '$name 알람',
        isOn: isOn,
        row: _kind == DutyKind.evening ? _evening : _morning,
        toggled: () => settings.ringing(_kind, isOn: !isOn),
      ),
    ];
  }

  static const _step = 10;

  String get _start => [
    if (timing.leaveFor(shift) case final leave?)
      '${DutyWords.clockOf(leave)} 출발',
    '${DutyWords.clockOf(shift.start)} 시작',
  ].join(' · ');

  /// How far it was moved from what is counted back.
  static String? _moved(int minutes) => switch (minutes) {
    0 => null,
    < 0 => '${DutyWords.length(-minutes)} 일찍 맞췄어요',
    _ => '${DutyWords.length(minutes)} 늦게 맞췄어요',
  };

  Widget? get _morning {
    if (!timing.knowsCommute) return null;
    final isDay = _kind == DutyKind.day;
    // Never later than the time to leave.
    final latest = math.min(60, timing.prepareMinutes);
    final adjust = math.min(
      latest,
      isDay ? timing.dayAdjustMinutes : timing.educationAdjustMinutes,
    );
    DutyTiming moved(int minutes) => isDay
        ? timing.copyWith(dayAdjustMinutes: minutes)
        : timing.copyWith(educationAdjustMinutes: minutes);
    return StepperRow(
      title: '기상',
      note: [_start, ?_moved(adjust)].join('\n'),
      value: adjust,
      words: (minutes) => DutyWords.clockOf(moved(minutes!).wakeFor(shift)!),
      step: _step,
      min: -60,
      max: latest,
      onChanged: (minutes) => onTiming(moved(minutes)),
    );
  }

  Widget get _evening {
    const earliest = 6 * 60;
    final ready = timing.wakeFor(shift) ?? shift.start;
    final latest = math.max(
      earliest,
      math.min(13 * 60, ready.difference(shift.day).inMinutes),
    );
    return StepperRow(
      title: '기상',
      note: _start,
      value: math.min(latest, settings.eveningWakeMinute),
      words: (minutes) => DutyWords.clock(minutes!),
      step: _step,
      min: earliest,
      max: latest,
      onChanged: (minutes) =>
          onSettings(settings.copyWith(eveningWakeMinute: minutes)),
    );
  }

  Widget? get _nap {
    final nap = timing.napBefore(shift);
    if (nap == null) return null;
    return StepperRow(
      title: hasSwitch ? '깨우는 시각' : '낮잠 기상',
      note: '${DutyWords.clockOf(nap.from)}부터 90분',
      value: timing.nightAdjustMinutes,
      words: (minutes) => DutyWords.clockOf(
        timing.copyWith(nightAdjustMinutes: minutes).napBefore(shift)!.to,
      ),
      step: _step,
      min: -60,
      max: 60,
      onChanged: (minutes) =>
          onTiming(timing.copyWith(nightAdjustMinutes: minutes)),
    );
  }

  Widget get _afterNight {
    final sleep = timing.sleepAfter(shift);
    return StepperRow(
      title: hasSwitch ? '깨우는 시각' : '나이트 뒤 기상',
      note:
          '${DutyWords.clockOf(shift.end)} 퇴근 · '
          '${DutyWords.length(sleep.to.difference(sleep.from).inMinutes)} 자요',
      value: timing.afterNightMinutes,
      words: (minutes) =>
          DutyWords.clockOf(shift.end.add(Duration(minutes: minutes!))),
      step: _step,
      min: 6 * 60,
      max: 9 * 60,
      onChanged: (minutes) =>
          onTiming(timing.copyWith(afterNightMinutes: minutes)),
    );
  }
}
