import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The tabs of the duty space, by the page each leads to.
final dutyTabs = {
  MainViewController.dutyCalendar: MainTab(
    label: '캘린더',
    icon: Assets.icons.calendar.path,
  ),
  MainViewController.dutyFriends: const MainTab(
    label: '함께',
    symbol: Icons.group_outlined,
  ),
  MainViewController.dutyRecords: const MainTab(
    label: '기록',
    symbol: Icons.bar_chart_rounded,
  ),
};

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
    onTap: () => unawaited(DutyAddSheet.show(context, visit: visit())),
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

/// Puts the paint tray in the bar's place while the roster is painted. The one
/// slides away below as the other comes up.
class PaintTraySwitcher extends StatelessWidget {
  const PaintTraySwitcher({super.key, required this.tray, required this.child});

  final Widget tray;
  final Widget child;

  @override
  Widget build(BuildContext context) => Obx(() {
    final painting = Get.find<DutySpaceController>().isPainting.value;
    return AnimatedSwitcher(
      duration: DuoMotion.durationOf(context),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [...previous, ?current],
      ),
      // A slide rather than a fade, which glass does not take well.
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: const Offset(0, 1.4),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
      child: KeyedSubtree(
        key: ValueKey(painting),
        child: painting ? tray : child,
      ),
    );
  });
}
