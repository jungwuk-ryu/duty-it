import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/modules/wake/widgets/mission_words.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/door_picture.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/ringer_look.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_people_section.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_thing_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/app_toggle_button.dart';
import 'package:duty_it/app/widgets/choice_cards.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// On which mornings it takes more than a tap to turn the alarm off, and what.
class WakeMissionSheet extends StatefulWidget {
  const WakeMissionSheet({super.key});

  static Future<void> show(BuildContext context) {
    unawaited(WakeHelp.current?.refreshIfOld());
    unawaited(FriendService.current?.refreshIfOld());
    return ConditionSheet.show(context, (_) => const WakeMissionSheet());
  }

  @override
  State<WakeMissionSheet> createState() => _WakeMissionSheetState();
}

class _WakeMissionSheetState extends State<WakeMissionSheet> with RingerLook {
  final _keeper = WakeKeeper.current!;
  final _store = Get.find<DutyStore>();

  WakeSettings get _settings => _store.wake.value;

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final settings = _settings;
      final plan = _keeper.plan.value;
      final mornings = _mornings(plan, now);
      final isUsed =
          settings.missionDays != MissionDays.never ||
          mornings.any((alarm) => alarm.mission != null);
      final mission = settings.mission;
      // What another phone asks for can only be chosen from here.
      final ringer = WakeReporter.ringer;
      final isAndroid = !(ringer?.isIPhone ?? WakeKeeper.isIPhone);
      final offered = ringer == null
          ? _keeper.offered
          : WakeMission.on(isIPhone: ringer.isIPhone);
      return ConditionSheet(
        title: '일어나게 만들기',
        note: '끄려면 몸이나 머리를 한 번 써야 해요',
        applyLabel: '지금 해 보기',
        onApply: isUsed && ringer == null ? () => _rehearse(now) : null,
        children: [
          const SizedBox(height: 4),
          AppSegmentedControl<MissionDays>(
            segments: [
              for (final days in MissionDays.values)
                AppSegment(value: days, label: days.label),
            ],
            selected: settings.missionDays,
            onSelected: (days) =>
                _store.saveWake(settings.copyWith(missionDays: days)),
          ),
          const SizedBox(height: 8),
          if (mornings.isEmpty)
            RecordNote(
              _store.timing.value.knowsCommute
                  ? '앞으로 일어날 근무가 없어요'
                  : '집에서 병원까지 걸리는 시간을 넣으면 보여요',
            )
          else ...[
            for (final alarm in mornings.take(_isLong ? mornings.length : _few))
              _Morning(
                alarm: alarm,
                onTap: () {
                  HapticFeedback.selectionClick();
                  _keeper.toggleMission(alarm);
                },
              ),
            if (!_isLong && mornings.length > _few)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: DutyCardButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  label: '${mornings.length - _few}일 더 보기',
                  onTap: () => setState(() => _isLong = true),
                ),
              ),
          ],
          if (isUsed) ...[
            const SizedBox(height: 22),
            FilterSection(
              title: '끄는 방법',
              note: offered.contains(mission)
                  ? null
                  : '‘${mission.label}’${KoreanParticle.topic(mission.label)} '
                        '${ringer?.name ?? '이 폰'}에서 할 수 없어서 '
                        '오늘 근무로 물어봐요',
              child: ChoiceCards<WakeMission>(
                isExclusive: true,
                choices: [
                  for (final mission in offered)
                    Choice(
                      value: mission,
                      title: mission.label,
                      note: mission.hint,
                      icon: mission.icon,
                    ),
                ],
                picked: {mission},
                onTap: (mission) => unawaited(_pick(mission)),
              ),
            ),
            if (mission == WakeMission.scan && offered.contains(mission)) ...[
              const SizedBox(height: 22),
              _things(settings.thing, ringer),
            ],
            if (mission == WakeMission.light &&
                ringer == null &&
                (_keeper.phone.value?.asksForCamera ?? false)) ...[
              const SizedBox(height: 10),
              // Chosen on another device, or before the app was installed anew.
              RecordLink(
                icon: Icons.photo_camera_outlined,
                title: '카메라 허용하기',
                note: '허용할 때까지는 오늘 근무로 물어봐요',
                needsCare: true,
                onTap: () => unawaited(_pick(mission)),
              ),
            ],
          ],
          if (isUsed || isAndroid) ...[
            const SizedBox(height: 22),
            SettingsCard(
              child: Column(
                children: [
                  if (isUsed)
                    SettingsToggleTile(
                      icon: Icons.replay_5_rounded,
                      title: '5분 뒤 한 번 더 묻기',
                      subtitle: '답이 없으면 다시 울려요',
                      checked: settings.asksAgain,
                      onToggle: () async => _store.saveWake(
                        settings.copyWith(asksAgain: !settings.asksAgain),
                      ),
                    ),
                  if (isUsed && isAndroid)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: SettingsTile.textInset,
                      color: context.colors.border,
                    ),
                  if (isAndroid)
                    SettingsToggleTile(
                      icon: Icons.vibration_rounded,
                      title: '진동부터 3분',
                      subtitle: '소리는 3분 뒤에 나요',
                      checked: settings.vibratesFirst,
                      onToggle: () async => _store.saveWake(
                        settings.copyWith(
                          vibratesFirst: !settings.vibratesFirst,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          WakePeopleSection(now: now),
          const SizedBox(height: 8),
        ],
      );
    }),
  );

  /// The mornings one can pick from, which those with a mission stand out of.
  static const _ahead = Duration(days: 31);
  static const _few = 5;
  bool _isLong = false;

  static List<WakeAlarm> _mornings(WakePlan plan, DateTime now) => [
    for (final alarm in plan.alarms)
      if (alarm.kind == WakeKind.wake &&
          !alarm.isSkipped &&
          alarm.ringsAt.isAfter(now) &&
          alarm.ringsAt.isBefore(now.add(_ahead)))
        alarm,
  ];

  Widget _things(WakeThing thing, AccountPhone? ringer) {
    final isKnown = _keeper.codes.containsKey(thing);
    final label = thing.label;
    return FilterSection(
      title: '찍을 물건',
      note: switch (thing) {
        WakeThing.door => '뽑아서 현관에 붙여 두면 가방을 들고 끄게 돼요',
        // The rest is to know where it is registered.
        _ when ringer != null => null,
        WakeThing.badge => '바코드만 읽어서 이 폰에만 둬요. 사진은 남기지 않아요',
        WakeThing.bath => '샴푸처럼 늘 욕실에 있는 물건이면 돼요. 사진은 남기지 않아요',
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          AppSegmentedControl<WakeThing>(
            segments: [
              for (final thing in WakeThing.values)
                AppSegment(value: thing, label: thing.label),
            ],
            selected: thing,
            onSelected: (thing) =>
                _store.saveWake(_settings.copyWith(thing: thing)),
          ),
          if (thing == WakeThing.door)
            Builder(
              builder: (context) => RecordLink(
                icon: Icons.qr_code_2_rounded,
                title: '현관 QR 저장하기',
                note: '그림으로 드려요',
                onTap: () => unawaited(DoorPicture.share(context)),
              ),
            ),
          if (ringer == null)
            RecordLink(
              icon: Icons.center_focus_strong_rounded,
              title: isKnown ? '$label 다시 등록하기' : '$label 등록하기',
              note: isKnown ? '등록해 뒀어요' : '등록할 때까지는 오늘 근무로 물어봐요',
              needsCare: !isKnown,
              onTap: () => unawaited(WakeThingSheet.show(context, thing)),
            )
          else
            RecordNote('등록은 ${ringer.name}에서 해요. 그 전에는 오늘 근무로 물어봐요', top: 4),
        ],
      ),
    );
  }

  Future<void> _pick(WakeMission mission) async {
    // An iPhone sees by the camera whether it is light. Nobody is to be asked
    // for leave at five in the morning.
    if (WakeKeeper.isIPhone &&
        mission == WakeMission.light &&
        WakeReporter.ringer == null) {
      final phone = _keeper.watch.phone;
      final works = await phone.sense('light');
      unawaited(phone.sense(null));
      if (!mounted) return;
      if (!works) {
        AppUtils.showSnackBar(
          '카메라로 밝기를 봐요. 카메라를 허용해 주세요',
          mainButton: SnackAction(
            label: '설정',
            onTap: () => unawaited(phone.openSettings('exact')),
          ),
          duration: const Duration(seconds: 5),
        );
        return;
      }
      unawaited(_keeper.look());
    }
    _store.saveWake(_settings.copyWith(mission: mission));
  }

  /// The page as it will be on the next such morning, without a sound.
  void _rehearse(DateTime now) {
    HapticFeedback.selectionClick();
    final alarm =
        _keeper.plan.value.alarms
            .where((alarm) => alarm.mission != null)
            .where((alarm) => alarm.ringsAt.isAfter(now))
            .firstOrNull ??
        _example(now);
    final call = WakeCall.of(
      alarm,
      roster: _store.roster.value,
      settings: _settings,
      code: _keeper.codes[_settings.thing],
    );
    // It is that morning on the page.
    final passed = Stopwatch()..start();
    final session = WakeSession.rehearse(
      call,
      now: () => call.rings.first.add(passed.elapsed),
    );
    unawaited(
      Navigator.of(context, rootNavigator: true)
          .push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (context) => WakeView(
                session: session,
                phone: _keeper.watch.phone,
                onClose: () => Navigator.of(context).maybePop(),
              ),
            ),
          )
          .whenComplete(session.dispose),
    );
  }

  /// A day duty tomorrow, where the roster has none to try it with.
  WakeAlarm _example(DateTime now) {
    final type = _store.roster.value.usualOf(DutyKind.day).first;
    final day = DutyRoster.dayAfter(AppUtils.calendarDay(now), 1);
    final shift = DutyShift.timed(day, type);
    final timing = _store.timing.value;
    final missions = _keeper.missions;
    return WakeAlarm(
      shift: shift,
      kind: WakeKind.wake,
      ringsAt:
          timing.wakeFor(shift) ??
          shift.start.subtract(const Duration(minutes: 100)),
      checksAt: now,
      leavesAt: timing.leaveFor(shift),
      mission: missions.contains(_settings.mission)
          ? _settings.mission
          : missions[now.minute % missions.length],
      backups: _settings.backups,
    );
  }
}

/// One of the mornings, why it is a hard one, and whether it has a mission.
class _Morning extends StatelessWidget {
  const _Morning({required this.alarm, required this.onTap});

  final WakeAlarm alarm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final why = alarm.hard?.words;
    final isOn = alarm.mission != null;
    return MergeSemantics(
      child: Semantics(
        toggled: isOn,
        enabled: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: _row(colors, why, isOn: isOn),
          ),
        ),
      ),
    );
  }

  Widget _row(AppPalette colors, String? why, {required bool isOn}) => Row(
    spacing: 12,
    children: [
      ExcludeSemantics(child: DutyTile(alarm.shift.type, size: 36)),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${DutyWords.dateWithWeekday(alarm.day)} '
              '${DutyWords.clockOf(alarm.ringsAt)}',
              style: TextStyle(
                color: colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.4,
              ),
            ),
            if (why != null)
              Text(
                AppUtils.keepWords(why),
                semanticsLabel: why,
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
          ],
        ),
      ),
      IgnorePointer(
        child: ExcludeSemantics(
          child: AppToggleButton(checked: isOn, busy: false, onTap: onTap),
        ),
      ),
    ],
  );
}
