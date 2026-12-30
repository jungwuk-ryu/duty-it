import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';

/// Whom the app is set up for, in the bar on top of its main tabs. A tap
/// changes it.
class DutyRoleChip extends StatelessWidget {
  const DutyRoleChip._(this.role);

  /// Null until somebody has said where they stand. Read it where changes are
  /// listened to.
  static DutyRoleChip? get current =>
      switch (DutyStore.current?.settings.value.role) {
        null => null,
        final role => DutyRoleChip._(role),
      };

  final DutyRole role;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (name, icon) = switch (role) {
      DutyRole.nurse => ('간호사', Icons.person_outline_rounded),
      DutyRole.student => ('간호학생', Icons.school_outlined),
      DutyRole.waiting => ('발령 대기', Icons.schedule_rounded),
    };
    return BarPill(
      label: '지금 상황 $name, 바꾸기',
      onTap: () => unawaited(DutyRoleSheet.show(context, staysHere: true)),
      height: 36,
      leading: DecoratedBox(
        decoration: BoxDecoration(color: colors.text, shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: 26,
          child: Icon(icon, size: 16, color: colors.canvas),
        ),
      ),
      text: TextSpan(text: name),
      trailing: Icon(
        Icons.keyboard_arrow_down_rounded,
        size: 16,
        color: colors.secondaryText,
      ),
    );
  }
}
