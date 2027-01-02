import 'package:flutter/material.dart';

/// Tells whether somebody can see what moves at the foot of a calendar. What is
/// left of it under the top bar alone is blurred: no frame is worth drawing
/// the screen for there.
bool isGroundInSight(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return false;
  final top = box.localToGlobal(Offset.zero).dy;
  final bar = MediaQuery.viewPaddingOf(context).top + kToolbarHeight;
  return top < MediaQuery.sizeOf(context).height && top + box.size.height > bar;
}
