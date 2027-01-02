import 'dart:async';

import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/senses_phone.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:duty_it/app/widgets/code_camera.dart';
import 'package:flutter/material.dart';

/// Holds something before the camera that lies far from the bed.
class ScanMission extends StatefulWidget {
  const ScanMission({
    super.key,
    required this.session,
    required this.phone,
    required this.aside,
  });

  final WakeSession session;
  final WakePhone phone;
  final Widget aside;

  @override
  State<ScanMission> createState() => _ScanMissionState();
}

class _ScanMissionState extends State<ScanMission> with SensesPhone {
  bool _isOther = false;

  /// It was held before the camera for long enough. Nobody has to stand in the
  /// bathroom over a code that cannot be read.
  bool _isHard = false;
  late final Timer _patience = Timer(
    const Duration(seconds: 15),
    () => setState(() => _isHard = true),
  );

  @override
  void initState() {
    super.initState();
    _patience;
  }

  @override
  void dispose() {
    _patience.cancel();
    super.dispose();
  }

  @override
  WakePhone get phone => widget.phone;

  @override
  String get sense => 'code';

  @override
  String? get known => widget.session.call?.page.code;

  @override
  void onMissing() =>
      widget.session.askInstead(because: '카메라를 쓸 수 없어서 근무로 물어봐요');

  @override
  void onValue(Object value) {
    if (widget.session.isWon) return;
    // Without one to look for, the phone tells what the code is told by.
    if (value == true || known == null && value is String) {
      return widget.session.win();
    }
    widget.session.touch();
    if (!_isOther) setState(() => _isOther = true);
  }

  @override
  Widget build(BuildContext context) {
    final isWon = widget.session.isWon;
    final thing = widget.session.call?.page.thing ?? WakeThing.badge;
    return WakeCard(
      title: switch (thing) {
        WakeThing.badge => '사원증을 맞춰 주세요',
        WakeThing.bath => '욕실 물건의 바코드를 맞춰 주세요',
        WakeThing.door => '현관 QR을 맞춰 주세요',
      },
      note: isWon
          ? WakeCard.done
          : _isOther
          ? '등록해 둔 것과 달라요'
          : thing == WakeThing.badge
          ? '손에 든 김에 가방에 넣어요'
          : '어두우면 불을 켜고 비춰 주세요',
      noteColor: _isOther && !isWon ? WakeColors.wrong : WakeColors.quiet,
      children: [
        const SizedBox(height: 14),
        CodeCamera(
          view: WakePhone.cameraView,
          isOpen: isSensing,
          isFound: isWon,
        ),
        if (_isHard && !isWon)
          WakeAsides(
            children: [
              WakeAside(
                label: '안 읽히면 근무 고르기로 끄기',
                onTap: () =>
                    widget.session.askInstead(because: '오늘 근무를 맞히면 꺼져요'),
              ),
            ],
          ),
        widget.aside,
      ],
    );
  }
}
