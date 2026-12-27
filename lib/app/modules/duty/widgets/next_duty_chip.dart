import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_now.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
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

  /// Narrower than this there would be nothing to read on it.
  static const _leastWidth = 84.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < _leastWidth
        ? const SizedBox.shrink()
        : _chip(context),
  );

  Widget _chip(BuildContext context) {
    final colors = context.colors;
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
    return Semantics(
      button: true,
      label: '${type == null ? '' : '${type.name}, '}$spoken, 맨 위로',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 34,
          padding: EdgeInsets.fromLTRB(type == null ? 12 : 5, 0, 11, 0),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (type != null) DutyTile(type, size: 24, radius: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (about != null)
                          TextSpan(
                            text: '$about ',
                            style: TextStyle(
                              color: colors.secondaryText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        TextSpan(text: left ?? spoken),
                      ],
                    ),
                    maxLines: 1,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      height: 1.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
