import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_merge_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/outage_sheet.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:flutter/material.dart';

/// Tells in the bar on top that the account cannot be reached, or that it has
/// another roster. The calendar under it goes on as ever.
class DutySyncChip extends StatelessWidget {
  const DutySyncChip._({
    required this.icon,
    required this.text,
    required this.onTap,
  });

  /// Null while there is nothing to tell. Read it where changes are listened
  /// to.
  static DutySyncChip? of(BuildContext context) {
    final sync = DutySyncService.current;
    if (sync == null) return null;
    if (sync.outage.value case final outage?) {
      final unsent = sync.unsent.value;
      return DutySyncChip._(
        icon: Icons.cloud_off_rounded,
        text: [
          DutySyncWords.outage(outage),
          if (unsent > 0) '보낼 것 $unsent',
        ].join(' · '),
        onTap: () => unawaited(OutageSheet.show(context)),
      );
    }
    if (sync.meeting.value == null) return null;
    return DutySyncChip._(
      icon: Icons.call_merge_rounded,
      text: '근무표가 두 개예요',
      onTap: () => unawaited(DutyMergeSheet.show(context)),
    );
  }

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BarPill(
    label: '$text, 자세히',
    onTap: onTap,
    leading: Icon(icon, size: 17, color: context.colors.secondaryText),
    leadingInset: 11,
    text: TextSpan(text: text),
  );
}
