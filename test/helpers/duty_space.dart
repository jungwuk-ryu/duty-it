import 'dart:async';
import 'dart:math';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/diary/phone_lock.dart';
import 'package:duty_it/app/services/duty/duty_phone_calendar.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/pictures/picture_files.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:duty_it/app/services/plans/plan_book.dart';
import 'package:duty_it/app/services/plus/plus_purchases.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/services/server_outage.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

import 'diary_keys.dart';
import 'duty_account.dart';
import 'duty_rosters.dart';
import 'fake_app_settings.dart';
import 'fake_device_calendar.dart';
import 'fake_firebase_auth.dart';
import 'fake_friend_server.dart';
import 'fake_wake_phone.dart';
import 'friend_line.dart';
import 'job_line.dart';
import 'memory_box.dart';
import 'own_pictures.dart';
import 'plus_line.dart';
import 'plus_shop.dart';
import 'vault_line.dart';

/// The phone's own calendar, and whether the system lets us read it.
class FakePhoneCalendar extends GetxService implements CalendarService {
  bool isAllowed = true;
  int checks = 0;

  /// What somebody says when they are asked for it.
  bool willAllow = true;
  int asked = 0;

  List<dcp.Event> events = [];
  Map<String, String> names = {};

  /// The calendars [names] does not tell enough of.
  List<dcp.Calendar> calendars = [];

  /// The span that was looked at last.
  (DateTime, DateTime)? looked;

  /// How often it was looked at.
  int looks = 0;

  /// What became of Duit's own events there, by their IDs.
  final registered = <String, String>{};

  @override
  String? getRegisteredEventId(String id) => registered[id];

  @override
  final revision = 0.obs;

  @override
  Future<bool> checkPermission() async {
    checks++;
    return isAllowed;
  }

  @override
  Future<bool> requestPermission() async {
    if (isAllowed) return true;
    asked++;
    return isAllowed = willAllow;
  }

  @override
  Future<List<dcp.Event>> retrieveEvents(DateTime start, DateTime end) async {
    looked = (start, end);
    looks++;
    return events;
  }

  @override
  Future<List<dcp.Calendar>> getCalendars() async => [
    for (final MapEntry(key: id, value: name) in names.entries)
      dcp.Calendar(id: id, name: name, readOnly: false),
    ...calendars,
  ];

  @override
  Future<bool> isGalaxy() async => false;

  @override
  Future<Set<String>> hiddenCalendars() async => {
    for (final calendar in calendars)
      if (calendar.hidden) calendar.id,
  };

  @override
  Future<List<dcp.Calendar>> getWritableCalendars() async => [
    for (final calendar in await getCalendars())
      if (!calendar.readOnly) calendar,
  ];

  @override
  Future<String> createLocalCalendar() async {
    names['made'] = '듀잇';
    return 'made';
  }

  @override
  Future<CalendarAccess> access() async => isAllowed
      ? CalendarAccess.allowed
      : asked > 0
      ? CalendarAccess.refused
      : CalendarAccess.unasked;

  @override
  Future<bool> isRefusedForGood() async =>
      await access() == CalendarAccess.refused;

  /// The appointments the app put into it, which the months show.
  List<dcp.Event> written = [];

  /// How many minutes before each of them it reminds, by their titles.
  final reminders = <String, int>{};
  bool canRemind = true;

  /// Lets it take one only once this is completed.
  Completer<void>? holdsBack;

  @override
  Future<({String eventId, bool isReminded})> write({
    required String calendarId,
    required String title,
    required DateTime startDate,
    required DateTime endDate,
    bool isAllDay = false,
    int? remindMinutes,
  }) async {
    await holdsBack?.future;
    final id = 'written-$title';
    written = [
      ...written,
      dcp.Event(
        eventId: id,
        instanceId: id,
        calendarId: calendarId,
        title: title,
        startDate: startDate,
        endDate: endDate,
        isAllDay: isAllDay,
        availability: dcp.EventAvailability.busy,
        status: dcp.EventStatus.confirmed,
        isRecurring: false,
      ),
    ];
    final isReminded = canRemind && remindMinutes != null;
    if (isReminded) reminders[title] = remindMinutes;
    revision.value++;
    return (eventId: id, isReminded: isReminded);
  }

  @override
  Future<void> remove(String eventId) async {
    written = [
      for (final event in written)
        if (event.eventId != eventId) event,
    ];
    revision.value++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The tabs, remembering which were asked for.
class FakeTabs extends GetxController implements MainViewController {
  final opened = <int>[];

  @override
  bool isInDutySpace = true;

  @override
  RxInt pageIndex = MainViewController.dutyCalendar.obs;

  @override
  void changeTab(int index) {
    opened.add(index);
    pageIndex.value = index;
  }

  int menuClosures = 0;

  @override
  void closeEndDrawer() => menuClosures++;

  @override
  String getUserName() => userName.value;
  final userName = '나이트요정'.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The calendar tab's months, each with the same [data].
class FakeMonths extends CalendarViewController {
  FakeMonths(DateTime day) : super(auth: FakeFirebaseAuth(), initialDate: day);

  CalendarMonthData data = const CalendarMonthData(settled: true);

  @override
  ({List<Event> events, List<JobPosting> jobs}) bookmarksSeen = (
    events: const [],
    jobs: const [],
  );

  @override
  // Keeps no storage and follows no account.
  // ignore: must_call_super
  void onInit() {}

  @override
  Stream<CalendarMonthData> loadMonth(DateTime month) {
    final written = switch (Get.find<CalendarService>()) {
      final FakePhoneCalendar phone => phone.written,
      _ => const <dcp.Event>[],
    };
    return Stream.value(
      written.isEmpty
          ? data
          : CalendarMonthData(
              events: data.events,
              jobs: data.jobs,
              deviceEvents: [...data.deviceEvents, ...written],
              settled: data.settled,
              failed: data.failed,
            ),
    );
  }
}

class _Guest extends GetxService implements AuthService {
  bool isIn = false;

  @override
  bool listsDevices = false;

  @override
  bool isLoggined() => isIn;
  @override
  AppUser? get appUser => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Home extends GetxController implements HomeViewController {
  final _notification = false.obs;
  @override
  HomeTab selectedTab = HomeTab.event;
  @override
  bool get hasNewNotification => _notification.value;
  @override
  void scrollUpEventList() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The duty space with a roster in memory alone, at a time that stands still.
class DutySpaceFixture {
  DutySpaceFixture._(this.now);

  /// Korea's wall clock.
  DateTime now;

  late final DutyStore store;
  late final DutySpaceController space;
  late final FakeMonths calendar;
  final phoneCalendar = FakePhoneCalendar();

  /// The phone the duties can be written into, by [duties].
  final phone = FakeDeviceCalendar();
  late final DutyPhoneCalendar duties;

  /// Appointments, which go into [phoneCalendar] or stay in Duit.
  late final PlanBook plans;
  final tabs = FakeTabs();
  final settings = FakeAppSettings();

  /// There for a fixture opened with an account.
  late final DutySyncService sync;

  /// There for a fixture opened with friends.
  late final FriendService friends;

  /// There for one whose server also knows of waking each other.
  late final WakeHelp help;

  /// There for a fixture opened with a line to the postings.
  late final CandidacyBook book;

  /// What the calendar is decorated with, and the ways to do it.
  late final DecorBook decorBook;
  late final DecorController decor;

  /// There for a fixture that is to be [open]ed with it.
  late final CalendarGuide guide;

  /// There for a fixture opened with a line to what an account may use.
  late final PlusService plus;
  late final PlusPurchases purchases;

  /// There for a fixture opened with photos for a diary.
  late final DiaryBook diary;

  /// There for one opened with a phone that locks it, too.
  late final DiaryLock diaryLock;

  /// There for one opened with a line to the accounts' locked diaries, with
  /// what the phone keeps of its key.
  late final DiaryVault vault;
  final safe = FakeSafe();

  /// There for one opened with a phone that rings.
  late final WakeKeeper wake;

  final _auth = _Guest();

  /// Whether the server is one that knows of the duty space.
  set hasNewServer(bool value) => _auth.listsDevices = value;

  /// Signs a guest in, as the login page does before it closes.
  void signIn(FriendLine line, FakePerson person) {
    line
      ..me = person
      ..signIns.add('A');
    _auth.isIn = true;
  }

  /// The same for one who is to make items of photos.
  void signInFor(PlusLine line) {
    line
      ..uid = 'A'
      ..signIns.add('A');
    _auth.isIn = true;
  }

  /// The same for one with a diary.
  void signInWithDiary(VaultLine line, {String uid = 'A'}) {
    line
      ..uid = uid
      ..signIns.add(uid);
    _auth.isIn = true;
  }

  /// The same for one whose roster goes with the account.
  void signInWithRoster(FakeDutyApi line) {
    line.uid = 'A';
    _auth.isIn = true;
  }

  /// Why the server is silent, for whoever looks.
  ServerOutage outage = const ServerOutage.offline();

  /// Opens the space at [now] for the roster [ids] stand for from [first] on.
  /// With [account] the phone is signed in there, with [friends] it has the line
  /// to a server that knows of friends, with [jobs] to one of postings, and with
  /// [plus] to one that takes items made of photos, whose [pictures] it keeps,
  /// and sells more room for them in the [shop].
  /// A [diary] keeps its photos there, and goes to the account over a [vault].
  /// The [wake] phone is there to ring, which it does not before it is turned on.
  /// Whoever comes to the calendar for the first time [isGuided] through it.
  static Future<DutySpaceFixture> open({
    String now = '2026-12-08 12:00',
    String first = '2026-12-01',
    String ids = '',
    List<DutyType> types = const [],
    FakeDutyApi Function(DateTime Function() now)? account,
    FriendLine Function(DateTime Function() now)? friends,
    JobLine? jobs,
    PlusLine? plus,
    FakePlusShop? shop,
    PictureFiles? pictures,
    PictureFiles? diary,
    PhoneLock? phoneLock,
    VaultLine? vault,
    FakeWakePhone? wake,
    bool isGuided = false,
  }) async {
    Get.testMode = true;
    final box = LocalBox.open(LocalBox.storageFactory('dutySpace'));
    await box.initStorage;
    final fixture = DutySpaceFixture._(dutyTime(now));
    DateTime clock() => fixture.now.subtract(const Duration(hours: 9));

    Get
      ..put<AppSettingsService>(fixture.settings)
      ..put<CalendarService>(fixture.phoneCalendar)
      ..put<AuthService>(fixture._auth)
      ..put<HomeViewController>(_Home())
      ..put<MainViewController>(fixture.tabs);
    fixture.calendar = FakeMonths(fixture.now);
    Get.put<CalendarViewController>(fixture.calendar);
    fixture.store = Get.put(DutyStore(box: box, now: clock));
    types.forEach(fixture.store.saveType);
    fixture.fill(first, ids);
    if (account != null) {
      final api = account(clock);
      Get.put<ApiClient>(api);
      fixture.sync = Get.put(
        DutySyncService(
          store: fixture.store,
          api: api,
          isOffered: () => true,
          currentUid: () => api.uid,
          authChanges: const Stream.empty(),
          findOutage: () async => fixture.outage,
          now: clock,
          random: Random(1),
        ),
      );
    }
    if (jobs != null) {
      fixture.book = Get.put(
        CandidacyBook(
          store: fixture.store,
          api: jobs,
          isOffered: () => jobs.isOffered,
          currentUid: () => jobs.uid,
          now: clock,
        ),
      );
    }
    fixture.duties = Get.put(
      DutyPhoneCalendar(
        store: fixture.store,
        plugin: fixture.phone,
        now: clock,
      ),
    );
    fixture.plans = Get.put(PlanBook(box: box));
    if (plus != null) {
      fixture._auth.isIn = plus.uid != null;
      fixture.plus = Get.put(
        PlusService(
          api: plus,
          box: box,
          isOffered: () => true,
          currentUid: () => plus.uid,
          authChanges: plus.signIns.stream,
          now: clock,
        ),
      );
      await fixture.plus.check();
      if (shop != null) {
        fixture.purchases = Get.put(
          PlusPurchases(
            plus: fixture.plus,
            api: plus,
            shop: shop,
            box: box,
            now: clock,
          ),
        );
        await fixture.purchases.look();
      }
    }
    fixture.decorBook = Get.put(
      DecorBook(
        store: fixture.store,
        pictures: pictures == null
            ? null
            : Get.put(
                PrivatePictures(
                  files: pictures,
                  line: FakePictureLine(account: null),
                  now: clock,
                ),
              ),
        now: clock,
      ),
    );
    if (diary != null) {
      final diaryBox = LocalBox.open(
        LocalBox.storageFactory(DiaryBook.boxName),
      );
      fixture.diary = Get.put(
        DiaryBook(
          store: fixture.store,
          box: diaryBox,
          photos: DiaryPhotos(files: diary),
          now: clock,
        ),
      );
      if (phoneLock != null) {
        fixture.diaryLock = Get.put(
          DiaryLock(
            book: fixture.diary,
            box: LocalBox.open(MemoryStorage()),
            phone: phoneLock,
            now: clock,
          ),
        );
      }
      if (vault != null) {
        if (account == null) Get.put<ApiClient>(vault);
        fixture._auth.isIn = vault.uid != null;
        fixture.vault = Get.put(
          DiaryVault(
            book: fixture.diary,
            account: DiaryAccount(
              api: vault,
              currentUid: () => vault.uid,
              files: vault.files,
            ),
            serverKeeps: () => vault.keepsDiaries,
            currentUid: () => vault.uid,
            authChanges: vault.signIns.stream,
            box: diaryBox,
            safe: fixture.safe,
            locker: QuickLocker(),
            appVersion: () async => '1',
            now: clock,
            random: Random(1),
          ),
        );
        await fixture.vault.check();
      }
      // Its pages are read.
      for (var i = 0; i < 50; i++) {
        await null;
      }
    }
    if (wake != null) {
      fixture.wake = Get.put(
        WakeKeeper(
          store: fixture.store,
          watch: wake.watch,
          now: clock,
          askForNotices: () async => PermissionStatus.granted,
        ),
      );
      await fixture.wake.handIn();
    }
    fixture.space = Get.put(DutySpaceController(clock: clock));
    fixture.decor = Get.put(DecorController());
    if (isGuided) fixture.guide = Get.put(CalendarGuide());
    if (friends != null) {
      final line = friends(() => fixture.now);
      fixture.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      fixture.friends = Get.put(
        FriendService(
          store: fixture.store,
          api: FriendApi(line),
          isOffered: () => true,
          currentUid: () => line.me == null ? null : 'A',
          authChanges: line.signIns.stream,
          isOnWeb: line.isOnWeb,
          now: clock,
          box: LocalBox.open(LocalBox.storageFactory(FriendService.boxName)),
        ),
      );
      if (line.server.wake != null) {
        fixture.help = Get.put(
          WakeHelp(
            store: fixture.store,
            api: WakeApi(line),
            isOffered: () => true,
            currentUid: () => line.me == null ? null : 'A',
            authChanges: line.signIns.stream,
            now: clock,
          ),
        );
      }
      // Their first look at the server.
      for (var i = 0; i < 50; i++) {
        await null;
      }
    }
    return fixture;
  }

  /// Puts duties in from [first] on, `-` where there is none.
  void fill(String first, String ids) {
    if (ids.trim().isEmpty) return;
    store.setDuties({
      for (final MapEntry(key: day, value: entry) in dutyRoster(
        first,
        ids,
      ).days.entries)
        day: entry.typeId,
    });
  }

  String? dutyOn(String day) => store.roster.value.dayOf(dutyDate(day)).typeId;

  DateTime get today => AppUtils.calendarDay(now);
}

/// Puts everything of a [DutySpaceFixture] away.
void closeDutySpace() {
  Get
    ..deleteAll(force: true)
    ..reset();
}

/// Taps what may be further down the page.
Future<void> tapDown(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Shows [page] on a phone's screen, with no motion to wait for unless it
/// [moves]. It can lead to the [routes].
Future<void> pumpDutyPage(
  WidgetTester tester,
  Widget page, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool isDark = false,
  bool settles = true,
  bool moves = false,
  List<GetPage<dynamic>>? routes,
  DuoLayoutData duo = const DuoLayoutData(),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    GetMaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      home: Scaffold(body: page),
      getPages: routes,
      // As in main.dart: the snack bars sit on an overlay above the navigator.
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: !moves,
          textScaler: TextScaler.linear(textScale),
          displayFeatures: duo.displayFeatures(MediaQuery.of(context)),
        ),
        child: DuoLayoutScope(
          data: duo,
          child: OwnDutyColors(
            child: Overlay(
              initialEntries: [OverlayEntry(builder: (_) => child!)],
            ),
          ),
        ),
      ),
    ),
  );
  if (settles) await tester.pumpAndSettle();
}
