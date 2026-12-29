import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Puts the tools in the bar's place while a calendar is painted or decorated.
/// The one slides away below as the other comes up. Where the calendar has a
/// column beside it, the tools to decorate it with go there: [CalendarPane].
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
        : !(DecorController.current?.isOn.value ?? false) ||
              AdaptiveLayout.hasColumn(context)
        ? null
        : const DecorTray();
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

/// The [page] with the tools over its right side while its calendar is being
/// decorated, where that has a column there.
class CalendarPane extends StatelessWidget {
  const CalendarPane({super.key, required this.isTyping, required this.page});

  final bool isTyping;
  final Widget page;

  /// How far it comes in from the right.
  static const _way = 60.0;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      page,
      if (DecorController.current case final decor?
          when AdaptiveLayout.hasColumn(context))
        Positioned(
          top: 0,
          right: 0,
          bottom: 0,
          width: SheetColumn.width,
          child: Obx(
            () => AnimatedSwitcher(
              duration: DuoMotion.durationOf(context),
              switchInCurve: DuoMotion.curve,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => AnimatedBuilder(
                animation: animation,
                builder: (context, child) => IgnorePointer(
                  ignoring: !animation.isForwardOrCompleted,
                  child: ExcludeSemantics(
                    excluding: !animation.isCompleted,
                    child: Transform.translate(
                      offset: Offset(_way * (1 - animation.value), 0),
                      child: child,
                    ),
                  ),
                ),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: decor.isOn.value
                  ? Padding(
                      padding: SheetColumn.marginIn(
                        MediaQuery.paddingOf(context),
                      ),
                      child: DecorPane(isTyping: isTyping),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
    ],
  );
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
