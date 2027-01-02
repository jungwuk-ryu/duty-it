import 'dart:async';
import 'dart:developer' as developer;

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_offers.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/under_duties_keeper.dart';
import 'package:duty_it/app/services/home_widget/widget_d_day.dart';
import 'package:duty_it/app/services/home_widget/widget_duty.dart';
import 'package:duty_it/app/services/home_widget/widget_handover.dart';
import 'package:duty_it/app/services/home_widget/widget_link.dart';
import 'package:duty_it/app/services/home_widget/widget_paper.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule.dart';
import 'package:duty_it/app/services/home_widget/widget_schedule_store.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/home_widget/widget_together.dart';
import 'package:duty_it/app/services/in_app_review_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

/// The app's side of its home-screen widgets: keeps what they show up to
/// date, opens what is tapped on them, and offers to add them.
class HomeWidgetService extends GetxService with WidgetsBindingObserver {
  HomeWidgetService({
    HomeWidgetPlatform? platform,
    FirebaseAuth? auth,
    LocalBox? box,
    Future<WidgetSchedule?> Function(WidgetScheduleStore store)? loadSchedule,
    void Function(WidgetLink link)? open,
    Future<void> Function(HomeWidgetOffer offer)? presentOffer,
    bool Function()? canPresent,
    void Function(String name, Map<String, Object> parameters)? logEvent,
    DateTime Function()? now,
  }) : platform = platform ?? HomeWidgetPlatform(),
       _firebaseAuth = auth,
       _givenBox = box,
       _loadSchedule = loadSchedule ?? _loadBookmarks,
       _open = open ?? _openInApp,
       _presentOffer = presentOffer ?? HomeWidgetOfferSheet.show,
       _canPresent = canPresent ?? isScreenFree,
       _logEvent = logEvent ?? _logAnalytics,
       _now = now ?? DateTime.now;

  static const storageBoxName = 'homeWidget';
  static const _hideNamesKey = 'hideNames';
  static const _pinsDutyKey = 'pinsDuty';
  static const _showsPaperKey = 'showsPaper';
  static const _installedKey = 'installed';

  /// Coming back to the app loads the bookmarks again only after this long.
  static const _resumeAge = Duration(minutes: 10);

  /// The job that runs without the app loads them this often at most.
  static const backgroundAge = Duration(hours: 6);

  /// The kind of employer the new-postings widget follows unless told
  /// otherwise.
  static const defaultFacility = FacilityType.hospital;

  final HomeWidgetPlatform platform;
  final FirebaseAuth? _firebaseAuth;
  final LocalBox? _givenBox;
  final Future<WidgetSchedule?> Function(WidgetScheduleStore store)
  _loadSchedule;
  final void Function(WidgetLink link) _open;
  final Future<void> Function(HomeWidgetOffer offer) _presentOffer;
  final bool Function() _canPresent;
  final void Function(String name, Map<String, Object> parameters) _logEvent;
  final DateTime Function() _now;

  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;

  late final LocalBox _box;
  late final WidgetScheduleStore _store;
  late final HomeWidgetOffers _offers;
  final _ready = Completer<void>();
  final _settingsLock = Lock();
  StreamSubscription<User?>? _authSubscription;
  Worker? _jobFilterWorker;
  Timer? _refreshTimer;
  Timer? _offerTimer;

  late final _duties = WidgetHandover(
    make: _dutiesNow,
    save: platform.saveDuties,
  );
  late final _together = WidgetHandover(
    make: () => together?.toJson(),
    save: platform.saveTogether,
  );
  late final _dDay = WidgetHandover(
    make: () async => (await dDayNow())?.toJson(),
    save: platform.saveDDay,
  );
  late final _paper = WidgetHandover(
    make: () => _readable == null || _takesPaper.value == null
        ? null
        : WidgetPaper.of(paperShown),
    save: platform.savePaper,
  );

  /// What stands under the duties of the widgets that show weeks.
  late final underDuties = UnderDutiesKeeper(
    box: _ready.future.then((_) => _box),
    store: () => _readable,
    schedule: schedule,
    currentUid: () => _auth.currentUser?.uid,
    readNow: readNow,
    save: platform.saveUnderDuties,
  );
  String? _uid;
  int _revision = 0;

  /// Taken off while the bookmarks load, whose answer may still have them.
  final _letGo = <BookmarkedItem>{};

  bool _navigationReady = false;
  WidgetLink? _pendingLink;

  /// What the widget has, as last loaded while the app runs.
  final Rxn<WidgetSchedule> schedule = Rxn();

  /// The widgets on the home screen; null until the system says.
  final Rxn<List<InstalledWidget>> installed = Rxn();

  /// Whether the widgets leave out the names of hospitals and events.
  final RxBool hidesNames = false.obs;

  /// Whether the next duty stays in the notification shade.
  final RxBool pinsDuty = false.obs;

  /// Whether the duties lie on the same paper as in the calendar, where there
  /// are weeks of them.
  final RxBool showsPaper = true.obs;

  /// Whether they can here; null until the system says.
  final _takesPaper = RxnBool();

  /// Whether the bookmark tab tells about the schedule widget.
  final RxBool showsBanner = false.obs;

  // Auth resets force-delete Get services; links outlive them.
  static HomeWidgetService ensureRegistered() =>
      Get.isRegistered<HomeWidgetService>()
      ? Get.find<HomeWidgetService>()
      : Get.put(HomeWidgetService(), permanent: true);

  /// The registered service, for screens that tell it what changed.
  static HomeWidgetService? get current => Get.isRegistered<HomeWidgetService>()
      ? Get.find<HomeWidgetService>()
      : null;

  bool get isSupported => platform.isSupported;

  /// Whether this system has room for the app's widgets.
  bool get isAvailable => installed.value != null;

  @override
  void onInit() {
    super.onInit();
    if (!isSupported) return;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  Future<void> _start() async {
    final opened = _givenBox != null || await LocalBox.init(storageBoxName);
    _box = _givenBox ?? LocalBox(storageBoxName);
    _store = WidgetScheduleStore(platform: platform, box: _box, now: _now);
    _offers = HomeWidgetOffers(box: _box, now: _now);
    // A broken or newer setting must never turn off name hiding.
    final hides = _box.read<Object?>(_hideNamesKey);
    hidesNames.value = !opened || (hides != null && hides != false);
    pinsDuty.value = _box.read<Object?>(_pinsDutyKey) == true;
    showsPaper.value = _box.read<Object?>(_showsPaperKey) != false;
    underDuties.recall(_box);
    _uid = _auth.currentUser?.uid;
    _ready.complete();
    if (isClosed) return;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (user?.uid == _uid || user?.uid != _auth.currentUser?.uid) return;
      _uid = user?.uid;
      unawaited(_onAccountChanged());
    });
    // Subscribe before awaiting the native side: the account can change
    // while the widget is still taking down the last signed-in user's data.
    if (!opened || _store.needsClear(_uid)) await _store.clear();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    _jobFilterWorker?.dispose();
    _refreshTimer?.cancel();
    _offerTimer?.cancel();
    _duties.stop();
    _together.stop();
    _dDay.stop();
    _paper.stop();
    underDuties.stop();
    _navigationReady = false;
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      // A duty just put in is on the home screen before its owner is.
      for (final file in [_duties, _together, _dDay, _paper]) {
        if (file.isWaiting) unawaited(file.refresh());
      }
      // The months looked at meanwhile may have told of more.
      if (_navigationReady && state == AppLifecycleState.inactive) {
        unawaited(underDuties.refresh());
      }
      return;
    }
    if (!_navigationReady) return;
    if (isSupported) {
      unawaited(_duties.refresh());
      unawaited(_together.refresh());
      unawaited(_dDay.refresh());
      unawaited(_paper.refresh());
      unawaited(underDuties.look());
      // The system's settings may let it be seen only now.
      if (pinsDuty.value) unawaited(_saveSettings());
    }
    unawaited(refreshSchedule(olderThan: _resumeAge));
    unawaited(refreshInstalled());
  }

  /// The main screen is up, with a session: the widgets get what the app has,
  /// and what was tapped on them meanwhile opens.
  void markNavigationReady() {
    _navigationReady = true;
    final pending = _pendingLink;
    _pendingLink = null;
    if (pending != null) _open(pending);
    if (!isSupported) return;
    _jobFilterWorker?.dispose();
    if (Get.isRegistered<JobFilterService>()) {
      _jobFilterWorker = debounce(
        Get.find<JobFilterService>().filterRx,
        (_) => _saveSettings(),
        time: const Duration(milliseconds: 500),
      );
    }
    _followDuties();
    unawaited(_saveSettings());
    unawaited(refreshSchedule());
    unawaited(refreshInstalled());
  }

  // ---------- Duties ----------

  /// Whether there are duties to show, or a nurse to put them in.
  bool get hasDuties => switch (DutyStore.current) {
    final store? => store.isNurse || store.hasDuties,
    null => false,
  };

  /// Whether the next duty can stay in the notification shade. Once there, it
  /// can be taken out whatever became of the roster.
  bool get canPinDuty => platform.hasNotices && (hasDuties || pinsDuty.value);

  /// Whether there are friends to have days off with, or a place for them.
  bool get hasFriends =>
      hasDuties && (FriendService.current?.isOffered.value ?? false);

  /// The app starts over with another store when the account changes. The
  /// roster itself belongs to the phone, and stays on its home screen.
  void _followDuties() {
    underDuties.follow();
    final store = DutyStore.current;
    if (store == null) {
      _duties.stop();
      _together.stop();
      _dDay.stop();
      _paper.stop();
      return;
    }
    _duties.follow([store.roster, store.timing]);
    _together.follow([store.roster, ?FriendService.current?.book]);
    _dDay.follow([?DecorBook.current?.decor, store.roster]);
    _paper.follow([?DecorBook.current?.decor, showsPaper, _takesPaper]);
  }

  /// A roster that could not be read this time is still there, and so is what
  /// the widgets have of it.
  DutyStore? get _readable => switch (DutyStore.current) {
    final store? when store.isReadable && !isClosed => store,
    _ => null,
  };

  /// Now by Korea's wall clock.
  DateTime readNow() => _now().toUtc().seoulWallTime;

  Map<String, Object?>? _dutiesNow() => switch (_readable) {
    final store? => WidgetDuty.of(
      store.roster.value,
      today: readNow(),
      timing: store.timing.value,
    ),
    null => null,
  };

  /// The days off with friends, as far as they and I have rosters.
  WidgetTogether? get together => switch ((_readable, FriendService.current)) {
    (final store?, final friends?) => WidgetTogether.of(
      now: readNow(),
      roster: store.roster.value,
      friends: friends.book.value.friends,
      rosters: friends.book.value.rosters,
    ),
    _ => null,
  };

  /// Whether there can be a day to count down to.
  bool get hasDDay =>
      Get.isRegistered<DecorController>() &&
      Get.find<DecorController>().isOffered;

  /// The day that is counted down to, without what stands beside it.
  WidgetDDay? get dDay => switch ((_readable, DecorBook.current)) {
    (final store?, final book?) => WidgetDDay.of(
      book.decor.value.dDay,
      now: readNow(),
      roster: store.isNurse ? store.roster.value : null,
    ),
    _ => null,
  };

  /// The same with its picture, which takes a moment to read.
  @visibleForTesting
  Future<WidgetDDay?> dDayNow() async {
    final now = dDay;
    final shown = now?.dDay;
    if (now == null || shown == null) return now;
    final picture = await _besideDDay(shown);
    return WidgetDDay(dDay: shown, moments: now.moments, picture: picture);
  }

  Future<WidgetDDayPicture?> _besideDDay(DDay dDay) async {
    final book = DecorBook.current;
    try {
      if (dDay.image case final image?) {
        final file = await book?.fileOf(image);
        return file == null ? null : (file: file, isPhoto: true);
      }
      final file = switch (book?.decor.value.itemById(dDay.sticker)) {
        final OwnItem item => await book?.fileOf(item.image),
        final PackItem item => Uint8List.sublistView(
          await rootBundle.load(
            item.picture(
              Get.isRegistered<DecorController>()
                  ? Get.find<DecorController>().poseOn(dDay.date)
                  : ItemPose.day,
              isNight: false,
            ),
          ),
        ),
        null => null,
      };
      return file == null ? null : (file: file, isPhoto: false);
    } catch (_) {
      // The day counts without it as well.
      return null;
    }
  }

  /// The calendar as it is decorated, if it lies on a paper that widgets here
  /// can lie on as well.
  Decor? get papered => switch (DecorBook.current?.decor.value) {
    final decor? when _takesPaper.value == true && decor.paper != null => decor,
    _ => null,
  };

  /// The same, unless the widgets are to stay plain.
  Decor? get paperShown => showsPaper.value ? papered : null;

  // ---------- Schedule ----------

  static Future<WidgetSchedule?> _loadBookmarks(WidgetScheduleStore store) =>
      store.load(Get.find<ApiClient>());

  /// Loads the bookmarks for the widget, unless what it has is newer than
  /// [olderThan]. Failing, the widget keeps what it has.
  Future<bool> refreshSchedule({Duration? olderThan}) async {
    if (!isSupported) return false;
    await _ready.future;
    if (isClosed) return false;
    final uid = _auth.currentUser?.uid;
    if (olderThan != null &&
        !_store.needsClear(uid) &&
        _store.owner == uid &&
        !_store.isOlderThan(olderThan)) {
      return false;
    }
    final revision = ++_revision;
    _letGo.clear();
    bool isCurrent() =>
        !isClosed && revision == _revision && _auth.currentUser?.uid == uid;
    try {
      var loaded = uid == null
          ? WidgetSchedule.signedOut(now: _now())
          : await _loadSchedule(_store);
      for (final item in _letGo) {
        loaded = loaded?.without(item);
      }
      if (loaded == null ||
          !await _store.save(loaded, owner: uid, isCurrent: isCurrent) ||
          !isCurrent()) {
        return false;
      }
      schedule.value = loaded;
      if (uid != null) {
        await _offers.noteFirstBookmarks(uid, any: loaded.items.isNotEmpty);
      }
      _updateBanner();
      return true;
    } catch (error, stack) {
      developer.log(
        'Failed to refresh the schedule widget',
        error: error,
        stackTrace: stack,
      );
      return false;
    }
  }

  /// Takes this account's bookmarks and friends off the home screen, before
  /// anything else can be shown there.
  Future<void> clear() async {
    if (!isSupported) return;
    await _ready.future;
    _revision++;
    _refreshTimer?.cancel();
    _offerTimer?.cancel();
    schedule.value = null;
    showsBanner.value = false;
    await Future.wait([
      _store.clear(),
      _together.replace(WidgetTogether.nobody.toJson()),
      underDuties.clear(),
    ]);
  }

  Future<void> _onAccountChanged() async {
    await clear();
    if (!_navigationReady) return;
    unawaited(_together.refresh());
    unawaited(underDuties.refresh());
    await refreshSchedule();
  }

  /// A bookmark changed anywhere in the app, or through Siri: that of [item],
  /// where it is known which.
  void onBookmarkChanged({
    required bool isBookmarked,
    BookmarkedItem? item,
    bool fromSiri = false,
  }) {
    if (!isSupported) return;
    if (item != null && !isBookmarked) {
      _letGo.add(item);
      schedule.value = schedule.value?.without(item);
    }
    // Several in a row load once.
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 700), () async {
      if (await refreshSchedule() && isBookmarked && !fromSiri) {
        await _offerSchedule();
      }
    });
  }

  // ---------- Settings ----------

  Future<void> setHidesNames(bool hides) => _change(
    _hideNamesKey,
    hidesNames,
    hides,
    publish: () => _publishSettings(hides: hides),
  );

  /// False if it could not be kept, which the person is told.
  Future<bool> setPinsDuty(bool pins) => _change(
    _pinsDutyKey,
    pinsDuty,
    pins,
    publish: () => _publishSettings(pins: pins),
  );

  Future<bool> setShowsPaper(bool shows) => _change(
    _showsPaperKey,
    showsPaper,
    shows,
    publish: () => _paper.replace(WidgetPaper.of(shows ? papered : null)),
  );

  /// Has the widgets drawn anew from what the app has now, for somebody whose
  /// home screen kept an old picture. False if it could not be.
  Future<bool> redraw() async {
    if (!isSupported) return false;
    await _ready.future;
    if (isClosed) return false;
    await Future.wait([
      _duties.again(),
      _together.again(),
      _dDay.again(),
      _paper.again(),
      underDuties.again(),
    ]);
    unawaited(refreshSchedule());
    // All of them read the settings.
    return _settingsLock.synchronized(
      () async => !isClosed && await _publishSettings(),
    );
  }

  Future<bool> _change(
    String key,
    RxBool setting,
    bool value, {
    required Future<bool> Function() publish,
  }) async {
    if (!isSupported) return false;
    await _ready.future;
    return _settingsLock.synchronized(() async {
      if (isClosed) return false;
      final stored = _box.read<Object?>(key);
      try {
        await _box.write(key, value);
        if (await publish()) {
          setting.value = value;
          return true;
        }
      } catch (_) {
        // Restore the switch and the stored setting together.
      }
      final restore = stored == null
          ? _box.remove(key)
          : _box.write(key, stored);
      await restore.catchError((_) {});
      if (!isClosed) AppUtils.showSnackBar('위젯 설정을 저장하지 못했어요. 다시 시도해 주세요.');
      return false;
    });
  }

  /// The native side reads them again, and draws all it shows anew.
  Future<void> _saveSettings() async {
    if (!isSupported) return;
    await _ready.future;
    await _settingsLock.synchronized(() async {
      if (!isClosed) await _publishSettings();
    });
  }

  Future<bool> _publishSettings({bool? hides, bool? pins}) async {
    final server = dotenv.isInitialized ? dotenv.env['server'] : null;
    if (server == null) return false;
    final regions = Get.isRegistered<JobFilterService>()
        ? Get.find<JobFilterService>().filter.workRegions
        : const <WorkRegion>{};
    return platform.saveSettings({
      'version': WidgetSchedule.version,
      'server': server,
      'hidesNames': hides ?? hidesNames.value,
      'jobRegions': WidgetRegions.codes(regions),
      // Not said where it could not be read: what is there stays then.
      if (platform.hasNotices && _box.isAvailable)
        'pinsDuty': pins ?? pinsDuty.value,
    });
  }

  // ---------- New postings ----------

  /// The job list showed the postings under [filter] as of [at].
  void jobsSeen(JobFilter filter, {required DateTime at}) {
    // One that leaves out some employment types, careers or shifts has not
    // shown all that a widget counts.
    if (filter.careerFilters.isNotEmpty ||
        filter.employmentTypes.isNotEmpty ||
        filter.shifts.isNotEmpty) {
      return;
    }
    unawaited(
      platform.jobsSeen(
        at: at,
        regions: WidgetRegions.codes(filter.workRegions),
        facilities: WidgetText.facilityCodes(filter.facilityTypes),
      ),
    );
  }

  // ---------- Links ----------

  /// Opens what [uri] says if it comes from a widget, or could.
  bool handleLink(Uri uri) {
    final link = WidgetLink.parse(uri);
    if (link == null) return false;
    if (WidgetLink.source(uri) case final from?) {
      _logEvent('home_widget_open', {'from': from});
    } else if (link is WidgetEventLink) {
      return false; // A shared link, which has its own way in.
    }
    if (_navigationReady) {
      _open(link);
    } else {
      _pendingLink = link;
    }
    return true;
  }

  static void _openInApp(WidgetLink link) {
    switch (link) {
      case WidgetEventLink(:final eventId):
        unawaited(
          PushNavigationService.ensureRegistered().open({'eventId': eventId}),
        );
      case WidgetJobLink(:final jobPostingId):
        unawaited(
          PushNavigationService.ensureRegistered().open({
            'jobPostingId': jobPostingId,
          }),
        );
      case WidgetJobListLink(:final regions, :final facilities, :final sort):
        if (!Get.isRegistered<JobViewController>()) return;
        Get.find<JobViewController>().openWith((
          filter: JobFilter(
            workRegions: regions,
            facilityTypes: facilities,
            showClosed: false,
          ),
          sort: sort,
        ));
        MainViewController.showTab(1);
      case WidgetCalendarLink(:final day, :final bookmarksOnly):
        MainViewController.showTab(3);
        if (!Get.isRegistered<CalendarViewController>()) return;
        Get.find<CalendarViewController>().openFor(
          bookmarksOnly: bookmarksOnly,
          day: day,
        );
        // A nurse's calendar has no list under it: the day opens over it.
        if (day != null && Get.find<MainViewController>().isInDutySpace) {
          Get.find<DutySpaceController>().requestedDay.value =
              AppUtils.calendarDay(day);
        }
      case WidgetDutyLink(:final day, :final adds):
        _openRoster(day: day, adds: adds);
      case WidgetTogetherLink():
        unawaited(seeTogether(scope: FriendScope.everyone));
      case WidgetDDayLink():
        _openDDay();
      case WidgetBookmarksLink():
        MainViewController.showTab(2);
        if (!Get.isRegistered<BookmarkViewController>()) return;
        Get.find<BookmarkViewController>().selectedTab = BookmarkContentTab.job;
      case WidgetWakeLink():
        AppLinkService.ensureRegistered().open(const WakeAlarmsLink());
    }
  }

  static void _openDDay() {
    if (!Get.isRegistered<DecorController>()) return;
    final decor = Get.find<DecorController>();
    if (decor.dDay case final dDay?) {
      _openRoster(day: dDay.date, adds: false);
    } else {
      MainViewController.showTab(MainViewController.calendar);
      // Until somebody says what they do, there is nothing to decorate.
      if (decor.isOffered) decor.start(tool: DecorTool.dDay);
    }
  }

  static void _openRoster({required DateTime? day, required bool adds}) {
    MainViewController.showTab(MainViewController.calendar);
    final store = DutyStore.current;
    if (store == null || !Get.isRegistered<CalendarViewController>()) return;
    final calendar = Get.find<CalendarViewController>();
    if (!Get.find<MainViewController>().isInDutySpace) {
      // Anyone can take the widget, and it stays when the role changes. A
      // link does not decide that somebody is a nurse.
      if (adds) {
        unawaited(DutyRoleSheet.show(Get.context!));
      } else {
        calendar.showDay(day ?? DateTime.now(), animate: false);
        if (day != null) {
          Get.find<DutySpaceController>().requestedDay.value =
              AppUtils.calendarDay(day);
        }
      }
    } else if (adds) {
      var first = day ?? kstToday();
      while (store.roster.value.typeOn(first) != null) {
        first = DutyRoster.dayAfter(first);
      }
      calendar.showDay(first, animate: false);
      unawaited(
        DutyAddSheet.show(
          Get.context!,
          visit: const AssistantVisit(screen: 'CALENDAR'),
        ),
      );
    } else if (day != null) {
      calendar.showDay(day, animate: false);
      Get.find<DutySpaceController>().requestedDay.value = AppUtils.calendarDay(
        day,
      );
    } else {
      calendar.showToday(animate: false);
      store.unfoldCard();
    }
  }

  // ---------- Adding widgets ----------

  bool isInstalled(HomeWidgetKind kind) =>
      installed.value?.any((widget) => widget.kind == kind) ?? false;

  Future<void> refreshInstalled() async {
    if (!isSupported) return;
    await _ready.future;
    final (widgets, takesPaper) = await (
      platform.installed(),
      platform.takesPaper(),
    ).wait;
    if (widgets == null || isClosed) return;
    installed.value = widgets;
    _takesPaper.value = takesPaper;
    _updateBanner();

    final counts = <String, int>{};
    for (final (:kind, :size) in widgets) {
      counts.update('${kind.code}_$size', (n) => n + 1, ifAbsent: () => 1);
    }
    final before = _box.read<Map<String, dynamic>>(_installedKey) ?? const {};
    for (final name in {...before.keys, ...counts.keys}) {
      final last = before[name];
      final change = (counts[name] ?? 0) - (last is int ? last : 0);
      if (change == 0) continue;
      _logEvent(change > 0 ? 'home_widget_added' : 'home_widget_removed', {
        'widget': name,
      });
    }
    // Losing analytics counters must not fail a startup or resume.
    await _box.write(_installedKey, counts).catchError((_) {});
  }

  /// Another introduction came up today: the widgets wait for another day.
  Future<void> noteIntroduction() async {
    if (!isSupported) return;
    await _ready.future;
    await _offers.markIntroduced();
  }

  bool _mayOffer(HomeWidgetKind kind) =>
      !isClosed &&
      installed.value != null &&
      !isInstalled(kind) &&
      !_offers.wasOffered(kind, _auth.currentUser?.uid) &&
      !_offers.introducedToday &&
      _canPresent();

  Future<void> _offerSchedule() async {
    final bookmarks = schedule.value;
    if (bookmarks == null ||
        bookmarks.items.length < 2 ||
        bookmarks.upcoming(_now()) == null ||
        _askedForReview ||
        !_mayOffer(HomeWidgetKind.schedule)) {
      return;
    }
    await _offer(const HomeWidgetOffer(HomeWidgetKind.schedule));
  }

  /// The job list now follows [filter], which the person just set.
  void onJobFilterApplied(JobFilter filter) {
    if (!isSupported ||
        (filter.workRegions.isEmpty && filter.facilityTypes.isEmpty)) {
      return;
    }
    // The list comes back and loads first.
    _offerTimer?.cancel();
    _offerTimer = Timer(const Duration(milliseconds: 1500), () async {
      await _ready.future;
      if (!_mayOffer(HomeWidgetKind.newJobs)) return;
      await _offer(
        HomeWidgetOffer(
          HomeWidgetKind.newJobs,
          regions: filter.workRegions,
          facilities: filter.facilityTypes.isEmpty
              ? const {defaultFacility}
              : filter.facilityTypes,
        ),
      );
    });
  }

  /// From the bookmark tab's banner.
  Future<void> openBannerOffer() =>
      _offer(const HomeWidgetOffer(HomeWidgetKind.schedule));

  Future<void> dismissBanner() async {
    showsBanner.value = false;
    _logOffer(HomeWidgetKind.schedule, 'dismissed');
    await _offers.markOffered(HomeWidgetKind.schedule, _auth.currentUser?.uid);
  }

  Future<void> _offer(HomeWidgetOffer offer) async {
    // However it closes, it does not come again.
    await _offers.markOffered(offer.kind, _auth.currentUser?.uid);
    await _offers.markIntroduced();
    _updateBanner();
    _logOffer(offer.kind, 'shown');
    await _presentOffer(offer);
  }

  /// Adds the widget through the system's own dialog where there is one.
  /// Otherwise the person has to, and is shown how.
  Future<bool> add(HomeWidgetOffer offer) async {
    _logOffer(offer.kind, 'accepted');
    return await platform.canPin() &&
        await platform.pin(
          offer.kind,
          size: offer.size,
          regions: WidgetRegions.codes(offer.regions),
          facilities: WidgetText.facilityCodes(offer.facilities),
        );
  }

  void _logOffer(HomeWidgetKind kind, String action) =>
      _logEvent('home_widget_offer', {'widget': kind.code, 'action': action});

  void _updateBanner() {
    final uid = _auth.currentUser?.uid;
    showsBanner.value =
        uid != null &&
        installed.value != null &&
        !isInstalled(HomeWidgetKind.schedule) &&
        _offers.hadBookmarks(uid) &&
        !_offers.wasOffered(HomeWidgetKind.schedule, uid) &&
        schedule.value?.upcoming(_now()) != null;
  }

  bool get _askedForReview =>
      Get.isRegistered<InAppReviewService>() &&
      Get.find<InAppReviewService>().hasJustAsked;

  /// Nothing else has the screen: no page the person went on to fill in, no
  /// keyboard, dialog or sheet.
  @visibleForTesting
  static bool isScreenFree() {
    final context = Get.context;
    final navigator = Get.key.currentState;
    if (context == null || navigator == null) return false;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    Route<dynamic>? top;
    navigator.popUntil((route) {
      top = route;
      return true; // Only looks.
    });
    return (lifecycle == null || lifecycle == AppLifecycleState.resumed) &&
        top is! PopupRoute &&
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorStateOfType<EditableTextState>() ==
            null &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
  }

  static void _logAnalytics(String name, Map<String, Object> parameters) =>
      unawaited(
        FirebaseAnalytics.instance.logEvent(name: name, parameters: parameters),
      );
}

/// A widget to add, following [regions] and [facilities] if it lists
/// postings.
class HomeWidgetOffer {
  const HomeWidgetOffer(
    this.kind, {
    this.size,
    this.regions = const {},
    this.facilities = const {},
  });

  final HomeWidgetKind kind;

  /// How large, where that decides what the widget says.
  final HomeWidgetSize? size;

  bool get isForLockScreen => size == HomeWidgetSize.lock;
  final Set<WorkRegion> regions;
  final Set<FacilityType> facilities;
}
