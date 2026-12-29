import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:flutter/material.dart';

/// The names over the seven columns of a month.
class DutyWeekdays extends StatelessWidget {
  const DutyWeekdays({super.key, this.isLarge = false});

  /// Over the days of a wide window.
  final bool isLarge;

  static const _names = ['일', '월', '화', '수', '목', '금', '토'];

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (final (index, name) in _names.indexed)
            Expanded(
              child: Text(
                name,
                // As far as the days below grow.
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: DutyGridMetrics.maxScale),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: switch (index) {
                    0 => duty.sunday,
                    6 => duty.saturday,
                    _ => context.colors.muted,
                  },
                  fontSize: isLarge ? 13 : 12,
                  fontWeight: FontWeight.w700,
                  height: isLarge ? 1.7 : 1.8,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
