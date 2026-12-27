import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/views/bookmark_view.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/views/home_view.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_view.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class MainViewController extends GetxController {
  static const bookmarks = 2;
  static const calendar = 3;

  /// The duty space: a nurse's calendar and what it adds up to. It stands
  /// where the calendar tab leads, with tabs of its own.
  static const dutyCalendar = 4;
  static const dutyRecords = 5;

  RxInt pageIndex = 0.obs;
  late final List<Widget> pages;
  final pageNames = ['/home', '/job', '/bookmark', '/calendar'];

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  get scaffoldKey => _scaffoldKey;
  final sidebarKey = GlobalKey<DuitSidebarState>();

  MainViewController() {
    pages = [
      HomeView(key: ValueKey('home')),
      JobView(key: ValueKey('job')),
      BookmarkView(key: ValueKey('bookmark')),
      CalendarView(key: ValueKey('calendar')),
    ];
  }

  @override
  void onReady() {
    super.onReady();
    EventDeepLinkService.ensureRegistered().markNavigationReady();
    PushNavigationService.ensureRegistered().markNavigationReady();
    SiriBridgeService.ensureRegistered().markNavigationReady();
    HomeWidgetService.ensureRegistered().markNavigationReady();
  }

  /// Brings a tab forward, from under any page opened over the tabs.
  static void showTab(int index) {
    if (!Get.isRegistered<MainViewController>()) return;
    Get.until((route) => route.isFirst);
    Get.find<MainViewController>().changeTab(index);
  }

  void openEndDrawer() {
    sidebarKey.currentState?.open();
  }

  void closeEndDrawer() {
    sidebarKey.currentState?.close();
  }

  void changeTab(int index) {
    if (index == 2 && !Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }

    if (pageIndex.value == index) {
      var resetToPrimaryTab = false;
      if (index == 0 && Get.isRegistered<HomeViewController>()) {
        // Home
        var homeController = Get.find<HomeViewController>();
        if (homeController.selectedTab == HomeTab.bookmark) {
          homeController.selectedTab = HomeTab.event;
          resetToPrimaryTab = true;
        }
        homeController.scrollUpEventList();
      }
      if (index == 1 && Get.isRegistered<JobViewController>()) {
        final jobController = Get.find<JobViewController>();
        if (jobController.selectedTab == JobTab.bookmark) {
          jobController.selectedTab = JobTab.job;
          resetToPrimaryTab = true;
        }
        jobController.scrollUpJobList();
      }
      if (index == 2 && Get.isRegistered<BookmarkViewController>()) {
        Get.find<BookmarkViewController>().scrollUpBookmarkList();
      }
      if (resetToPrimaryTab) {
        FirebaseAnalytics.instance.logScreenView(screenName: pageNames[index]);
      }
      return;
    }

    if (index == 0 && Get.isRegistered<HomeViewController>()) {
      Get.find<HomeViewController>().selectedTab = HomeTab.event;
    }
    if (index == 1 && Get.isRegistered<JobViewController>()) {
      Get.find<JobViewController>().selectedTab = JobTab.job;
    }
    if (index == 2 && Get.isRegistered<BookmarkViewController>()) {
      Get.find<BookmarkViewController>().refreshCurrent();
    }

    if (pageIndex.value == 3 && Get.isRegistered<CalendarViewController>()) {
      Get.find<CalendarViewController>().returnToOwnScope();
    }

    pageIndex.value = index;
    if (index == 1 && Get.isRegistered<JobViewController>()) {
      Get.find<JobViewController>().reportSeen();
    }

    FirebaseAnalytics.instance.logScreenView(screenName: pageNames[index]);
  }

  void onAccountSettingButtonClicked() {
    if (!Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
    } else {
      Get.toNamed(Routes.ACCOUNT);
    }
    Get.find<MainViewController>().closeEndDrawer();
  }

  String getUserName() {
    String? username = Get.find<AuthService>().appUser?.nickname;
    if (!Get.find<AuthService>().isLoggined()) {
      return '로그인 해주세요';
    }
    return username ?? '';
  }
}
