import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:flutter/material.dart';

/// Somebody of the ward by name, small enough for a whole shift side by side.
class WardPill extends StatelessWidget {
  const WardPill(
    this.name, {
    super.key,
    this.isMe = false,
    this.isMissing = false,
    this.hint = _usualHint,
    this.onTap,
  });

  /// [person] as I, the member [me], see them.
  WardPill.of(WardPerson person, {super.key, required int me, this.onTap})
    : name = person.memberId == me ? '나' : person.name,
      isMe = person.memberId == me,
      isMissing = !person.hasJoined,
      hint = _usualHint;

  static const _usualHint = '한 달 근무 보기';

  final String name;
  final bool isMe;

  /// They did not come in yet: a letter of the name is covered.
  final bool isMissing;

  /// What a tap brings, for who cannot see it.
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      button: onTap != null,
      label: isMissing ? '$name, 아직 안 들어왔어요' : name,
      hint: onTap == null ? null : hint,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: isMe
            ? colors.text
            : isMissing
            ? Colors.transparent
            : colors.mutedSurface,
        shape: StadiumBorder(
          side: isMissing ? BorderSide(color: colors.border) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isMe
                    ? colors.canvas
                    : isMissing
                    ? colors.muted
                    : colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                letterSpacing: -.2,
                height: 1.4,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
