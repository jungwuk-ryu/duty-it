import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/bookmark/views/bookmark_view.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/views/calendar_view.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/home/views/home_view.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_view.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:duty_it/app/widgets/duit_sidebar.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class MainViewController extends GetxController {
  static const events = 0;
  static const jobs = 1;
  static const bookmarks = 2;
  static const calendar = 3;

  /// The duty space: a nurse's calendar and what it adds up to. It stands
  /// where the calendar tab leads, with tabs of its own.
  static const dutyCalendar = 4;
  static const dutyRecords = 5;
  static const dutyFriends = 6;

  RxInt pageIndex = 0.obs;
  late final List<Widget> pages;
  final pageNames = [
    '/home',
    '/job',
    '/bookmark',
    '/calendar',
    '/duty',
    '/duty/records',
    '/duty/friends',
  ];

  /// The tab the duty space was entered from, to go back to.
  int _beforeDuty = 0;

  /// The duty space is where the app opened, so that going back from it
  /// leaves the app.
  bool _openedInDuty = false;
  StreamSubscription<DutySpaceSettings>? _settingsChanges;
  StreamSubscription<SessionEnd?>? _sessionEnds;
  StreamSubscription<bool>? _friendsOffered;

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  get scaffoldKey => _scaffoldKey;
  final sidebarKey = GlobalKey<DuitSidebarState>();

  MainViewController() {
    pages = [
      HomeView(key: ValueKey('home')),
      JobView(key: ValueKey('job')),
      BookmarkView(key: ValueKey('bookmark')),
      CalendarView(key: ValueKey('calendar')),
      DutyCalendarView(key: ValueKey('duty')),
      DutyRecordsView(key: ValueKey('duty-records')),
      DutyFriendsView(key: ValueKey('duty-friends')),
    ];
  }

  DutyStore? get _duty => DutyStore.current;

  /// Whose calendar is the duty space.
  bool get isNurse => _duty?.isNurse ?? false;

  bool get isInDutySpace => pageIndex.value >= dutyCalendar;

  /// The tabs of the duty space in their order. Friends are one of them where
  /// the server knows of friends.
  List<int> get dutyPages => [
    dutyCalendar,
    if (FriendService.current?.isOffered.value ?? false) dutyFriends,
    dutyRecords,
  ];

  /// Whether the system's back button has somewhere to go inside the app.
  bool get canGoBackInDuty => isInDutySpace && !_openedInDuty;

  @override
  void onInit() {
    super.onInit();
    final duty = _duty;
    if (duty == null) return;
    if (isNurse && duty.settings.value.opensFirst) {
      pageIndex.value = dutyCalendar;
      _openedInDuty = true;
    }
    // The role may change here or on another phone.
    _settingsChanges = duty.settings.listen((_) {
      if (isNurse && pageIndex.value == calendar) changeTab(calendar);
      if (!isNurse && isInDutySpace) _show(calendar);
    });
    _friendsOffered = FriendService.current?.isOffered.listen((isOffered) {
      if (!isOffered && pageIndex.value == dutyFriends) _show(dutyCalendar);
    });
  }

  @override
  void onClose() {
    unawaited(_settingsChanges?.cancel());
    unawaited(_sessionEnds?.cancel());
    unawaited(_friendsOffered?.cancel());
    super.onClose();
  }

  @override
  void onReady() {
    super.onReady();
    EventDeepLinkService.ensureRegistered().markNavigationReady();
    PushNavigationService.ensureRegistered().markNavigationReady();
    SiriBridgeService.ensureRegistered().markNavigationReady();
    HomeWidgetService.ensureRegistered().markNavigationReady();
    AppLinkService.ensureRegistered().markNavigationReady();
    // It comes up beside the tabs as soon as a nurse leaves the calendar.
    if (Get.context case final context? when AssistantService.current != null) {
      unawaited(AssistantFace.prepare(context));
    }

    // Where the app started over after a sign-in had ended.
    if (Get.arguments case final SessionEnd end) {
      Get.toNamed(Routes.LOGIN, arguments: end);
    }
    final auth = Get.find<AuthService>();
    _sessionEnds = auth.sessionEnd.listen(_leaveEndedSession);
    _leaveEndedSession(auth.sessionEnd.value);
  }

  /// The server signed this phone out. Everything shown for the account goes,
  /// and the login page says why; the roster stays on the phone.
  Future<void> _leaveEndedSession(SessionEnd? end) async {
    if (end == null) return;
    try {
      await Get.find<AuthService>().leaveEndedSession();
    } catch (_) {
      // Another account is in by now, or the next refusal tries again.
      return;
    }
    if (!isClosed) await AppUtils.resetApp(arguments: end);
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

  /// Goes back to where the duty space was entered from.
  void leaveDutySpace() {
    final signedOut =
        _beforeDuty == bookmarks && !Get.find<AuthService>().isLoggined();
    changeTab(signedOut ? 0 : _beforeDuty);
  }

  void changeTab(int index) {
    if (index == bookmarks && !Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    // Whatever asks for the calendar gets a nurse's own.
    if (index == calendar && isNurse) index = dutyCalendar;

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
      if (index == calendar && Get.isRegistered<CalendarViewController>()) {
        Get.find<CalendarViewController>().scrollToTop?.call();
      }
      if (isInDutySpace && Get.isRegistered<DutySpaceController>()) {
        Get.find<DutySpaceController>().scrollToTop?.call();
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

    _show(index);
    if (index == 1 && Get.isRegistered<JobViewController>()) {
      Get.find<JobViewController>().reportSeen();
    }
  }

  void _show(int index) {
    final from = pageIndex.value;
    if (from == calendar || from == dutyCalendar) {
      if (Get.isRegistered<CalendarViewController>()) {
        Get.find<CalendarViewController>().returnToOwnScope();
      }
      if (Get.isRegistered<DutySpaceController>()) {
        Get.find<DutySpaceController>().stopPainting();
      }
      CalendarGuide.current?.end();
      DecorController.current?.stop();
    }
    if (index >= dutyCalendar && from < calendar) {
      _beforeDuty = from;
      _openedInDuty = false;
    }
    pageIndex.value = index;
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
      return '로그인해 주세요';
    }
    return username ?? '';
  }
}
