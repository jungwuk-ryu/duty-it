import 'dart:math' as math;

import 'package:duty_it/app/core/wake/step_counter.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/senses_phone.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter/material.dart';

/// Walks thirty steps with the phone in the hand.
class WalkMission extends StatefulWidget {
  const WalkMission({
    super.key,
    required this.session,
    required this.phone,
    required this.aside,
  });

  final WakeSession session;
  final WakePhone phone;
  final Widget aside;

  @override
  State<WalkMission> createState() => _WalkMissionState();
}

class _WalkMissionState extends State<WalkMission> with SensesPhone {
  static const _goal = 30;

  final _counter = StepCounter();
  late final DateTime _began = widget.session.now;
  int _steps = 0;

  @override
  WakePhone get phone => widget.phone;

  @override
  String get sense => 'motion';

  @override
  void onMissing() =>
      widget.session.askInstead(because: '걸음을 셀 수 없어서 근무로 물어봐요');

  @override
  void onValue(Object value) {
    if (value is! num || widget.session.isWon) return;
    _counter.add(value.toDouble(), widget.session.now.difference(_began));
    final steps = math.min(_goal, _counter.steps);
    if (steps == _steps) return;
    setState(() => _steps = steps);
    widget.session.advance(steps / _goal);
    if (steps == _goal) widget.session.win();
  }

  @override
  Widget build(BuildContext context) => WakeCard(
    title: '서른 걸음만 걸어요',
    note: widget.session.isWon ? WakeCard.done : '폰을 손에 들고 방을 한 바퀴 돌아요',
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 14, 0, 4),
        child: Center(
          child: Semantics(
            label: '$_goal걸음 가운데 $_steps걸음',
            excludeSemantics: true,
            child: SizedBox.square(
              // Low enough for the dog behind it to be seen waking.
              dimension: 132,
              child: TweenAnimationBuilder(
                tween: Tween<double>(end: _steps / _goal),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                builder: (context, share, child) =>
                    CustomPaint(painter: _RingPainter(share), child: child),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$_steps',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.6,
                        height: 1,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '/ $_goal걸음',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: WakeColors.quiet,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      widget.aside,
    ],
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - 11) / 2,
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(ring, line..color = WakeColors.track);
    if (share > 0) {
      canvas.drawArc(
        ring,
        -math.pi / 2,
        2 * math.pi * share,
        false,
        line..color = WakeColors.lamp,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.share != share;
}
