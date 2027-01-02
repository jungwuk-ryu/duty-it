import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_entry.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_app_bar.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_navigation.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/job/widgets/job_app_bar.dart';
import 'package:duty_it/app/modules/main/widgets/calendar_tray.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/end_drawer.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/bottom_bar_safe_area.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/line_icon.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/main_view_controller.dart';

class MainView extends GetView<MainViewController> {
  const MainView({super.key});

  /// Of the places beside the page in a wide window, with the room around.
  static const _railWidth = 94.0;

  /// Over and under what stands on a side, and between its parts.
  static const _sideAir = 8.0;

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final media = MediaQuery.of(context);
    final edge =
        layout.verticalBarEdge ??
        (AdaptiveLayout.useNavigationRail(media.size) ? 'left' : null);
    final hasSideBar = edge != null;
    final sideWidth = layout.verticalBarEdge != null
        ? layout.sideBarWidth(media)
        : _railWidth;
    final controlsTop = layout.sideControlsTop(media);
    final fold = layout
        .withContentBounds(Offset.zero & media.size)
        .verticalFold;
    final main = DuitSidebar(
      key: controller.sidebarKey,
      menu: const EndDrawer(),
      child: Scaffold(
        key: controller.scaffoldKey,
        backgroundColor: context.colors.canvas,
        extendBody: true,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final bounds = Rect.fromLTRB(
              edge == 'left' ? sideWidth : media.padding.left,
              media.padding.top,
              constraints.maxWidth -
                  (edge == 'right' ? sideWidth : media.padding.right),
              constraints.maxHeight - media.padding.bottom,
            );
            return SafeArea(
              left: edge != 'left',
              right: edge != 'right',
              // Feeds apply their own insets, so their lists run on to the
              // screen's edges: the top one in a pinned app bar, under which
              // the list scrolls past the status bar, and the bottom one after
              // the last item, behind the system gesture area.
              top: false,
              bottom: false,
              child: Row(
                children: [
                  if (edge == 'left')
                    _sideNavigation(
                      sideWidth,
                      controlsTop,
                      media.padding.bottom,
                      showActions: layout.verticalBarEdge != null,
                    ),
                  Expanded(
                    key: const ValueKey('main-content'),
                    child: DuoLayoutScope(
                      data: layout.withContentBounds(bounds),
                      child: CalendarPane(
                        isTyping: media.viewInsets.bottom > 0,
                        page: DuoPostureTransition(
                          child: Obx(
                            () => AnimatedSwitcher(
                              duration:
                                  media.disableAnimations ||
                                      media.accessibleNavigation
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
                              transitionBuilder: (child, animation) {
                                return FadeTransition(
                                  opacity: animation,
                                  // The glass on a page is to find its
                                  // background behind it while it fades.
                                  child: ColoredBox(
                                    color: context.colors.canvas,
                                    child: ScaleTransition(
                                      scale: Tween<double>(
                                        begin: 0.99,
                                        end: 1.0,
                                      ).animate(animation),
                                      child: child,
                                    ),
                                  ),
                                );
                              },
                              child: KeyedSubtree(
                                key: ValueKey(controller.pageIndex.value),
                                child: controller
                                    .pages[controller.pageIndex.value],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (edge == 'right')
                    _sideNavigation(
                      sideWidth,
                      controlsTop,
                      media.padding.bottom,
                      showActions: layout.verticalBarEdge != null,
                    ),
                ],
              ),
            );
          },
        ),
        // Points out the assistant's button the first time, just above it.
        floatingActionButton: hasSideBar
            ? null
            : Obx(
                () => controller.isInDutySpace || CalendarGuide.isOn
                    ? const SizedBox.shrink()
                    : AssistantCoachSlot(visit: _assistantVisit),
              ),
        bottomNavigationBar: hasSideBar
            // As high as what it keeps the lists clear of without it.
            ? CalendarTraySwitcher(
                margin: EdgeInsets.only(
                  // Across the fold from the calendar.
                  left: fold?.right ?? (edge == 'left' ? sideWidth : 0),
                  right:
                      (edge == 'right' ? sideWidth : 0) +
                      (AdaptiveLayout.hasColumn(context)
                          ? SheetColumn.width
                          : 0),
                ),
                child: SizedBox(height: media.padding.bottom),
              )
            : Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _PageFade(),
                  ),
                  BottomBarSafeArea(
                    child: CalendarTraySwitcher(child: _bottomBar()),
                  ),
                ],
              ),
      ),
    );
    final space = Get.find<DutySpaceController>();
    final decor = DecorController.current;
    return Obx(() {
      final painting = space.isPainting.value;
      final decorating = decor?.isOn.value ?? false;
      final isGuided = CalendarGuide.isOn;
      return PopScope(
        canPop:
            !painting &&
            !decorating &&
            !isGuided &&
            !controller.canGoBackInDuty,
        onPopInvokedWithResult: (didPop, _) {
          // The menu closes first, by itself.
          if (didPop || (controller.sidebarKey.currentState?.isOpen ?? false)) {
            return;
          }
          if (isGuided) {
            CalendarGuide.current!.end();
          } else if (decorating) {
            decor!.goBack();
          } else if (painting) {
            space.stopPainting();
          } else {
            controller.leaveDutySpace();
          }
        },
        child: SheetRoom(
          left: edge == 'left' && layout.verticalBarEdge == null
              ? sideWidth
              : 0,
          child: main,
        ),
      );
    });
  }

  /// The tabs, with the assistant beside them. In the duty space they give way
  /// to its own, between the way back and what can be added.
  Widget _bottomBar() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
    child: DuitGlassGroup(
      child: Obx(() {
        final inDuty = controller.isInDutySpace;
        return Row(
          children: [
            BarSlot(
              isOpen: inDuty,
              child: Padding(
                padding: const EdgeInsets.only(right: MainTabBar.gap),
                child: _backButton(),
              ),
            ),
            Expanded(child: inDuty ? _dutyTabs() : _tabs(Axis.horizontal)),
            BarSlot(
              isOpen: inDuty,
              child: Padding(
                padding: const EdgeInsets.only(left: MainTabBar.gap),
                child: DutyAddButton(visit: _assistantVisit),
              ),
            ),
            BarSlot(
              isOpen: !inDuty,
              child: AssistantEntrySlot(visit: _assistantVisit),
            ),
          ],
        );
      }),
    ),
  );

  Widget _backButton({double extent = MainTabBar.extent}) => DutyRoundButton(
    icon: LineIcon(LineIcons.back, width: 2.1),
    label: '행사와 채용으로 돌아가기',
    onTap: controller.leaveDutySpace,
    extent: extent,
  );

  /// Out of a sheet as well, which can stand beside the calendar meanwhile.
  void _go(int page) {
    Get.until((route) => route.isFirst);
    controller.changeTab(page);
  }

  Widget _tabs(Axis axis) => MainTabBar(
    axis: axis,
    // The duty space is behind the calendar.
    selectedIndex: math.min(
      controller.pageIndex.value,
      MainViewController.calendar,
    ),
    onSelected: _go,
  );

  Widget _dutyTabs([Axis axis = Axis.horizontal]) {
    final pages = controller.dutyPages;
    return MainTabBar(
      axis: axis,
      tabs: [for (final page in pages) dutyTabs[page]!],
      selectedIndex: math.max(0, pages.indexOf(controller.pageIndex.value)),
      onSelected: (index) => _go(pages[index]),
    );
  }

  /// Every place at once, where a side has room for them. A nurse's own come
  /// after a line instead of in turn with the others.
  Widget _places(int page) {
    if (!controller.isNurse) return _tabs(Axis.vertical);
    const first = MainViewController.calendar;
    final pages = controller.dutyPages;
    return MainTabBar(
      axis: Axis.vertical,
      tabs: [
        ...mainTabs.take(first),
        for (final page in pages) dutyTabs[page]!,
      ],
      secondGroup: first,
      selectedIndex: page < first
          ? page
          : first + math.max(0, pages.indexOf(page)),
      onSelected: (index) => _go(index < first ? index : pages[index - first]),
    );
  }

  /// Where the assistant opens from on the main screen: the tab showing.
  AssistantVisit _assistantVisit() {
    switch (controller.pageIndex.value) {
      case 0:
        final volunteers =
            Get.isRegistered<HomeViewController>() &&
            Get.find<HomeViewController>().feed == HomeFeed.volunteer;
        return AssistantVisit(screen: volunteers ? 'VOLUNTEERS' : 'EVENTS');
      case 1:
        return const AssistantVisit(screen: 'JOBS');
      case 2:
        return const AssistantVisit(screen: 'BOOKMARKS');
      default:
        return const AssistantVisit(screen: 'CALENDAR');
    }
  }

  /// What stands on the [height] of a side, [extent] wide. Where it does not
  /// hold all of a nurse's places, they take turns as in the bar of a phone.
  Widget _sidePlaces(
    BuildContext context, {
    required double height,
    required double extent,
  }) => Obx(() {
    final isNurse = controller.isNurse;
    final takesTurns =
        isNurse &&
        height <
            MainTabBar.heightOf(
                  context,
                  MainViewController.calendar + controller.dutyPages.length,
                  isGrouped: true,
                ) +
                2 * (MainTabBar.gap + extent);
    final inDuty = takesTurns && controller.isInDutySpace;
    return Column(
      children: [
        BarSlot(
          axis: Axis.vertical,
          isOpen: inDuty,
          child: Padding(
            padding: const EdgeInsets.only(bottom: MainTabBar.gap),
            child: _backButton(extent: extent),
          ),
        ),
        if (!takesTurns)
          _places(controller.pageIndex.value)
        else if (inDuty)
          _dutyTabs(Axis.vertical)
        else
          _tabs(Axis.vertical),
        // What can be added leads there as well.
        if (!inDuty)
          AssistantEntrySlot(
            axis: Axis.vertical,
            extent: extent,
            visit: _assistantVisit,
          ),
        BarSlot(
          axis: Axis.vertical,
          isOpen: takesTurns ? inDuty : isNurse,
          child: Padding(
            padding: const EdgeInsets.only(top: MainTabBar.gap),
            child: DutyAddButton(visit: _assistantVisit, extent: extent),
          ),
        ),
      ],
    );
  });

  Widget _sideNavigation(
    double width,
    double top,
    double bottom, {
    required bool showActions,
  }) {
    final (before, after) = showActions ? (8.0, 8.0) : (16.0, 10.0);
    final extent = math.min(MainTabBar.extent, width - before - after);
    final actions = showActions ? 2 * DuitAppBarActions.extent : 0.0;
    return SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.only(top: top, bottom: bottom),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight - 2 * _sideAir;
            // Scroll if the keyboard or Split View leaves too little vertical
            // room. The shadows of the glass have the room around it.
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(before, _sideAir, after, _sideAir),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: math.max(0, height)),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      if (showActions)
                        Obx(
                          () => switch (controller.pageIndex.value) {
                            0 => const HomeAppBar(actionsOnly: true),
                            1 => const JobAppBar(actionsOnly: true),
                            2 => const BookmarkAppBar(actionsOnly: true),
                            _ => const HomeAppBar(actionsOnly: true),
                          },
                        ),
                      const SizedBox(height: _sideAir),
                      const Spacer(),
                      _sidePlaces(
                        context,
                        height: height - actions - _sideAir,
                        extent: extent,
                      ),
                      if (!showActions) const Spacer(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Lets the page fade out behind the bar at its foot.
class _PageFade extends StatelessWidget {
  const _PageFade();

  /// Above the bar.
  static const _over = 28.0;

  @override
  Widget build(BuildContext context) {
    final page = context.colors.canvas;
    return IgnorePointer(
      child: SizedBox(
        height:
            BottomBarSafeArea.insetOf(context) + 8 + MainTabBar.extent + _over,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                page,
                page.withValues(alpha: .84),
                page.withValues(alpha: 0),
              ],
              stops: const [0, .28, 1],
            ),
          ),
        ),
      ),
    );
  }
}
