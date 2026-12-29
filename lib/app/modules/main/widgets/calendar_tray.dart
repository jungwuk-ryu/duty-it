import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Puts the tools in the bar's place while a calendar is painted or decorated.
/// The one slides away below as the other comes up.
class CalendarTraySwitcher extends StatelessWidget {
  const CalendarTraySwitcher({
    super.key,
    required this.child,
    this.margin = EdgeInsets.zero,
  });

  final Widget child;

  /// What else than the calendar there is at the sides, in a wide window.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Obx(() {
    final tray = Get.find<DutySpaceController>().isPainting.value
        ? const PaintTray()
        : DecorController.current?.isOn.value ?? false
        ? const DecorTray()
        : null;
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
        // Halfway below the screen a bar has lost what is in it.
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) =>
              ExcludeSemantics(excluding: !animation.isCompleted, child: child),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(tray.runtimeType),
        child: tray == null
            ? child
            : Padding(
                padding: margin,
                child: _Tray(child: tray),
              ),
      ),
    );
  });
}

/// The room a tray keeps from the screen's edges, and from the keyboard.
class _Tray extends StatelessWidget {
  const _Tray({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      // The bar at the foot of a page stays under the keyboard by itself.
      padding: EdgeInsets.fromLTRB(
        10,
        6,
        10,
        8 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: child,
    ),
  );
}
