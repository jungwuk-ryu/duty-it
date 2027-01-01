import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:flutter/material.dart';

/// The next duty in the bar on top, while its card is out of sight.
class NextDutyChip extends StatelessWidget {
  const NextDutyChip({
    super.key,
    required this.now,
    required this.state,
    required this.onTap,
  });

  final DateTime now;
  final DutyNow state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final minutes = state.minutesLeft(now);
    final type = state.current?.type ?? state.next?.type;
    final left = minutes == null
        ? null
        : DutyWords.countdown(minutes)
              .map((part) => '${part.$1}${part.$2}')
              .join(' ');
    // The bar has little room: "출발까지 6시간 40분" is said as "출발 6시간 40분".
    final about = left == null
        ? null
        : switch (state.countdownLabel) {
            '다음 근무까지' => '근무까지',
            final label => label?.replaceFirst('까지', ''),
          };
    final spoken = left == null ? '근무표 넣기' : '${state.countdownLabel} $left';
    return BarPill(
      label: '${type == null ? '' : '${type.name}, '}$spoken, 맨 위로',
      onTap: onTap,
      leading: type == null ? null : DutyTile(type, size: 24, radius: 12),
      text: TextSpan(
        children: [
          if (about != null)
            TextSpan(
              text: '$about ',
              style: TextStyle(
                color: context.colors.secondaryText,
                fontWeight: FontWeight.w600,
              ),
            ),
          TextSpan(text: left ?? spoken),
        ],
      ),
    );
  }
}
