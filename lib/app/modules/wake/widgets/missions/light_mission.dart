import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/senses_phone.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter/material.dart';

/// Turns the light on in the room.
class LightMission extends StatefulWidget {
  const LightMission({
    super.key,
    required this.session,
    required this.phone,
    required this.aside,
  });

  final WakeSession session;
  final WakePhone phone;
  final Widget aside;

  @override
  State<LightMission> createState() => _LightMissionState();
}

class _LightMissionState extends State<LightMission> with SensesPhone {
  /// Nobody has to turn on a light in a room as bright as this.
  static const _bright = 50.0;

  /// In lux, once the camera or the sensor has found its feet.
  double? _dark;
  double _now = 0;
  Timer? _settle;
  Timer? _hold;

  @override
  WakePhone get phone => widget.phone;

  @override
  String get sense => 'light';

  /// What counts as a light turned on: many times what it was.
  double get _target => (5 * (_dark ?? 0) + 15).clamp(15, 80).toDouble();

  @override
  void onMissing() =>
      widget.session.askInstead(because: '밝기를 잴 수 없어서 근무로 물어봐요');

  @override
  void onValue(Object value) {
    if (value is! num) return;
    setState(() => _now = value.toDouble());
    if (_dark == null) {
      _settle ??= Timer(const Duration(milliseconds: 1200), _begin);
      return;
    }
    _follow();
  }

  void _begin() {
    if (_now >= _bright) {
      return widget.session.askInstead(because: '방이 벌써 밝아서 근무로 물어봐요');
    }
    setState(() => _dark = _now);
  }

  void _follow() {
    if (widget.session.isWon) return;
    widget.session.advance(_share);
    // The beam of a car that passes is no light turned on.
    if (_now < _target) {
      _hold?.cancel();
      _hold = null;
    } else {
      _hold ??= Timer(const Duration(milliseconds: 900), widget.session.win);
    }
  }

  /// Eyes see light in steps of as many times as much.
  double get _share {
    final dark = _dark;
    if (dark == null) return 0;
    double step(double lux) => math.log(1 + lux);
    return ((step(_now) - step(dark)) / (step(_target) - step(dark)))
        .clamp(0, 1)
        .toDouble();
  }

  @override
  void dispose() {
    _settle?.cancel();
    _hold?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWon = widget.session.isWon;
    final share = isWon ? 1.0 : _share;
    return WakeCard(
      title: '방 불을 켜 주세요',
      note: isWon ? WakeCard.done : '방이 밝아지면 저절로 꺼져요',
      children: [
        Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: WakeColors.tile,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Icon(
                  share > .7
                      ? Icons.lightbulb_rounded
                      : Icons.lightbulb_outline_rounded,
                  size: 30,
                  color: Color.lerp(Colors.white, WakeColors.lamp, share),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isWon
                          ? '밝아졌어요'
                          : share > .35
                          ? '밝아지고 있어요'
                          : '아직 어두워요',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 7),
                    _Track(share: math.max(.08, share)),
                  ],
                ),
              ),
            ],
          ),
        ),
        widget.aside,
      ],
    );
  }
}

class _Track extends StatelessWidget {
  const _Track({required this.share});

  final double share;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(5),
    child: SizedBox(
      height: 10,
      child: ColoredBox(
        color: WakeColors.track,
        child: AnimatedFractionallySizedBox(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.centerLeft,
          widthFactor: share,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: WakeColors.lamp,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ),
      ),
    ),
  );
}
