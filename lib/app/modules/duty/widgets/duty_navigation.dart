import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// The tabs of the duty space, by the page each leads to.
final dutyTabs = {
  MainViewController.dutyCalendar: MainTab(label: '캘린더', outline: _calendar),
  MainViewController.dutyFriends: MainTab(label: '함께', outline: _people),
  MainViewController.dutyRecords: MainTab(label: '기록', outline: _bars),
};

Path get _calendar => Path()
  ..addRRect(_rounded(3.5, 5, 17, 15.5, 3))
  ..moveTo(3.5, 10)
  ..relativeLineTo(17, 0)
  ..moveTo(8, 3)
  ..relativeLineTo(0, 4)
  ..moveTo(16, 3)
  ..relativeLineTo(0, 4);

Path get _people {
  const head = Radius.circular(3.5);
  const shoulders = Radius.circular(6.5);
  return Path()
    ..addOval(Rect.fromCircle(center: const Offset(9, 8.5), radius: 3.5))
    ..moveTo(2.5, 20)
    ..arcToPoint(const Offset(15.5, 20), radius: shoulders)
    ..moveTo(16, 5.2)
    ..arcToPoint(const Offset(16, 11.8), radius: head)
    ..moveTo(18.5, 14.5)
    ..arcToPoint(const Offset(21.5, 20), radius: shoulders);
}

Path get _bars => Path()
  ..moveTo(4, 20.5)
  ..relativeLineTo(16, 0)
  ..addRRect(_rounded(5.5, 11, 3, 6.5, 1))
  ..addRRect(_rounded(10.5, 5.5, 3, 12, 1))
  ..addRRect(_rounded(15.5, 8.5, 3, 9, 1));

RRect _rounded(double x, double y, double width, double height, double r) =>
    RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, width, height),
      Radius.circular(r),
    );

/// A round glass button as tall as the tab bar beside it.
class DutyRoundButton extends StatelessWidget {
  const DutyRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  static const extent = 56.0;

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      scale: .92,
      onTap: onTap,
      child: DuitGlass(
        style: DuitGlassStyle.bar,
        radius: extent / 2,
        child: SizedBox.square(
          dimension: extent,
          child: Icon(icon, size: 26, color: context.colors.text),
        ),
      ),
    ),
  );
}

/// Adds to the roster, from beside the duty space's tabs.
class DutyAddButton extends StatelessWidget {
  const DutyAddButton({super.key, required this.visit});

  /// Where the assistant opens from.
  final AssistantVisit Function() visit;

  @override
  Widget build(BuildContext context) => DutyRoundButton(
    icon: Icons.add_rounded,
    label: '추가하기',
    onTap: () {
      // A day can be open beside the calendar of a wide window.
      Navigator.of(context).popUntil((route) => route.isFirst);
      unawaited(DutyAddSheet.show(context, visit: visit()));
    },
  );
}

/// Room beside the tab bar for a button that is only there at times. The bar
/// gives way as it opens.
class BarSlot extends StatelessWidget {
  const BarSlot({
    super.key,
    required this.isOpen,
    required this.child,
    this.axis = Axis.horizontal,
    this.isLeading = false,
  });

  final bool isOpen;
  final Axis axis;

  /// Before the bar rather than after it.
  final bool isLeading;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppAnimatedSize(
    duration: DuoMotion.duration,
    alignment: switch (axis) {
      Axis.horizontal =>
        isLeading ? Alignment.centerRight : Alignment.centerLeft,
      Axis.vertical => isLeading ? Alignment.bottomCenter : Alignment.topCenter,
    },
    child: isOpen ? child : const SizedBox.shrink(),
  );
}
