import 'dart:async';

import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/senses_phone.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:duty_it/app/widgets/code_camera.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Has the camera look at the thing once that turns the alarm off from then
/// on.
class WakeThingSheet extends StatefulWidget {
  const WakeThingSheet({super.key, required this.thing});

  static Future<void> show(BuildContext context, WakeThing thing) =>
      ConditionSheet.show(context, (_) => WakeThingSheet(thing: thing));

  final WakeThing thing;

  @override
  State<WakeThingSheet> createState() => _WakeThingSheetState();
}

class _WakeThingSheetState extends State<WakeThingSheet> with SensesPhone {
  final _keeper = WakeKeeper.current!;

  /// What the one that was seen is told by.
  String? _seen;
  bool _isMissing = false;

  /// Nothing was read for a while.
  bool _isHard = false;
  Timer? _patience;

  void _wait() {
    _patience?.cancel();
    _patience = Timer(
      const Duration(seconds: 10),
      () => setState(() => _isHard = true),
    );
  }

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void dispose() {
    _patience?.cancel();
    super.dispose();
  }

  @override
  WakePhone get phone => _keeper.watch.phone;

  @override
  String get sense => 'code';

  @override
  void onMissing() => setState(() => _isMissing = true);

  @override
  void onValue(Object value) {
    if (_seen != null || value is! String) return;
    HapticFeedback.mediumImpact();
    _patience?.cancel();
    setState(() {
      _seen = value;
      _isHard = false;
    });
  }

  void _save() {
    _keeper.saveCode(widget.thing, _seen!);
    // Now it is known whether the camera may be used.
    unawaited(_keeper.look());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.thing.label;
    final isSeen = _seen != null;
    return ConditionSheet(
      title: '$label 등록하기',
      note: isSeen
          ? '이제 이걸 찍어야 꺼져요'
          : _isMissing
          ? '카메라를 쓸 수 없어요'
          : switch (widget.thing) {
              WakeThing.badge => '바코드나 QR을 네모 안에 맞춰 주세요',
              WakeThing.bath => '물건의 바코드를 네모 안에 맞춰 주세요',
              WakeThing.door => '현관에 붙인 뒤에 찍어 주세요',
            },
      footer: isSeen
          ? Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TwoButtons(
                quiet: '다시 찍기',
                onQuiet: () {
                  setState(() => _seen = null);
                  _wait();
                },
                main: '등록하기',
                onMain: _save,
              ),
            )
          : null,
      applyLabel: '설정 열기',
      onApply: _isMissing ? () => unawaited(phone.openSettings('exact')) : null,
      children: [
        if (_isMissing)
          RecordNote(
            '폰 설정에서 듀잇의 카메라를 켜면 $label${KoreanParticle.object(label)} 등록할 수 있어요',
          )
        else
          CodeCamera(
            view: WakePhone.cameraView,
            isOpen: isSensing,
            isFound: isSeen,
          ),
        if (_isHard && !_isMissing)
          Semantics(
            liveRegion: true,
            child: const RecordNote('안 읽히면 다른 물건으로. 평평하고 큰 바코드가 잘 읽혀요'),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}
