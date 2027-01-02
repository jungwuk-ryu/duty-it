import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:background_fetch/background_fetch.dart';
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_system_ui.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_orientation.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_deep_link.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:duty_it/app/modules/splash/bindings/splash_binding.dart';
import 'package:duty_it/app/modules/splash/controllers/splash_view_controller.dart';
import 'package:duty_it/app/modules/splash/views/app_startup.dart';
import 'package:duty_it/app/modules/wake/views/wake_app.dart';
import 'package:duty_it/app/modules/wake/views/wake_layer.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/first_start.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule_store.dart';
import 'package:duty_it/app/services/image_cache_maintenance.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/services/search_filter/search_filter_service.dart';
import 'package:duty_it/app/services/silent_push.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:duty_it/app/services/theme_mode_service.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_courier.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:duty_it/app/services/wake/wake_reporter.dart';
import 'package:duty_it/app/services/wake/wake_watch.dart';
import 'package:duty_it/app/widgets/bottom_bar_safe_area.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/touch_origin.dart';
import 'package:duty_it/firebase_options.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';

import 'app/routes/app_pages.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(_optional(AppOrientation.configureStartup));
  _watchLocalChanges();
  runApp(_withAlarms(const AppStartup(prepare: _prepare, start: _start)));
  ImageCacheMaintenance.start();
}

/// An alarm that rings waits neither for the app to start nor for an account.
Widget _withAlarms(Widget app) {
  if (!WakeKeeper.isBuiltIn || kIsWeb) return app;
  WakeWatch.app.start();
  return defaultTargetPlatform == TargetPlatform.iOS
      ? WakeLayer(
          watch: WakeWatch.app,
          onOpenRoster: _openRoster,
          line: _appLine,
          child: app,
        )
      : app;
}

/// The page of a ringing alarm over the lock screen of an Android phone, in an
/// engine of its own: see WakeActivity.
@pragma('vm:entry-point')
void wakeMain() {
  if (!WakeKeeper.isBuiltIn) return;
  WidgetsFlutterBinding.ensureInitialized();
  final phone = WakePhone();
  Future<WakeApi?>? line;
  runApp(
    WakeApp(
      watch: WakeWatch(phone)..start(),
      line: () => line ??= _openLine(phone),
    ),
  );
}

/// The page over the lock screen begins without an account, so as to be there
/// soon. It gets one only when the alarm is off, and keeps it to its end.
Future<WakeApi?> _openLine(WakePhone phone) async {
  try {
    // The plugins hold up whatever moves meanwhile, such as the room getting
    // light.
    await Future<void>.delayed(const Duration(seconds: 1));
    await phone.loadPlugins();
    final account = await _openAccount();
    return account.uid == null ? null : account.wake;
  } catch (error, stack) {
    unawaited(reportError(error, stack));
    return null;
  }
}

/// Goes between this phone and the account while the app is closed, in an
/// engine of its own: see WakeCourier.kt and DuitWake.swift. It tells that they
/// got up, or for a `sync` has the phone ring by what was changed elsewhere.
@pragma('vm:entry-point')
void wakeCourier(List<String> tasks) {
  final phone = WakePhone();
  unawaited(
    _optional(
      () => tasks.contains('sync')
          ? _asAccount(
              (account) => _followRoster(account, phone),
              asDevice: true,
            )
          : _asAccount((account) async {
              if (account.uid == null) return;
              await WakeCourier(phone: phone, api: account.wake).run();
            }),
    ).whenComplete(phone.close),
  );
}

/// With the parts of the app that see to it while it is open.
Future<void> _followRoster(_Account account, WakePhone phone) async {
  if (account.uid == null || !await LocalBox.init(DutyRecords.boxName)) return;
  final store = Get.put(DutyStore());
  // Where the account has another roster, somebody has to say which to go by.
  if (store.records.owner != account.uid) return;
  final watch = WakeWatch(phone);
  await watch.look();
  final keeper = Get.put(WakeKeeper(store: store, watch: watch));
  if (!keeper.isOn.value) return;
  Get.put(account.client());
  final sync = Get.put(
    DutySyncService.firebase(
      store,
      sendPicture: Get.put(PrivatePictures.firebase()).send,
    ),
  );
  await Get.put(WakeReporter.firebase(store: store, keeper: keeper, sync: sync))
      .follow();
  // The home screen shows the same roster.
  await HomeWidgetPlatform().saveDuties(
    WidgetDuty.of(
      store.roster.value,
      today: DateTime.now().toUtc().seoulWallTime,
      timing: store.timing.value,
    ),
  );
}

final _hasStarted = Completer<void>();

/// Somebody who gets up may be quicker than the app.
void _openRoster() => unawaited(
  _hasStarted.future.then(
    (_) => HomeWidgetService.ensureRegistered().handleLink(
      Uri.parse('dutyit://duty'),
    ),
  ),
);

/// The app's own line to the server. Its first page brings it along.
Future<WakeApi?> _appLine() async {
  await _hasStarted.future;
  await WidgetsBinding.instance.endOfFrame;
  return Get.isRegistered<ApiClient>() ? WakeApi(Get.find<ApiClient>()) : null;
}

void _watchLocalChanges() {
  final preferences = [
    AppSettingsService.storageBoxName,
    SearchFilterService.storageBoxName,
    JobFilterService.storageBoxName,
    VolunteerFilterService.storageBoxName,
    DutyRecords.boxName,
  ].map(LocalBox.new).toList();
  for (final box in preferences) {
    box.onSaveFailure = () => AppUtils.showSnackBar(
      box.isAvailable
          ? '변경 사항을 저장하지 못했어요. 저장 공간을 확보하고 앱으로 돌아와 주세요.'
          : '기존 설정을 읽지 못해 이번 변경은 앱을 닫으면 사라져요.',
    );
  }
  final registrations = LocalBox(CalendarService.registeredEventsBoxName);
  // Keep retrying across route and account changes, including a trip to
  // system settings to free up storage. Never retry a failed initial read.
  AppLifecycleListener(
    onResume: () {
      for (final box in [...preferences, registrations]) {
        unawaited(box.retryFailedSave());
      }
    },
  );
}

Future<void> _prepare() async {
  await Future.wait([
    _loadEnvironment(),
    _initFirebase(),
    for (final name in {
      ...SplashViewController.storageBoxNames,
      DutyRecords.boxName,
    })
      LocalBox.init(name),
  ], eagerError: true);
  _readAt = DateTime.now();
}

/// When what is kept on this phone was read.
DateTime? _readAt;

Future<void> _loadEnvironment() async {
  if (!dotenv.isInitialized) await dotenv.load();
  final server = Uri.tryParse(dotenv.env['server'] ?? '');
  if (server == null ||
      !server.isScheme('https') && !server.isScheme('http') ||
      server.host.isEmpty) {
    throw const FormatException('Missing or invalid server address');
  }
}

Future<void> _optional(Future<void> Function() action) async {
  try {
    await action();
  } catch (error, stack) {
    unawaited(reportError(error, stack));
  }
}

Future<Widget> _start() async {
  if (!Get.isRegistered<AuthService>()) Get.put(AuthService(), permanent: true);
  final themeMode = ThemeModeService.ensureRegistered();
  // Keep the first screen attributed to this account, as long as the native
  // analytics plugin does not take its time.
  final identity = Get.find<AuthService>().syncAnalyticsUserId().timeout(
    const Duration(milliseconds: 300),
    onTimeout: () {},
  );

  final observers = <NavigatorObserver>[BottomBarSafeArea.pageObserver];
  try {
    observers.add(
      FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
    );
  } catch (error, stack) {
    unawaited(reportError(error, stack));
  }
  // The app does not need analytics, push, or background work to open.
  unawaited(_optional(_configureNotificationPresentation));
  if (!kIsWeb) {
    unawaited(
      _optional(
        () => BackgroundFetch.registerHeadlessTask(backgroundFetchHeadlessTask),
      ),
    );
    unawaited(_optional(initPlatformState));
  }

  /* App Links & Universal Links */
  EventDeepLinkService.ensureRegistered();
  unawaited(_optional(_initDeepLinks));

  /* Push taps: open what the push is about */
  PushNavigationService.ensureRegistered();
  unawaited(_optional(_initPushNavigation));

  /* Siri: pages it opens wait for the main screen, as links do */
  SiriBridgeService.ensureRegistered();

  /* Home-screen widgets: pages they open wait for the main screen too */
  HomeWidgetService.ensureRegistered();
  if (!_hasStarted.isCompleted) _hasStarted.complete();

  // Out of sight, as when a push woke it up, the app goes no further.
  await Future.wait([identity, WidgetsBinding.instance.endOfFrame]);
  final isLate =
      DateTime.now().difference(_readAt!) > const Duration(seconds: 2);
  // What was changed on another device since came in without it: see
  // DuitWakeCourier.swift.
  if (isLate && WakeKeeper.isBuiltIn) {
    await LocalBox(DutyRecords.boxName).refresh();
  }
  SplashBinding.putServices();
  final first = FirstStart.current!;
  await first.look();

  return GetMaterialApp(
    useInheritedMediaQuery: true,
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: themeMode.mode,
    debugShowCheckedModeBanner: false,
    title: "듀잇 - Du it!",
    // Everything is read by now. Only who has yet to say what to see first
    // goes by the splash once more.
    initialRoute: first.isAsking.value ? Routes.SPLASH : Routes.MAIN,
    getPages: AppPages.routes,
    builder: (context, child) {
      return TouchOrigin(
        child: AppSystemUi(
          child: DuoLayout(
            child: OwnDutyColors(
              child: Overlay(
                initialEntries: [OverlayEntry(builder: (_) => child!)],
              ),
            ),
          ),
        ),
      );
    },
    navigatorObservers: observers,
  );
}

Future<void> _configureNotificationPresentation() =>
    FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

/// A tapped push opens what it is about: from a cold start, once the main
/// screen is up; from the background, at once. One that comes while the app
/// is open is shown inside it on Android, which does not show it itself.
Future<void> _initPushNavigation() async {
  FirebaseMessaging.onMessageOpenedApp.listen(_openPush);
  FirebaseMessaging.onMessage.listen((message) {
    if (SilentPush.receive(message.data)) return;
    PushNavigationService.ensureRegistered().receiveInForeground(
      title: message.notification?.title ?? message.data['title'] as String?,
      body: message.notification?.body ?? message.data['body'] as String?,
      data: message.data,
    );
  });
  final initial = await FirebaseMessaging.instance.getInitialMessage();
  if (initial != null) _openPush(initial);
}

void _openPush(RemoteMessage message) => _openPushData(message.data);

void _openPushData(Map<String, dynamic> data) {
  unawaited(PushNavigationService.ensureRegistered().open(data));
  unawaited(
    FirebaseAnalytics.instance.logEvent(
      name: 'push_open',
      parameters: {'type': data['type']?.toString() ?? 'unknown'},
    ),
  );
}

Future<void> _initDeepLinks() async {
  final appLinks = AppLinks();

  Uri? initial;
  try {
    initial = await appLinks.getInitialLink().timeout(
      const Duration(seconds: 5),
    );
  } catch (error, stack) {
    unawaited(reportError(error, stack));
  }
  final initialStr = initial?.toString();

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

    unawaited(_optional(() => _handleUri(uri)));
  }, onError: (Object error, StackTrace stack) => reportError(error, stack));
  if (initial != null) await _handleUri(initial);
}

Future<void> _handleUri(Uri uri) async {
  if (HomeWidgetService.ensureRegistered().handleLink(uri)) return;
  // From a push that Android left to us: see DataPushReceiver.
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      uri.scheme == 'dutyit' &&
      uri.host == 'push') {
    return _openPushData(uri.queryParameters);
  }

  if (AppLink.fromUri(uri) case final link?) {
    AppLinkService.ensureRegistered().open(link);
    return;
  }

  final link = eventLink(uri);
  if (link == null) return;
  if (link.inApp) {
    unawaited(EventDeepLinkService.ensureRegistered().openEvent(link.id));
  } else {
    unawaited(WebPage.open(uri.toString()));
  }
  await FirebaseAnalytics.instance.logEvent(
    name: link.inApp ? 'deep_link_event_detail' : 'deep_link_visitEvent',
    parameters: {'id': link.id.toString()},
  );
}

Future<void> _initFirebase() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  FlutterError.onError = (errorDetails) {
    FlutterError.presentError(errorDetails);
    unawaited(
      reportError(errorDetails.exception, errorDetails.stack, fatal: true),
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(reportError(error, stack, fatal: true));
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
    await _optional(_backgroundJob);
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
      requiresStorageNotLow: true,
      requiresDeviceIdle: false,
      requiredNetworkType: NetworkType.ANY,
      startOnBoot: true,
    ),
    (String taskId) async {
      try {
        await _optional(_backgroundJob);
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

Future<void> _backgroundJob() => _asAccount((account) async {
  await Future.wait([
    LocalBox.init(HomeViewCache.boxName),
    LocalBox.init(HomeWidgetService.storageBoxName),
  ]);
  final (:uid, :client, :isCurrent, close: _) = account;
  await _refreshHomeWidget(uid: uid, client: client, isCurrent: isCurrent);
  await HomeViewCache().refresh(
    uid: uid,
    isCurrent: isCurrent,
    load: (path) async {
      final result = await client().getEventsByUrl(path);
      return result is RequestSuccess<EventsResponse> && !result.guestFallback
          ? result.data
          : null;
    },
  );
  // Whoever got up without a line to the server may have one by now, and a
  // push that the roster was changed may have got lost.
  if (uid != null && WakeKeeper.isBuiltIn) {
    await WakeCourier(phone: WakePhone(), api: account.wake).run();
    await WakeReporter.current?.follow();
  }
});

/// Who is signed in, for what runs without the app.
typedef _Account = ({
  String? uid,
  ApiClient Function() client,
  bool Function() isCurrent,
  Future<void> Function() close,
});

extension on _Account {
  WakeApi get wake => WakeApi(client());
}

Future<void> _asAccount(
  Future<void> Function(_Account account) act, {
  bool asDevice = false,
}) async {
  final account = await _openAccount(asDevice: asDevice);
  try {
    await act(account);
  } finally {
    await account.close();
  }
}

/// Signs in [asDevice] for what the account takes from this very phone alone.
Future<_Account> _openAccount({bool asDevice = false}) async {
  WidgetsFlutterBinding.ensureInitialized();

  await Future.wait([
    _loadEnvironment(),
    LocalBox.init(AuthService.storageBoxName),
    _initFirebase(),
  ], eagerError: true).timeout(const Duration(seconds: 15));

  if (!Get.isRegistered<AuthService>()) Get.lazyPut(() => AuthService());

  final auth = FirebaseAuth.instance;
  final uid = (await auth.authStateChanges().first.timeout(
    const Duration(seconds: 5),
  ))?.uid;
  var sessionChanged = false;
  final subscription = auth.authStateChanges().listen((user) {
    if (user?.uid != uid) sessionChanged = true;
  });
  bool isCurrent() => !sessionChanged && uid == auth.currentUser?.uid;
  ApiClient? headlessClient;
  ApiClient client() =>
      Get.isRegistered<ApiClient>()
            ? Get.find<ApiClient>()
            : headlessClient ??= ApiClient(background: true, asDevice: asDevice)
        ..onStart();
  return (
    uid: uid,
    client: client,
    isCurrent: isCurrent,
    close: () async {
      await subscription.cancel();
      headlessClient?.onDelete();
      headlessClient?.dispose();
    },
  );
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
      box: LocalBox(HomeWidgetService.storageBoxName),
    );
    if (store.owner == uid &&
        !store.isOlderThan(HomeWidgetService.backgroundAge)) {
      return;
    }
    final WidgetSchedule? schedule = await store.load(client());
    if (schedule == null) return;
    await store.save(schedule, owner: uid, isCurrent: isCurrent);
  } catch (error, stack) {
    unawaited(reportError(error, stack));
  }
}
