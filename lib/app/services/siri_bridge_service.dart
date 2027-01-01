import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Siri's side of the app on iOS.
///
/// Siri answers most requests by itself, through the app's App Intents in
/// `ios/Runner/Siri`. It comes here to show a page, to keep bookmarks and
/// calendar copies in step, and to learn which event or posting is on
/// screen, so that "this one" means it.
class SiriBridgeService extends GetxService {
  SiriBridgeService({
    MethodChannel? channel,
    bool? enabled,
    Future<void> Function(int eventId)? openEvent,
    Future<void> Function(int jobPostingId)? openJobPosting,
    void Function(String section)? openSection,
    void Function()? openAssistant,
    void Function(String? target, String query)? search,
    void Function(int eventId, bool isBookmarked)? syncEventBookmark,
    void Function(int jobPostingId, bool isBookmarked)? syncJobBookmark,
    CalendarService? Function()? calendarService,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _enabled =
           enabled ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS),
       _openEvent = openEvent ?? _openEventPage,
       _openJobPosting = openJobPosting ?? _openJobPostingPage,
       _openSection = openSection ?? _openAppSection,
       _openAssistant = openAssistant ?? _openChat,
       _search = search ?? _searchInApp,
       _syncEventBookmark = syncEventBookmark ?? _syncEventLists,
       _syncJobBookmark = syncJobBookmark ?? _syncJobLists,
       _calendarService = calendarService ?? _registeredCalendarService;

  static const channelName = 'com.dutyit.app/siri';

  final MethodChannel _channel;
  final bool _enabled;
  final Future<void> Function(int) _openEvent;
  final Future<void> Function(int) _openJobPosting;
  final void Function(String) _openSection;
  final void Function() _openAssistant;
  final void Function(String?, String) _search;
  final void Function(int, bool) _syncEventBookmark;
  final void Function(int, bool) _syncJobBookmark;
  final CalendarService? Function() _calendarService;

  bool _navigationReady = false;
  MethodCall? _pendingNavigation;
  final List<SiriScreen> _screens = [];
  ({String kind, int id})? _reportedScreen;
  String? _reportedMessage;

  // Auth resets force-delete Get services; Siri's channel outlives them.
  static SiriBridgeService ensureRegistered() =>
      Get.isRegistered<SiriBridgeService>()
      ? Get.find<SiriBridgeService>()
      : Get.put(SiriBridgeService(), permanent: true);

  /// The registered service, for pages that tell it what they show.
  static SiriBridgeService? get current => Get.isRegistered<SiriBridgeService>()
      ? Get.find<SiriBridgeService>()
      : null;

  @override
  void onInit() {
    super.onInit();
    if (!_enabled) return;
    // Calls reach whichever service is registered when they come.
    _channel.setMethodCallHandler(_route);
    unawaited(_send<void>('listen'));
  }

  static Future<Object?> _route(MethodCall call) =>
      ensureRegistered().handleCall(call);

  /// The main screen is up: what Siri asked for meanwhile opens now.
  void markNavigationReady() {
    _navigationReady = true;
    final pending = _pendingNavigation;
    _pendingNavigation = null;
    if (pending != null) _navigate(pending);
    // Events Siri saved to the calendar while the app was closed.
    unawaited(syncCalendarRegistrations());
  }

  @visibleForTesting
  Future<Object?> handleCall(MethodCall call) async {
    final arguments = _map(call.arguments);
    switch (call.method) {
      case 'openEvent' ||
          'openJobPosting' ||
          'openSection' ||
          'openAssistant' ||
          'search':
        _navigate(MethodCall(call.method, arguments));
        return null;
      case 'bookmarkChanged':
        _applySiriBookmark(arguments);
        return null;
      case 'calendarRegistrationsChanged':
        await syncCalendarRegistrations();
        return null;
    }
    throw MissingPluginException('No Siri handler for ${call.method}');
  }

  void _navigate(MethodCall call) {
    // Siri can ask before the main screen is up, as on a cold start. Only
    // the latest request still matters then.
    if (!_navigationReady) {
      _pendingNavigation = call;
      return;
    }
    final arguments = _map(call.arguments);
    switch (call.method) {
      case 'openEvent':
        final id = _id(arguments['id']);
        if (id != null) unawaited(_openEvent(id));
      case 'openJobPosting':
        final id = _id(arguments['id']);
        if (id != null) unawaited(_openJobPosting(id));
      case 'openSection':
        if (arguments['section'] case final String section) {
          _openSection(section);
        }
      case 'openAssistant':
        _openAssistant();
      case 'search':
        final target = arguments['target'];
        if (arguments['query'] case final String query
            when query.trim().isNotEmpty) {
          _search(target is String ? target : null, query.trim());
        }
    }
  }

  // ---------- Bookmarks ----------

  /// Siri changed a bookmark: the lists and the page showing it follow.
  void _applySiriBookmark(Map<String, Object?> arguments) {
    final kind = arguments['kind'];
    final id = _id(arguments['id']);
    final isBookmarked = arguments['isBookmarked'];
    if (id == null || isBookmarked is! bool) return;
    switch (kind) {
      case 'event':
        _syncEventBookmark(id, isBookmarked);
      case 'job':
        _syncJobBookmark(id, isBookmarked);
      default:
        return;
    }
    // A page opened from a link or a push has a copy no list holds.
    for (final screen in [..._screens]) {
      if (screen.kind == kind && screen.id == id) {
        screen._applyBookmark(isBookmarked);
      }
    }
  }

  /// The app changed a bookmark: Siri's copies and Spotlight follow.
  void reportBookmark(String kind, int id, bool isBookmarked) {
    unawaited(
      _send<void>('bookmarkChanged', {
        'kind': kind,
        'id': id,
        'isBookmarked': isBookmarked,
      }),
    );
  }

  static void _syncEventLists(int id, bool isBookmarked) =>
      BookmarkSync.event(id, isBookmarked, fromSiri: true);

  static void _syncJobLists(int id, bool isBookmarked) =>
      BookmarkSync.job(id, isBookmarked, fromSiri: true);

  // ---------- On-screen content ----------

  /// Tells Siri the event the page on top shows, until [hideScreen].
  SiriScreen showEvent(Rx<Event> eventRx) => _show(
    SiriScreen._(
      'event',
      eventRx,
      () => eventRx.value.id,
      () {
        final event = eventRx.value;
        return {
          'kind': 'event',
          'id': event.id,
          'title': event.title,
          'record': siriEventRecord(event),
        };
      },
      (isBookmarked) {
        if (eventRx.value.isBookmarked == isBookmarked) return;
        eventRx.value = eventRx.value.copyWith(isBookmarked: isBookmarked);
      },
    ),
  );

  /// Tells Siri the posting the page on top shows, until [hideScreen].
  SiriScreen showJobPosting(Rx<JobPosting> jobRx) => _show(
    SiriScreen._(
      'job',
      jobRx,
      () => jobRx.value.id,
      () {
        final job = jobRx.value;
        return {
          'kind': 'job',
          'id': job.id,
          'title': job.title,
          'url': job.postingUrl,
          'record': siriJobPostingRecord(job),
        };
      },
      (isBookmarked) {
        if (jobRx.value.isBookmarked == isBookmarked) return;
        jobRx.value = jobRx.value.copyWith(isBookmarked: isBookmarked);
      },
    ),
  );

  SiriScreen _show(SiriScreen screen) {
    _screens.add(screen);
    if (_enabled) {
      // The page loads the whole event after it opens; Siri gets that too.
      screen._worker = ever<Object?>(screen._rx, (_) {
        if (identical(_screens.lastOrNull, screen)) _reportScreen();
      });
    }
    _reportScreen();
    return screen;
  }

  void hideScreen(SiriScreen screen) {
    if (!_screens.remove(screen)) return;
    screen._worker?.dispose();
    _reportScreen();
  }

  void _reportScreen() {
    if (!_enabled) return;
    final top = _screens.lastOrNull;
    if (top == null) {
      final reported = _reportedScreen;
      _reportedScreen = null;
      _reportedMessage = null;
      if (reported != null) {
        unawaited(
          _send<void>('clearScreen', {
            'kind': reported.kind,
            'id': reported.id,
          }),
        );
      }
      return;
    }
    final message = top._message();
    final encoded = jsonEncode(message);
    if (encoded == _reportedMessage) return;
    _reportedMessage = encoded;
    _reportedScreen = (kind: top.kind, id: top.id);
    // Siri learns from pages the user opens, not from ones they come back
    // to or that load more.
    final opened = !top._announced;
    top._announced = true;
    unawaited(_send<void>('setScreen', {...message, 'opened': opened}));
  }

  // ---------- Calendar ----------

  /// Takes in the events Siri saved to the device calendar, so that the
  /// app's calendar treats them as its own copies. Siri keeps each one until
  /// the calendar here has it.
  Future<void> syncCalendarRegistrations() async {
    if (!_enabled || !_navigationReady) return;
    final calendar = _calendarService();
    if (calendar == null) return;
    final pending = await _send<Map<Object?, Object?>>('calendarRegistrations');
    if (pending == null || pending.isEmpty) return;
    final registrations = {
      for (final MapEntry(:key, :value) in pending.entries)
        if (key is String && value is String) key: value,
    };
    try {
      await calendar.adoptRegistrations(registrations);
    } catch (_) {
      // Siri still has them: the next sync tries again.
      developer.log('Failed to take in the events Siri saved to the calendar');
      return;
    }
    await _send<void>('forgetCalendarRegistrations', {
      'registrations': registrations,
    });
  }

  static CalendarService? _registeredCalendarService() =>
      Get.isRegistered<CalendarService>() ? Get.find<CalendarService>() : null;

  // ---------- Navigation ----------

  static Future<void> _openEventPage(int id) =>
      PushNavigationService.ensureRegistered().open({'eventId': id});

  static Future<void> _openJobPostingPage(int id) =>
      PushNavigationService.ensureRegistered().open({'jobPostingId': id});

  static void _openAppSection(String section) {
    switch (section) {
      case 'events':
        MainViewController.showTab(0);
      case 'jobs':
        MainViewController.showTab(1);
      case 'bookmarks':
        MainViewController.showTab(2);
      case 'calendar':
        MainViewController.showTab(3);
      case 'notifications':
        if (!Get.isRegistered<AuthService>() ||
            !Get.find<AuthService>().isLoggined()) {
          Get.toNamed(Routes.LOGIN);
          return;
        }
        unawaited(
          PushNavigationService.ensureRegistered().open({
            'type': PushTarget.digestType,
          }),
        );
      case 'settings':
        if (Get.currentRoute != Routes.SETTINGS) Get.toNamed(Routes.SETTINGS);
    }
  }

  /// From a button the app has on the lock screen, as from one within it.
  static void _openChat() => unawaited(AssistantService.current?.open());

  /// Searches as typing in a tab's search bar does: on the job tab when
  /// asked or when it is open, else on the event tab.
  static void _searchInApp(String? target, String query) {
    if (!Get.isRegistered<MainViewController>()) return;
    final onJobTab = Get.find<MainViewController>().pageIndex.value == 1;
    final jobs = target == 'jobPostings' || (target == null && onJobTab);
    MainViewController.showTab(jobs ? 1 : 0);
    if (jobs && Get.isRegistered<JobViewController>()) {
      Get.find<JobViewController>().searchTextEditingController.text = query;
    } else if (!jobs && Get.isRegistered<HomeViewController>()) {
      Get.find<HomeViewController>().searchTextEditingController.text = query;
    }
  }

  // ---------- Channel ----------

  Future<T?> _send<T>(String method, [Object? arguments]) async {
    if (!_enabled) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @override
  void onClose() {
    _navigationReady = false;
    _pendingNavigation = null;
    for (final screen in _screens) {
      screen._worker?.dispose();
    }
    _screens.clear();
    _reportScreen();
    super.onClose();
  }

  static Map<String, Object?> _map(Object? value) => value is Map
      ? {
          for (final MapEntry(:key, :value) in value.entries)
            if (key is String) key: value,
        }
      : const {};

  static int? _id(Object? value) => switch (value) {
    final int id when id > 0 => id,
    _ => null,
  };
}

/// A page that shows one event or posting, as [SiriBridgeService] knows it.
class SiriScreen {
  SiriScreen._(
    this.kind,
    this._rx,
    this._id,
    this._message,
    this._applyBookmark,
  );

  /// `event` or `job`.
  final String kind;
  final RxInterface<Object?> _rx;
  final int Function() _id;
  final Map<String, Object?> Function() _message;
  final void Function(bool) _applyBookmark;
  Worker? _worker;
  bool _announced = false;

  int get id => _id();
}

/// An event in the server's shape, which the iOS side reads.
@visibleForTesting
Map<String, Object?> siriEventRecord(Event event) => {
  'id': event.id,
  'title': event.title,
  // UTC instants: the API's offset-free times are Korean wall time.
  'startAt': event.startAt?.toIso8601String(),
  'endAt': event.endAt?.toIso8601String(),
  'recruitmentStartAt': event.recruitmentStartAt?.toIso8601String(),
  'recruitmentEndAt': event.recruitmentEndAt?.toIso8601String(),
  'thumbnail': event.thumbnail,
  // The exact type and its name, and the built-in type older app versions
  // see for it, which Siri's fixed list of types uses for a type it lacks.
  'eventTypeCode': event.eventTypeCode,
  'eventType': ?event.legacyEventType,
  'eventTypeName': event.typeName,
  'host': {'name': event.host.name},
  'isBookmarked': event.isBookmarked,
};

/// A posting in the server's shape, which the iOS side reads.
@visibleForTesting
Map<String, Object?> siriJobPostingRecord(JobPosting job) => {
  'id': job.id,
  'title': job.title,
  'companyName': job.companyName,
  'location': job.locationText,
  'employmentName': job.employmentName,
  'careerDescription': job.careerDescription,
  'educationName': job.educationName,
  'salaryDescription': job.salaryDescription,
  'postingUrl': job.postingUrl,
  'receiptCloseDt': job.receiptCloseDt,
  'closeType': switch (job.closeType) {
    JobCloseType.fixed => 'FIXED',
    JobCloseType.onHire => 'ON_HIRE',
    JobCloseType.ongoing => 'ONGOING',
    JobCloseType.unknown => null,
  },
  // Offset-free times stay offset-free: they are Korean wall time.
  'expiresAt': job.expiresAt?.toIso8601String(),
  'postedAt': job.postedAt?.toIso8601String(),
  'isActive': job.isActive,
  'isBookmarked': job.isBookmarked,
};
