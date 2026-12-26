import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:background_fetch/background_fetch.dart';
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/theme/app_system_ui.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/utils/event_deep_link.dart';
import 'package:duty_it/app/core/utils/app_orientation.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule_store.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:duty_it/app/services/theme_mode_service.dart';
import 'package:duty_it/firebase_options.dart';
import 'package:duty_it/app/widgets/bottom_bar_safe_area.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/touch_origin.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'app/routes/app_pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppOrientation.configureStartup();
  var dotenvFuture = dotenv.load(fileName: ".env");

  /* Firebase init start */
  await _initFirebase();

  // Ask for permission only after a user chooses to receive notifications.
  unawaited(_configureNotificationPresentation());

  /* Firebase init end */
  await Future.wait([dotenvFuture]);

  await Future.wait([
    GetStorage.init(AuthService.storageBoxName),
    // Holds the picked theme, which the first frame already needs.
    GetStorage.init(AppSettingsService.storageBoxName),
  ]);
  final auth = Get.put(AuthService(), permanent: true);
  final themeMode = ThemeModeService.ensureRegistered();
  await auth.syncAnalyticsUserId();

  if (kIsWeb == false) {
    BackgroundFetch.registerHeadlessTask(backgroundFetchHeadlessTask);
    initPlatformState();
  }

  /* App Links & Universal Links */
  EventDeepLinkService.ensureRegistered();
  unawaited(_initDeepLinks());

  /* Push taps: open what the push is about */
  PushNavigationService.ensureRegistered();
  unawaited(_initPushNavigation());

  /* Siri: pages it opens wait for the main screen, as links do */
  SiriBridgeService.ensureRegistered();

  /* Home-screen widgets: pages they open wait for the main screen too */
  HomeWidgetService.ensureRegistered();

  runApp(
    GetMaterialApp(
      useInheritedMediaQuery: true,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode.mode,
      debugShowCheckedModeBanner: false,
      title: "듀잇 - Du it!",
      initialRoute: AppPages.INITIAL,
      getPages: AppPages.routes,
      builder: (context, child) {
        return TouchOrigin(
          child: AppSystemUi(
            child: DuoLayout(
              child: Overlay(
                initialEntries: [OverlayEntry(builder: (_) => child!)],
              ),
            ),
          ),
        );
      },
      navigatorObservers: [
        BottomBarSafeArea.pageObserver,
        FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
      ],
    ),
  );
}

Future<void> _configureNotificationPresentation() async {
  try {
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
  } catch (error, stack) {
    await FirebaseCrashlytics.instance.recordError(error, stack);
  }
}

/// A tapped push opens what it is about: from a cold start, once the main
/// screen is up; from the background, at once. One that comes while the app
/// is open is shown inside it on Android, which does not show it itself.
Future<void> _initPushNavigation() async {
  FirebaseMessaging.onMessageOpenedApp.listen(_openPush);
  FirebaseMessaging.onMessage.listen((message) {
    PushNavigationService.ensureRegistered().receiveInForeground(
      title: message.notification?.title,
      body: message.notification?.body,
      data: message.data,
    );
  });
  try {
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _openPush(initial);
  } catch (error, stack) {
    await FirebaseCrashlytics.instance.recordError(error, stack);
  }
}

void _openPush(RemoteMessage message) {
  unawaited(PushNavigationService.ensureRegistered().open(message.data));
  unawaited(
    FirebaseAnalytics.instance.logEvent(
      name: 'push_open',
      parameters: {'type': message.data['type']?.toString() ?? 'unknown'},
    ),
  );
}

Future<void> _initDeepLinks() async {
  final appLinks = AppLinks();

  final initial = await appLinks.getInitialLink();
  final initialStr = initial?.toString();
  if (initial != null) _handleUri(initial);

  final DateTime initTime = DateTime.now();
  bool skipped = false;

  appLinks.uriLinkStream.listen((uri) {
    final s = uri.toString();

    // Dedupe
    if (initialStr != null &&
        initialStr == s &&
        !skipped &&
        DateTime.now().difference(initTime) < const Duration(seconds: 5)) {
      skipped = true;
      return;
    }

    _handleUri(uri);
  });
}

void _handleUri(Uri uri) {
  if (HomeWidgetService.ensureRegistered().handleLink(uri)) return;

  final eventId = eventIdFromDeepLink(uri);
  if (eventId != null) {
    unawaited(EventDeepLinkService.ensureRegistered().openEvent(eventId));
    unawaited(
      FirebaseAnalytics.instance.logEvent(
        name: 'deep_link_event_detail',
        parameters: {'id': eventId.toString()},
      ),
    );
    return;
  }

  // https://www.dutyit.net/visitEvent/123
  if (uri.scheme == 'https' &&
      uri.host.toLowerCase() == 'www.dutyit.net' &&
      uri.pathSegments.isNotEmpty &&
      uri.pathSegments.first == 'visitEvent') {
    final id = uri.pathSegments.length > 1 ? uri.pathSegments[1] : null;
    if (id != null && id.isNotEmpty) {
      unawaited(WebPage.open(uri.toString()));
      FirebaseAnalytics.instance.logEvent(
        name: 'deep_link_visitEvent',
        parameters: {'id': id},
      );
      return;
    }
  }
}

Future<void> _initFirebase() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  FlutterError.onError = (errorDetails) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
}

@pragma('vm:entry-point')
void backgroundFetchHeadlessTask(HeadlessEvent task) async {
  String taskId = task.taskId;
  bool isTimeout = task.timeout;
  if (isTimeout) {
    BackgroundFetch.finish(taskId);
    return;
  }

  try {
    await _backgroundJob();
  } finally {
    BackgroundFetch.finish(taskId);
  }
}

// Configure BackgroundFetch.
Future<void> initPlatformState() async {
  await BackgroundFetch.configure(
    BackgroundFetchConfig(
      minimumFetchInterval: 60,
      stopOnTerminate: false,
      enableHeadless: true,
      requiresBatteryNotLow: true,
      requiresCharging: false,
      requiresStorageNotLow: false,
      requiresDeviceIdle: false,
      requiredNetworkType: NetworkType.ANY,
      startOnBoot: true,
    ),
    (String taskId) async {
      try {
        await _backgroundJob();
      } finally {
        BackgroundFetch.finish(taskId);
      }
    },
    (String taskId) async {
      // Time out handler
      BackgroundFetch.finish(taskId);
    },
  );
}

Future<void> _backgroundJob() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Future.wait([
    dotenv.load(fileName: ".env"),
    GetStorage.init(AuthService.storageBoxName),
    GetStorage.init(HomeViewCache.boxName),
    GetStorage.init(HomeWidgetService.storageBoxName),
    _initFirebase(),
  ]);

  if (!Get.isRegistered<AuthService>()) Get.lazyPut(() => AuthService());

  final auth = FirebaseAuth.instance;
  final uid = (await auth.authStateChanges().first)?.uid;
  var sessionChanged = false;
  final subscription = auth.authStateChanges().listen((user) {
    if (user?.uid != uid) sessionChanged = true;
  });
  bool isCurrent() => !sessionChanged && uid == auth.currentUser?.uid;
  ApiClient? headlessClient;
  ApiClient client() =>
      Get.isRegistered<ApiClient>()
            ? Get.find<ApiClient>()
            : headlessClient ??= ApiClient(background: true)
        ..onStart();
  try {
    await _refreshHomeWidget(uid: uid, client: client, isCurrent: isCurrent);
    await HomeViewCache().refresh(
      uid: uid,
      isCurrent: isCurrent,
      load: (path) async {
        final result = await client().getEventsByUrl(path);
        return result is RequestSuccess<EventsResponse> ? result.data : null;
      },
    );
  } finally {
    await subscription.cancel();
    headlessClient?.onDelete();
    headlessClient?.dispose();
  }
}

/// Bookmarks made on another device reach the schedule widget through this.
Future<void> _refreshHomeWidget({
  required String? uid,
  required ApiClient Function() client,
  required bool Function() isCurrent,
}) async {
  if (uid == null) return;
  final platform = HomeWidgetPlatform();
  if (!platform.isSupported) return;
  try {
    final store = WidgetScheduleStore(
      platform: platform,
      box: GetStorage(HomeWidgetService.storageBoxName),
    );
    if (store.owner == uid &&
        !store.isOlderThan(HomeWidgetService.backgroundAge)) {
      return;
    }
    final WidgetSchedule? schedule = await store.load(client());
    if (schedule == null) return;
    await store.save(schedule, owner: uid, isCurrent: isCurrent);
  } catch (error, stack) {
    await FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
  }
}
