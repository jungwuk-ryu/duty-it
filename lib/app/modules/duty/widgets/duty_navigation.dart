import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/line_icon.dart';
import 'package:flutter/material.dart';

/// The tabs of the duty space, by the page each leads to.
final dutyTabs = {
  MainViewController.dutyCalendar: MainTab(
    label: '캘린더',
    icon: LineIcons.calendar,
  ),
  MainViewController.dutyFriends: MainTab(label: '함께', icon: LineIcons.people),
  MainViewController.dutyRecords: MainTab(label: '기록', icon: LineIcons.bars),
};

/// A round glass button as tall as the tab bar beside it.
class DutyRoundButton extends StatelessWidget {
  const DutyRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.extent = MainTabBar.extent,
  });

  /// Drawn with a [LineIcon].
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  /// Smaller where a side bar is.
  final double extent;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      scale: .96,
      onTap: onTap,
      child: DuitGlass(
        style: DuitGlassStyle.bar,
        radius: extent / 2,
        child: SizedBox.square(
          dimension: extent,
          child: Center(
            child: IconTheme.merge(
              data: IconThemeData(color: context.colors.text),
              child: icon,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Adds to the roster, from beside the duty space's tabs.
class DutyAddButton extends StatelessWidget {
  const DutyAddButton({
    super.key,
    required this.visit,
    this.extent = MainTabBar.extent,
  });

  /// Where the assistant opens from.
  final AssistantVisit Function() visit;
  final double extent;

  @override
  Widget build(BuildContext context) => DutyRoundButton(
    icon: LineIcon(LineIcons.plus, size: 28, width: 2.2),
    label: '추가하기',
    extent: extent,
    onTap: () {
      // A day can be open beside the calendar of a wide window.
      Navigator.of(context).popUntil((route) => route.isFirst);
      unawaited(DutyAddSheet.show(context, visit: visit()));
    },
  );
}

/// Room beside the tab bar for a button that is only there at times. The
/// button grows and shrinks with it, so that neither is ever empty.
class BarSlot extends StatelessWidget {
  const BarSlot({
    super.key,
    required this.isOpen,
    required this.child,
    this.axis = Axis.horizontal,
  });

  final bool isOpen;
  final Axis axis;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: isOpen ? 1 : 0),
    duration: DuoMotion.durationOf(context),
    curve: Curves.easeOutCubic,
    child: IgnorePointer(
      ignoring: !isOpen,
      child: ExcludeSemantics(excluding: !isOpen, child: child),
    ),
    builder: (context, room, child) => room == 0
        ? const SizedBox.shrink()
        : Align(
            widthFactor: axis == Axis.horizontal ? room : 1,
            heightFactor: axis == Axis.vertical ? room : 1,
            child: Transform.scale(scale: room, child: child),
          ),
  );
}
