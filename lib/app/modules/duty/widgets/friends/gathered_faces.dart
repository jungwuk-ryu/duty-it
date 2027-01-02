import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:flutter/material.dart';

/// Those who are about to be friends, as they come in.
class GatheredFaces extends StatelessWidget {
  const GatheredFaces({
    super.key,
    required this.members,
    this.isWaiting = false,
    this.asksMyName = false,
    this.onRemove,
  });

  final List<FriendRoomMember> members;

  /// Whether there is a place for the next one.
  final bool isWaiting;

  /// Whether I have not said yet what the others are to call me.
  final bool asksMyName;
  final ValueChanged<FriendRoomMember>? onRemove;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    liveRegion: true,
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 2,
      runSpacing: 10,
      children: [
        for (final member in members)
          _Person(
            key: ValueKey(member.id),
            name: !member.isMe
                ? member.name
                : asksMyName
                ? '이름 정하기'
                : '나',
            onTap: member.isMe && asksMyName
                ? () => unawaited(MyNameSheet.show(context))
                : null,
            face: member.isMe
                ? const FriendFace.me(size: 48)
                : FriendFace(name: member.name, size: 48),
            onRemove: member.isMe || onRemove == null
                ? null
                : () => onRemove!(member),
          ),
        if (isWaiting) const _Person(name: '대기 중', face: _NextOne()),
      ],
    ),
  );
}

class _Person extends StatelessWidget {
  const _Person({
    super.key,
    required this.name,
    required this.face,
    this.onTap,
    this.onRemove,
  });

  final String name;
  final Widget face;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TweenAnimationBuilder(
      tween: Tween<double>(begin: .4, end: 1),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 74 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 72,
                height: 54,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    face,
                    if (onRemove case final onRemove?)
                      Positioned(
                        top: -8,
                        right: -8,
                        child: IconButton(
                          tooltip: '$name님 내보내기',
                          onPressed: onRemove,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          icon: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: colors.border),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: colors.secondaryText,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: onTap == null ? colors.text : colors.accent,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The place of whoever comes next.
class _NextOne extends StatelessWidget {
  const _NextOne();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashesPainter(context.colors.text.withValues(alpha: .3)),
    child: SizedBox.square(
      dimension: 48,
      child: Icon(
        Icons.add_rounded,
        size: 20,
        color: context.colors.secondaryText,
      ),
    ),
  );
}

class _DashesPainter extends CustomPainter {
  const _DashesPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 14;
    const step = 2 * 3.141592653589793 / count;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color;
    for (var i = 0; i < count; i++) {
      canvas.drawArc(
        (Offset.zero & size).deflate(1),
        i * step,
        step * .5,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashesPainter oldDelegate) => oldDelegate.color != color;
}
