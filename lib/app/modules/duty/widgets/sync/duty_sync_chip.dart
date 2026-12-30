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
    required this.shorter,
    required this.onTap,
  });

  /// Null while there is nothing to tell. Read it where changes are listened
  /// to.
  static DutySyncChip? of(BuildContext context) {
    final sync = DutySyncService.current;
    if (sync == null) return null;
    if (sync.outage.value case final outage?) {
      final unsent = sync.unsent.value;
      final why = DutySyncWords.outage(outage);
      return DutySyncChip._(
        icon: Icons.cloud_off_rounded,
        text: unsent > 0 ? '$why · 보낼 것 $unsent' : why,
        shorter: why,
        onTap: () => unawaited(OutageSheet.show(context)),
      );
    }
    final met = sync.meeting.value;
    if (met == null) return null;
    return DutySyncChip._(
      icon: Icons.call_merge_rounded,
      text: met.wasElsewhere ? '다른 계정 기록이 있어요' : DutySyncWords.met(met),
      shorter: met.wasElsewhere ? '다른 계정 기록' : '근무표 2개',
      onTap: () => unawaited(DutyMergeSheet.show(context)),
    );
  }

  final IconData icon;
  final String text;

  /// Stands in for [text] on a narrow phone and with large letters.
  final String shorter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BarPill(
    label: '$text, 자세히',
    onTap: onTap,
    leading: Icon(icon, size: 17, color: context.colors.secondaryText),
    leadingInset: 11,
    text: TextSpan(text: text),
    shorter: TextSpan(text: shorter),
  );
}
