import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Somebody in a list, with a line on them. With [isChecked] tapping picks them
/// or lets go of them; without it opens what [onTap] does.
class FriendRow extends StatelessWidget {
  const FriendRow({
    super.key,
    required this.face,
    required this.name,
    this.note,
    this.isChecked,
    this.isExclusive = false,
    this.trailing,
    this.onTap,
    this.spoken,
    this.hint,
  });

  final FriendFace face;
  final String name;
  final String? note;
  final bool? isChecked;

  /// Whether picking one lets go of the others.
  final bool isExclusive;

  /// At the end of the row, before the check.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Added for a screen reader, for what [trailing] shows.
  final String? spoken;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    void tap() {
      if (isChecked != null) HapticFeedback.selectionClick();
      onTap!();
    }

    final row = Semantics(
      container: true,
      button: onTap != null && !isExclusive,
      checked: isExclusive ? null : isChecked,
      enabled: onTap != null,
      label: [name, ?note, ?spoken].join(', '),
      hint: hint,
      excludeSemantics: true,
      onTap: onTap == null ? null : tap,
      child: InkWell(
        onTap: onTap == null ? null : tap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                face,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -.2,
                          height: 1.4,
                        ),
                      ),
                      if (note case final note?)
                        Text(
                          AppUtils.keepWords(note),
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                    ],
                  ),
                ),
                if (trailing case final trailing?) ...[
                  const SizedBox(width: 10),
                  trailing,
                ],
                if (isChecked case final isChecked?) ...[
                  const SizedBox(width: 10),
                  RowCheck(isChecked: isChecked),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return isExclusive
        ? MergeSemantics(
            child: RadioSemantics(isChosen: isChecked ?? false, child: row),
          )
        : row;
  }
}

/// A round box at the end of a row, filled while the row is picked.
class RowCheck extends StatelessWidget {
  const RowCheck({super.key, required this.isChecked});

  final bool isChecked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isChecked ? colors.accent : Colors.transparent,
        border: Border.all(
          color: isChecked ? colors.accent : colors.border,
          width: 1.5,
        ),
      ),
      child: isChecked
          ? Icon(Icons.check_rounded, size: 16, color: colors.canvas)
          : null,
    );
  }
}

/// A heading between the rows of a sheet, with how many there are under it.
class RowsHeading extends StatelessWidget {
  const RowsHeading(this.title, {super.key, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 2),
      child: Semantics(
        header: true,
        child: Text.rich(
          TextSpan(
            text: title,
            children: [
              if (count case final count?)
                TextSpan(
                  text: ' $count',
                  semanticsLabel: ' $count명',
                  style: TextStyle(color: colors.accent),
                ),
            ],
          ),
          style: TextStyle(
            color: colors.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}
