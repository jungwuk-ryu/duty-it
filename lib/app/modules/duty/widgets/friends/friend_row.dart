import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:duty_it/gen/fonts.gen.dart';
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
  const RowsHeading(
    this.title, {
    super.key,
    this.count,
    this.isAllPicked = false,
    this.onPickAll,
  });

  final String title;
  final int? count;
  final bool isAllPicked;

  /// Picks everybody under it, or lets go of them when [isAllPicked]. Null
  /// where nobody is picked or a few taps do it.
  final VoidCallback? onPickAll;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final heading = Semantics(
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
    );
    final onPickAll = this.onPickAll;
    return Padding(
      padding: EdgeInsets.only(top: onPickAll == null ? 14 : 6, bottom: 2),
      child: onPickAll == null
          ? heading
          : Row(
              children: [
                Expanded(child: heading),
                PickAllButton(
                  isAllPicked: isAllPicked,
                  of: title,
                  onTap: onPickAll,
                ),
              ],
            ),
    );
  }
}

/// Picks everybody there is, or lets go of them when [isAllPicked].
class PickAllButton extends StatelessWidget {
  const PickAllButton({
    super.key,
    required this.isAllPicked,
    required this.onTap,
    this.of,
  });

  final bool isAllPicked;
  final VoidCallback onTap;

  /// Whom it is about, for a screen reader.
  final String? of;

  @override
  Widget build(BuildContext context) {
    final label = isAllPicked ? '모두 빼기' : '모두 고르기';
    return TextButton(
      onPressed: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      style: TextButton.styleFrom(
        foregroundColor: context.colors.text,
        minimumSize: const Size(48, 36),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(label, semanticsLabel: [?of, label].join(' ')),
    );
  }
}
