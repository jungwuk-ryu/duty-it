import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:flutter/material.dart';

/// One thing about the times that somebody changed, whatever else was changed
/// in the meantime.
typedef TimingChange = DutyTiming Function(DutyTiming timing);

/// How long the way to work and getting ready take, which holds for every
/// duty.
class DutyTimingRows extends StatelessWidget {
  const DutyTimingRows({
    super.key,
    required this.timing,
    required this.onChange,
  });

  final DutyTiming timing;
  final ValueChanged<TimingChange> onChange;

  static String _length(int? minutes) => DutyWords.length(minutes ?? 0);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StepperRow(
        title: '집에서 병원까지',
        value: timing.commuteMinutes,
        words: _length,
        onChanged: (minutes) =>
            onChange((timing) => timing.copyWith(commuteMinutes: minutes)),
      ),
      StepperRow(
        title: '일어나서 준비',
        note: '씻고 먹고 나서기까지',
        value: timing.prepareMinutes,
        words: _length,
        onChanged: (minutes) =>
            onChange((timing) => timing.copyWith(prepareMinutes: minutes)),
      ),
      StepperRow(
        title: '먼저 도착',
        note: '인계 전에 준비하는 시간',
        value: timing.earlyMinutes,
        words: (minutes) => minutes == 0 ? '없음' : _length(minutes),
        max: 120,
        onChanged: (minutes) =>
            onChange((timing) => timing.copyWith(earlyMinutes: minutes)),
      ),
    ],
  );
}
