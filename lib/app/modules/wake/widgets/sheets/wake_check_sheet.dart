import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/help_words.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_care.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_helper_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Looks the phone over for whether the alarms are going to be heard, and
/// lets people hear one.
class WakeCheckSheet extends StatefulWidget {
  const WakeCheckSheet({super.key});

  static Future<void> show(BuildContext context) {
    unawaited(WakeHelp.current?.refreshIfOld());
    return ConditionSheet.show(context, (_) => const WakeCheckSheet());
  }

  @override
  State<WakeCheckSheet> createState() => _WakeCheckSheetState();
}

class _WakeCheckSheetState extends State<WakeCheckSheet> {
  final _keeper = WakeKeeper.current!;
  final _store = Get.find<DutyStore>();
  final _readNow = Get.find<DutySpaceController>().readNow;

  /// Nobody tells when the volume is turned up.
  late final WhileShown _looks;

  /// When the one tried out rings, by Korea's clock.
  DateTime? _triedAt;
  Timer? _ticks;

  /// How long it may take to be heard and seen.
  static const _slack = 5;

  @override
  void initState() {
    super.initState();
    unawaited(_keeper.look());
    _looks = WhileShown(const Duration(seconds: 2), _keeper.look);
  }

  @override
  void dispose() {
    _looks.dispose();
    _ticks?.cancel();
    super.dispose();
  }

  int get _secondsLeft =>
      (_triedAt!.difference(_readNow()).inMilliseconds / 1000).ceil();

  Future<void> _tryOut() async {
    unawaited(HapticFeedback.selectionClick());
    final ringsAt = await _keeper.tryOut();
    if (!mounted) return;
    if (ringsAt == null) {
      AppUtils.showSnackBar('알람을 먼저 허용해 주세요');
      return;
    }
    setState(() => _triedAt = ringsAt.seoulWallTime);
    _ticks?.cancel();
    _ticks = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        if (_secondsLeft > -_slack) return;
        timer.cancel();
        _triedAt = null;
      });
    });
  }

  void _mend(WakeFix fix) {
    if (fix == WakeFix.tryOut) {
      unawaited(_tryOut());
      return;
    }
    HapticFeedback.selectionClick();
    unawaited(_keeper.mend(fix));
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final check = _keeper.check;
      final settings = _store.wake.value;
      final plan = _keeper.plan.value;
      final isIPhone = WakeKeeper.isIPhone;
      final help = WakeHelp.current;
      final ahead = [
        if (_keeper.isOn.value)
          for (final alarm in plan.alarms)
            if (!alarm.isSkipped && alarm.ringsAt.isAfter(now)) alarm,
      ];
      return ConditionSheet(
        title: '알람 점검',
        note: '폰이 알려 준 그대로 보여요',
        children: [
          if (check != null) ...[
            const SizedBox(height: 4),
            _Head(check: check, next: ahead.firstOrNull, now: now),
            const SizedBox(height: 16),
            for (final point in check.open)
              Padding(
                key: ValueKey(point.kind),
                padding: const EdgeInsets.only(bottom: 8),
                child: WakeCare(
                  title: point.title,
                  note: point.note,
                  // The countdown is there already.
                  action: point.fix == WakeFix.tryOut && _triedAt != null
                      ? null
                      : point.fix?.label,
                  onAction: () => _mend(point.fix!),
                ),
              ),
            if (_triedAt != null)
              _Countdown(seconds: _secondsLeft)
            else if (_keeper.isOn.value &&
                check.open.every((point) => point.fix != WakeFix.tryOut))
              _TryButton(onTap: _tryOut),
            if (check.settled.isNotEmpty) const SizedBox(height: 8),
            for (final (index, point) in check.settled.indexed)
              RecordFact(
                key: ValueKey(point.kind),
                label: point.title,
                value: point.note,
                tone: point.isOdd ? FactTone.short : FactTone.good,
                isLast: index == check.settled.length - 1,
              ),
          ],
          if (ahead.isNotEmpty) ...[
            const SizedBox(height: 24),
            FilterSection(
              title: '앞으로 울릴 알람',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final alarm in ahead.take(5))
                    _Coming(alarm: alarm, now: now),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilterSection(
            title: '이럴 때도 울리나요',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, it) in WakeCheck.casesFor(
                  isIPhone: isIPhone,
                ).indexed)
                  RecordFact(
                    label: it.when,
                    value: it.then,
                    icon: Icons.close_rounded,
                    tone: it.rings ? FactTone.good : FactTone.plain,
                    isLast:
                        index ==
                        WakeCheck.casesFor(isIPhone: isIPhone).length - 1,
                  ),
                // For when it does not ring at all.
                if (help != null && help.isOffered.value) ...[
                  const SizedBox(height: 4),
                  RecordLink(
                    icon: Icons.call_outlined,
                    title: '깨워 줄 사람',
                    note: HelpWords.of(help.helper.value),
                    onTap: () => unawaited(WakeHelperSheet.show(context)),
                  ),
                ],
              ],
            ),
          ),
          if (!isIPhone) ...[
            const SizedBox(height: 24),
            FilterSection(
              title: '더 든든하게',
              child: SettingsCard(
                child: Column(
                  children: [
                    SettingsToggleTile(
                      icon: Icons.bedtime_outlined,
                      title: '자기 전 한 번 살피기',
                      subtitle: '이상이 있을 때만 알려요',
                      checked: settings.checksEvening,
                      onToggle: () async => _store.saveWake(
                        settings.copyWith(
                          checksEvening: !settings.checksEvening,
                        ),
                      ),
                    ),
                    if (_clockOffer(ahead.firstOrNull, now) case final row?)
                      row,
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      );
    }),
  );

  /// One in the phone's own clock, a little after ours. That clock knows no
  /// date, so it is only for the next one within a day.
  Widget? _clockOffer(WakeAlarm? next, DateTime now) {
    if (next == null || next.ringsAt.difference(now).inHours >= 24) return null;
    final at = next.ringsAt.add(const Duration(minutes: 5));
    final clock = DutyWords.clockOf(at);
    final isSet = _keeper.inClock.value == next.key;
    return Column(
      children: [
        Divider(
          height: 1,
          thickness: 1,
          indent: SettingsTile.textInset,
          color: context.colors.border,
        ),
        SettingsTile(
          icon: Icons.alarm_add_rounded,
          title: '폰 시계에도 하나 더',
          subtitle: isSet ? '$clock에 넣었어요' : '처음 한 달은 같이 켜 두세요',
          trailing: isSet
              ? Icon(Icons.check_rounded, color: DutyColors.of(context).ok)
              : RecordButton(
                  label: '넣기',
                  spoken: '폰 시계에 $clock 알람 넣기',
                  onTap: () => unawaited(_keeper.setClock(next, at)),
                ),
        ),
      ],
    );
  }
}

/// How much of it is done, and what comes next.
class _Head extends StatelessWidget {
  const _Head({required this.check, required this.next, required this.now});

  final WakeCheck check;
  final WakeAlarm? next;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final all = check.points.length;
    final done = all - check.open.length;
    final isDone = done == all;
    final next = this.next;
    final note = !isDone
        ? '고치면 바로 다시 살펴봐요'
        : next == null
        ? null
        : '다음 알람은 ${DutyWords.near(next.ringsAt, now)} '
              '${DutyWords.clockOf(next.ringsAt)}이에요';
    return MergeSemantics(
      child: Row(
        spacing: 14,
        children: [
          ExcludeSemantics(
            child: SizedBox.square(
              dimension: 62,
              child: TweenAnimationBuilder(
                tween: Tween<double>(end: all == 0 ? 1 : done / all),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) => CustomPaint(
                  painter: _RingPainter(
                    value: value,
                    color: isDone ? duty.ok : duty.warn,
                    track: colors.mutedSurface,
                  ),
                  child: child,
                ),
                child: Center(
                  child: isDone
                      ? Icon(Icons.check_rounded, size: 28, color: duty.ok)
                      : Text(
                          '$done/$all',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.3,
                          ),
                        ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppUtils.keepWords(check.headline),
                  semanticsLabel: check.headline,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    height: 1.35,
                  ),
                ),
                if (note != null)
                  Text(
                    AppUtils.keepWords(note),
                    semanticsLabel: note,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.value,
    required this.color,
    required this.track,
  });

  final double value;
  final Color color;
  final Color track;

  static const _width = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(_width / 2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawOval(bounds, line..color = track)
      ..drawArc(
        bounds,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        line..color = color,
      );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      value != oldDelegate.value ||
      color != oldDelegate.color ||
      track != oldDelegate.track;
}

class _TryButton extends StatelessWidget {
  const _TryButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(Icons.lock_outline_rounded, size: 19, color: colors.text),
      label: const Text('잠근 채로 울려 보기'),
      style: TextButton.styleFrom(
        backgroundColor: colors.mutedSurface,
        foregroundColor: colors.text,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: -.2,
        ),
      ),
    );
  }
}

/// Until the one tried out rings.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const hint = '지금 화면을 잠가 보세요';
    final title = seconds > 0 ? '$seconds초 뒤에 울려요' : '지금 울려요';
    return Semantics(
      // Said once, not with every second.
      liveRegion: true,
      label: '곧 울려요. $hint',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
        decoration: BoxDecoration(
          color: colors.accentSurface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          spacing: 13,
          children: [
            Icon(Icons.alarm_rounded, size: 26, color: colors.accent),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.3,
                      height: 1.4,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    AppUtils.keepWords(hint),
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One alarm that is still to ring.
class _Coming extends StatelessWidget {
  const _Coming({required this.alarm, required this.now});

  final WakeAlarm alarm;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final at = alarm.ringsAt;
    final more = [
      '예비 ${alarm.backups.length}개',
      if (alarm.mission != null) '미션',
    ].join(' · ');
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 11,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                switch (alarm.kind) {
                  WakeKind.nap => Icons.bed_outlined,
                  _ when at.hour < 8 => Icons.alarm_rounded,
                  _ => Icons.wb_sunny_outlined,
                },
                size: 20,
                color: colors.icon,
              ),
            ),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: DutyWords.clockOf(at),
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        TextSpan(
                          text:
                              '  ${DutyWords.near(at, now)} '
                              '${DutyWords.weekday(at)} ${alarm.label}',
                        ),
                      ],
                    ),
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  Text(
                    more,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
