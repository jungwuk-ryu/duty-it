import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/wake/widgets/mission_words.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// One alarm under the sky of the hour it rings at, with how that time came
/// about. The sky goes where the alarm is turned off.
class WakeAlarmCard extends StatelessWidget {
  const WakeAlarmCard({
    super.key,
    required this.alarm,
    required this.now,
    required this.heading,
    required this.isLit,
    required this.foot,
    this.mission,
  });

  final WakeAlarm alarm;
  final DateTime now;

  /// What it is to the person: the next one, or one they looked for.
  final String heading;
  final bool isLit;

  /// What has to be done to turn it off, as far as that is known here.
  final WakeMission? mission;

  /// What can be done about it, on the [DutySky] or, once that is gone, on
  /// gray.
  final Widget Function(BuildContext context, DutySky? sky) foot;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sky = DutySky.at(alarm.ringsAt);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: TweenAnimationBuilder(
        tween: Tween<double>(end: isLit ? 1 : 0),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        builder: (context, light, _) {
          final ink = Color.lerp(colors.secondaryText, sky.ink, light)!;
          return Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: colors.mutedSurface)),
              if (light > 0)
                Positioned.fill(
                  child: Opacity(
                    opacity: light,
                    child: CustomPaint(
                      painter: DutySkyPainter(sky: sky, starsTo: .5),
                    ),
                  ),
                ),
              Material(
                type: MaterialType.transparency,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: ink,
                    fontFamily: FontFamily.pretendard,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  child: IconTheme.merge(
                    data: IconThemeData(color: ink),
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.6,
                      child: _body(context, ink, isLit ? sky : null),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context, Color ink, DutySky? sky) {
    final quiet = ink.withValues(alpha: ink.a * .86);
    final why = [?alarm.hard?.words, ?mission?.label].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$heading · ${_when(alarm.ringsAt)}',
                  style: TextStyle(
                    color: quiet,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    Text(
                      DutyWords.clockOf(alarm.ringsAt),
                      style: const TextStyle(
                        fontSize: 46,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.8,
                        height: 1.12,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Text(
                        alarm.label,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.3,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                WakeWay(alarm: alarm, ink: ink, track: sky?.track),
                if (why.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 7,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            mission?.icon ?? Icons.bolt_rounded,
                            size: 16,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            AppUtils.keepWords(why),
                            semanticsLabel: why,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          foot(context, sky),
        ],
      ),
    );
  }

  /// `내일 (수)`, `12월 30일 (수)`.
  String _when(DateTime time) =>
      '${DutyWords.near(time, now)} ${DutyWords.weekday(time)}';
}

/// From getting up to the start of the duty, or from a night to getting up:
/// what lies between, to scale as far as the words have room.
class WakeWay extends StatelessWidget {
  const WakeWay({
    super.key,
    required this.alarm,
    required this.ink,
    this.track,
  });

  final WakeAlarm alarm;
  final Color ink;
  final Color? track;

  static const _nap = Duration(minutes: 90);
  static const _wayHome = Duration(minutes: 60);

  List<({DateTime at, String name, bool isAlarm})> get _stops {
    final shift = alarm.shift;
    final up = (at: alarm.ringsAt, name: '기상', isAlarm: true);
    return switch (alarm.kind) {
      WakeKind.wake => [
        up,
        if (alarm.leavesAt case final leaves?)
          (at: leaves, name: '출발', isAlarm: false),
        (at: shift.start, name: '시작', isAlarm: false),
      ],
      WakeKind.nap => [
        (at: alarm.ringsAt.subtract(_nap), name: '낮잠', isAlarm: false),
        up,
        (
          at: alarm.leavesAt ?? shift.start,
          name: alarm.leavesAt == null ? '시작' : '출발',
          isAlarm: false,
        ),
      ],
      WakeKind.afterNight => [
        (at: shift.end, name: '퇴근', isAlarm: false),
        (at: shift.end.add(_wayHome), name: '잠', isAlarm: false),
        up,
      ],
    };
  }

  static String _name(({DateTime at, String name, bool isAlarm}) stop) =>
      stop.isAlarm ? stop.name : '${DutyWords.clockOf(stop.at)} ${stop.name}';

  @override
  Widget build(BuildContext context) {
    final stops = _stops;
    final quiet = ink.withValues(alpha: ink.a * .86);
    final words = TextStyle(
      color: quiet,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    if (stacksForText(context)) {
      return Text(
        AppUtils.keepWords(
          stops.where((stop) => !stop.isAlarm).map(_name).join(' · '),
        ),
        style: words,
      );
    }
    final whole = stops.last.at.difference(stops.first.at).inMinutes;
    // Three names need a third of the width each.
    double placeOf(int index) => index == 0 || whole <= 0
        ? 0
        : index == stops.length - 1
        ? 1
        : (stops[index].at.difference(stops.first.at).inMinutes / whole)
              .clamp(.36, .64)
              .toDouble();
    final places = [for (var i = 0; i < stops.length; i++) placeOf(i)];
    Alignment at(double place) => Alignment(2 * place - 1, 0);
    final line = track ?? ink.withValues(alpha: ink.a * .18);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Stack(
            children: [
              for (var i = 1; i < stops.length; i++)
                Align(
                  alignment: at((places[i - 1] + places[i]) / 2),
                  child: Text(
                    DutyWords.length(
                      stops[i].at.difference(stops[i - 1].at).inMinutes,
                    ),
                    style: words.copyWith(fontSize: 11.5),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        SizedBox(
          height: 12,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 4,
                decoration: BoxDecoration(
                  color: line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              for (final (index, stop) in stops.indexed)
                Align(
                  alignment: at(places[index]),
                  child: Container(
                    width: stop.isAlarm ? 12 : 8,
                    height: stop.isAlarm ? 12 : 8,
                    decoration: BoxDecoration(
                      color: stop.isAlarm ? ink : quiet,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Stack(
          children: [
            for (final (index, stop) in stops.indexed)
              Align(
                alignment: at(places[index]),
                child: Text(_name(stop), style: words),
              ),
          ],
        ),
      ],
    );
  }
}
