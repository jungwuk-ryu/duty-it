import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_entry.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_navigation.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/widgets/drawer/end_drawer.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/modules/job/widgets/job_app_bar.dart';
import 'package:duty_it/app/modules/bookmark/widgets/bookmark_app_bar.dart';
import 'package:duty_it/app/widgets/bottom_bar_safe_area.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/main_view_controller.dart';

class MainView extends GetView<MainViewController> {
  const MainView({super.key});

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
        : 80.0;
    final controlsTop = layout.sideControlsTop(media);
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
                      child: DuoPostureTransition(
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
                                child: ScaleTransition(
                                  scale: Tween<double>(
                                    begin: 0.99,
                                    end: 1.0,
                                  ).animate(animation),
                                  child: child,
                                ),
                              );
                            },
                            child: KeyedSubtree(
                              key: ValueKey(controller.pageIndex.value),
                              child:
                                  controller.pages[controller.pageIndex.value],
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
                () => controller.isInDutySpace
                    ? const SizedBox.shrink()
                    : AssistantCoachSlot(visit: _assistantVisit),
              ),
        bottomNavigationBar: hasSideBar
            // As high as what it keeps the lists clear of without it.
            ? PaintTraySwitcher(
                tray: const _Tray(),
                child: SizedBox(height: media.padding.bottom),
              )
            : BottomBarSafeArea(
                child: PaintTraySwitcher(
                  tray: const _Tray(),
                  child: _bottomBar(),
                ),
              ),
      ),
    );
    final space = Get.find<DutySpaceController>();
    return Obx(
      () => PopScope(
        canPop: !space.isPainting.value && !controller.canGoBackInDuty,
        onPopInvokedWithResult: (didPop, _) {
          // The menu closes first, by itself.
          if (didPop || (controller.sidebarKey.currentState?.isOpen ?? false)) {
            return;
          }
          space.isPainting.value
              ? space.stopPainting()
              : controller.leaveDutySpace();
        },
        child: main,
      ),
    );
  }

  /// The tabs, with the assistant beside them. In the duty space they give way
  /// to its own, between the way back and what can be added.
  Widget _bottomBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
    child: Obx(() {
      final inDuty = controller.isInDutySpace;
      return Row(
        children: [
          BarSlot(
            isOpen: inDuty,
            isLeading: true,
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: _backButton(),
            ),
          ),
          Expanded(
            child: inDuty ? _dutyTabs(Axis.horizontal) : _tabs(Axis.horizontal),
          ),
          BarSlot(
            isOpen: inDuty,
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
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
  );

  Widget _backButton() => DutyRoundButton(
    icon: Icons.arrow_back_rounded,
    label: '행사와 채용으로 돌아가기',
    onTap: controller.leaveDutySpace,
  );

  Widget _tabs(Axis axis) => MainTabBar(
    axis: axis,
    // The duty space is behind the calendar.
    selectedIndex: math.min(
      controller.pageIndex.value,
      MainViewController.calendar,
    ),
    onSelected: controller.changeTab,
  );

  Widget _dutyTabs(Axis axis) {
    final pages = controller.dutyPages;
    return MainTabBar(
      axis: axis,
      tabs: [for (final page in pages) dutyTabs[page]!],
      selectedIndex: math.max(0, pages.indexOf(controller.pageIndex.value)),
      onSelected: (index) => controller.changeTab(pages[index]),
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

  Widget _sideNavigation(
    double width,
    double top,
    double bottom, {
    required bool showActions,
  }) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.fromLTRB(8, top + 8, 8, 8 + bottom),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Scroll if the keyboard or Split View leaves too little vertical room.
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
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
                      const SizedBox(height: 16),
                      const Spacer(),
                      Obx(() {
                        final inDuty = controller.isInDutySpace;
                        return Column(
                          children: [
                            _tabs(Axis.vertical),
                            BarSlot(
                              axis: Axis.vertical,
                              isOpen: inDuty,
                              child: !inDuty
                                  ? const SizedBox.shrink()
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: Column(
                                        spacing: 10,
                                        children: [
                                          _dutyTabs(Axis.vertical),
                                          DutyAddButton(visit: _assistantVisit),
                                        ],
                                      ),
                                    ),
                            ),
                          ],
                        );
                      }),
                      AssistantEntrySlot(
                        axis: Axis.vertical,
                        visit: _assistantVisit,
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

/// The paint tray with the room it keeps from the screen's edges.
class _Tray extends StatelessWidget {
  const _Tray();

  @override
  Widget build(BuildContext context) => const SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(10, 6, 10, 8),
      child: PaintTray(),
    ),
  );
}
