import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/plans/widgets/plan_sheet.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Leads to writing an appointment down for the [day] one looks at.
class AddPlanButton extends StatelessWidget {
  const AddPlanButton({super.key, required this.day}) : _isLabeled = true;

  /// The sign alone, for beside a title that names the day.
  const AddPlanButton.sign({super.key, required this.day}) : _isLabeled = false;

  final DateTime day;
  final bool _isLabeled;

  static const _label = '일정 넣기';

  @override
  Widget build(BuildContext context) {
    if (PlanBook.current == null) return const SizedBox.shrink();
    final colors = context.colors;
    void open() => unawaited(PlanSheet.add(Navigator.of(context).context, day));
    return _isLabeled
        ? TextButton.icon(
            onPressed: open,
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text(_label),
            style: TextButton.styleFrom(
              foregroundColor: colors.text,
              alignment: Alignment.centerLeft,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.only(right: 12),
              textStyle: const TextStyle(
                // A button's own style replaces the theme's font.
                fontFamily: FontFamily.pretendard,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        : IconButton(
            tooltip: _label,
            onPressed: open,
            icon: Icon(Icons.add_rounded, size: 24, color: colors.text),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          );
  }
}
