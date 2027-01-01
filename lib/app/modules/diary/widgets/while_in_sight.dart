import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Shows [child] only as long as the app is in front. The phone keeps a picture
/// of what an app looked like when it was left, for everybody to see who looks
/// for another one.
class WhileInSight extends StatelessWidget {
  const WhileInSight({super.key, required this.child, this.isSecret = true});

  final Widget child;

  /// Whether it has anything to hide just now.
  final bool isSecret;

  @override
  Widget build(BuildContext context) => switch (DiaryLock.current) {
    null => child,
    final lock => Obx(
      () => Visibility.maintain(
        visible: !lock.isOutOfSight.value || !isSecret,
        child: child,
      ),
    ),
  };
}
