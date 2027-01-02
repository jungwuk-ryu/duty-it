import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:flutter/material.dart';

/// The first few of several people on a card, each just over the edge of the
/// one before.
class FaceStack extends StatelessWidget {
  const FaceStack({super.key, required this.faces});

  /// Each [size] wide.
  final List<FriendFace> faces;

  static const most = 4;
  static const size = 32.0;
  static const _step = 26.0;
  static const _ring = 2.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: size + 2 * _ring + _step * (faces.length - 1),
      height: size + 2 * _ring,
      child: Stack(
        children: [
          for (final (index, face) in faces.indexed)
            PositionedDirectional(
              start: _step * index,
              child: Container(
                padding: const EdgeInsets.all(_ring),
                decoration: BoxDecoration(
                  color: context.colors.subtleSurface,
                  shape: BoxShape.circle,
                ),
                child: face,
              ),
            ),
        ],
      ),
    ),
  );
}
