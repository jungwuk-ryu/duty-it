import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';

/// Whether there is time together, and what to do with it.
class TimeTogetherCard extends StatelessWidget {
  const TimeTogetherCard({
    super.key,
    required this.title,
    this.eyebrow,
    this.note,
    this.isFound = true,
    this.action,
    this.onAction,
  });

  final String title;
  final String? eyebrow;
  final String? note;

  /// There is some. Otherwise it stands back.
  final bool isFound;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final stacks = stacksForText(context);
    final words = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow case final eyebrow?)
            Text(
              eyebrow,
              style: TextStyle(
                color: isFound ? duty.ok : colors.secondaryText,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          Text(
            AppUtils.keepWords(title),
            semanticsLabel: title,
            style: TextStyle(
              color: colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.45,
            ),
          ),
          if (note case final note?)
            Text(
              AppUtils.keepWords(note),
              semanticsLabel: note,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                height: 1.5,
              ),
            ),
        ],
      ),
    );
    final button = switch (action) {
      final action? => AppNormalButton(
        text: action,
        width: stacks ? double.infinity : 96,
        onTap: onAction!,
      ),
      null => null,
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isFound ? duty.okSurface : colors.mutedSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: stacks
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [words, ?button],
            )
          : Row(
              spacing: 12,
              children: [
                Expanded(child: words),
                ?button,
              ],
            ),
    );
  }
}
