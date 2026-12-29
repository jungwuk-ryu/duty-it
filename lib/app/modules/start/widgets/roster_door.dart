import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/start/widgets/rise.dart';
import 'package:flutter/material.dart';

/// The way in for somebody who works in shifts, under the sky of the hour as
/// their next duty will be. The letter of today's duty is all it takes.
class RosterDoor extends StatelessWidget {
  const RosterDoor({
    super.key,
    required this.now,
    required this.entrance,
    required this.onOpen,
    required this.onDuty,
  });

  static const radius = 32.0;

  /// The duties everybody has. The others are found inside.
  static final duties = [
    for (final id in const ['D', 'E', 'N', 'O']) DutyType.builtInById[id]!,
  ];

  /// Korea's wall clock.
  final DateTime now;

  /// Brings the letters in, one after the other.
  final Animation<double> entrance;
  final VoidCallback onOpen;
  final ValueChanged<DutyType> onDuty;

  @override
  Widget build(BuildContext context) {
    final sky = DutySky.at(now);
    final ink = sky.ink;
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(radius)),
        boxShadow: [
          BoxShadow(
            color: Color(0x4D0E163C),
            blurRadius: 30,
            spreadRadius: -16,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(
          painter: DutySkyPainter(sky: sky, starsTo: .5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label: '병원에서 일해요, 근무표',
                excludeSemantics: true,
                onTap: onOpen,
                child: Pressable(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 84, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '병원에서 일해요',
                          style: TextStyle(
                            color: ink.withValues(alpha: .84),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text.rich(
                          TextSpan(
                            text: '근무표',
                            children: [
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 1),
                                  child: Icon(
                                    Icons.chevron_right_rounded,
                                    size: 28,
                                    color: ink.withValues(alpha: .7),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          style: TextStyle(
                            color: ink,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.8,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  AppUtils.keepWords(_hint),
                  semanticsLabel: _hint,
                  style: TextStyle(
                    color: ink.withValues(alpha: .84),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: stacksForText(context)
                    ? Column(
                        children: [
                          _row(duties.sublist(0, 2)),
                          const SizedBox(height: _gap),
                          _row(duties.sublist(2)),
                        ],
                      )
                    : _row(duties),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _hint = '오늘 근무를 누르면 바로 시작해요';
  static const _gap = 8.0;

  Widget _row(List<DutyType> types) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _gap,
      children: [
        for (final type in types)
          Expanded(
            child: Rise(
              animation: entrance,
              from: .54 + .05 * duties.indexOf(type),
              to: .84 + .05 * duties.indexOf(type),
              distance: 14,
              scale: .8,
              child: _DutyDoor(type, onTap: () => onDuty(type)),
            ),
          ),
      ],
    ),
  );
}

class _DutyDoor extends StatelessWidget {
  const _DutyDoor(this.type, {required this.onTap});

  final DutyType type;
  final VoidCallback onTap;

  static const _radius = 20.0;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${type.name}, 오늘 근무로 넣고 시작하기',
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      onTap: onTap,
      scale: .93,
      child: DecoratedBox(
        // Night on a night sky is told from it by its edge.
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: DutyFill(
          kind: type.kind,
          radius: _radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DutyLetterText(type, size: 27),
                  const SizedBox(height: 1),
                  Text(
                    type.name,
                    maxLines: 1,
                    style: TextStyle(
                      color: DutyColors.of(context).toneOf(type.kind).ink,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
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
