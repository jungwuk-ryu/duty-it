import 'dart:async';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/widgets/date_selection_bottom_modal.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

class CalendarViewController extends GetxController {
  static const String _cacheStorageName = "calendarCache";

  /// Stored months carry this prefix; anything else is from an older version.
  static const String _cachePrefix = 'v2:';

  /// Months kept in memory, enough to swipe back and forth through a year in
  /// each scope without reloading.
  static const int _memoryMonths = 48;

  CalendarViewController({FirebaseAuth? auth, DateTime? initialDate})
    : _auth = auth ?? FirebaseAuth.instance,
      _initialDate = initialDate ?? DateTime.now();

  final FirebaseAuth _auth;
  final RxInt _sessionRevision = 0.obs;

  /// Fires when the calendar's events must be loaded again, dropping any
  /// load already under way: on a new sign-in, or when a bookmark changes.
  Stream<int> get sessionChanges => _sessionRevision.stream;
  StreamSubscription<User?>? _authSubscription;
  late final RxnString _uid = RxnString(_auth.currentUser?.uid);

  static const int initPage = 2000;
  final DateTime _initialDate;
  late final Rx<DateTime> _currentDate = _initialDate.obs;
  late final Rx<DateTime> _selectedDay = AppUtils.calendarDay(_initialDate).obs;

  /// The month pages, while the calendar is up.
  PageController? _pages;

  late Future<GetStorage> _cacheStorageFuture;
  // Kept in the order used, so that the least recent leaves first.
  final _memory = <String, _CachedMonth>{};
  final _deviceMemory = <String, List<dcp.Event>>{};

  /// The month on screen.
  DateTime get currentDate => _currentDate.value;

  set currentDate(DateTime value) => _currentDate.value = value;

  DateTime monthForPage(int page) =>
      DateUtils.addMonthsToMonthDate(_initialDate, page - initPage);

  int pageForMonth(DateTime month) =>
      initPage + DateUtils.monthDelta(_initialDate, month);

  /// The month pages for a calendar coming up. Its tab is taken down while
  /// another one shows, so each time they start on the month it was left on.
  PageController openPages() =>
      _pages = PageController(initialPage: pageForMonth(currentDate));

  void closePages(PageController pages) {
    // The calendar may be up again while the last one still fades out.
    if (_pages == pages) _pages = null;
    pages.dispose();
  }

  AppSettingsService get _settings => Get.find<AppSettingsService>();

  bool get isSignedIn => _uid.value != null;

  /// Whether a home-screen widget opened the calendar for bookmarks only or
  /// for everything. It holds until the person switches or leaves the
  /// calendar; their own setting stays as it was.
  final Rxn<bool> _openedForBookmarks = Rxn();
  Stream<bool?> get openedScopeChanges => _openedForBookmarks.stream;

  bool get _wantsBookmarksOnly =>
      _openedForBookmarks.value ?? _settings.calendarBookmarkedOnly.value;

  /// Whether the calendar shows only bookmarks, which need an account.
  bool get showsBookmarksOnly => isSignedIn && _wantsBookmarksOnly;

  /// Shows [day], or today, with bookmarks only or with everything for now.
  void openFor({required bool bookmarksOnly, DateTime? day}) {
    _openedForBookmarks.value = bookmarksOnly;
    showDay(day ?? DateTime.now(), animate: false);
  }

  void returnToOwnScope() {
    if (_openedForBookmarks.value != null) _openedForBookmarks.value = null;
  }

  /// Whose events the calendar loads, and whether only their bookmarks. A
  /// change empties it at once, rather than leaving one account's or scope's
  /// events up while the next loads.
  String get scope {
    final uid = _auth.currentUser?.uid;
    final bookmarks = uid != null && _wantsBookmarksOnly;
    return '${uid ?? '-'}|${bookmarks ? 'bookmarks' : 'all'}';
  }

  CalendarLayers get layers => CalendarLayers(
    eventDays: _settings.calendarEventDays.value,
    recruitment: _settings.calendarRecruitment.value,
    jobs: _settings.calendarJobs.value,
  );

  /// Switches between bookmarks and everything; without an account, offers
  /// to sign in instead, since bookmarks need one.
  void toggleBookmarksOnly() {
    if (!isSignedIn) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    _setBookmarksOnly(!showsBookmarksOnly);
  }

  void showEverything() => _setBookmarksOnly(false);

  void _setBookmarksOnly(bool on) {
    _settings.calendarBookmarkedOnly.value = on;
    returnToOwnScope();
  }

  void showAllLayers() {
    _settings.calendarEventDays.value = true;
    _settings.calendarRecruitment.value = true;
    _settings.calendarJobs.value = true;
  }

  void toggleLayer(CalendarLayer layer) {
    final setting = switch (layer) {
      CalendarLayer.eventDays => _settings.calendarEventDays,
      CalendarLayer.recruitment => _settings.calendarRecruitment,
      CalendarLayer.jobs => _settings.calendarJobs,
    };
    setting.value = !setting.value;
  }

  // ---------- Selected day ----------

  /// The selected day, as a calendar day.
  DateTime get selectedDay => _selectedDay.value;

  Stream<DateTime> get selectedDayChanges => _selectedDay.stream;

  bool get isTodaySelected =>
      selectedDay == AppUtils.calendarDay(DateTime.now());

  /// The day [month] shows as selected: the selected day if it is in that
  /// month, otherwise today in this month or its first day.
  DateTime selectedDayIn(DateTime month) {
    final day = _selectedDay.value;
    return DateUtils.isSameMonth(day, month) ? day : defaultDayFor(month);
  }

  DateTime defaultDayFor(DateTime month) {
    final today = AppUtils.calendarDay(DateTime.now());
    return DateUtils.isSameMonth(today, month)
        ? today
        : DateTime.utc(month.year, month.month);
  }

  void selectDay(DateTime day) =>
      _selectedDay.value = AppUtils.calendarDay(day);

  void onPageChanged(int page) {
    currentDate = monthForPage(page);
    if (!DateUtils.isSameMonth(selectedDay, currentDate)) {
      _selectedDay.value = defaultDayFor(currentDate);
    }
  }

  /// Selects [day] and turns to its month: the next month for one of its days
  /// shown at the end of this one, or this month again for today. A month
  /// beside this one slides in, unless [animate] is off; any other is jumped
  /// to.
  void showDay(DateTime day, {bool animate = true}) {
    selectDay(day);
    final month = DateTime(day.year, day.month);
    final pages = _pages;
    if (pages == null || !pages.hasClients) {
      // The calendar comes up on this month.
      currentDate = month;
      return;
    }
    final page = pageForMonth(month);
    final current = pages.page?.round() ?? pages.initialPage;
    if (page == current) return;
    if (animate && (page - current).abs() == 1) {
      pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      pages.jumpToPage(page);
    }
  }

  /// Turns to [month], with the day it shows as selected.
  void showMonth(DateTime month) =>
      showDay(selectedDayIn(month), animate: false);

  void showToday({bool animate = true}) =>
      showDay(DateTime.now(), animate: animate);

  // ---------- Loading ----------

  /// The month's events and postings, from memory or storage at once and then
  /// from the server. With bookmarks only, months are stored for the account,
  /// so that they show at once on the next launch; everything else is kept
  /// in memory alone, being the same for everyone and large.
  Stream<CalendarMonthData> loadMonth(DateTime month) async* {
    final uid = _auth.currentUser?.uid;
    final revision = _sessionRevision.value;
    final bookmarks = uid != null && _wantsBookmarksOnly;
    final withJobs = _settings.calendarJobs.value;
    bool isCurrentSession() =>
        !isClosed &&
        _auth.currentUser?.uid == uid &&
        _sessionRevision.value == revision;

    final memoryKey = '$scope|${_monthKey(month)}';
    var cached = _memory[memoryKey];
    if (cached == null && bookmarks) {
      cached = await _readStoredMonth(uid, month);
      if (!isCurrentSession()) return;
    }
    var deviceEvents = _deviceMemory[_monthKey(month)] ?? const <dcp.Event>[];
    CalendarMonthData shown({bool settled = false, bool failed = false}) =>
        CalendarMonthData(
          events: cached?.events ?? const [],
          jobs: withJobs ? (cached?.jobs ?? const []) : null,
          deviceEvents: deviceEvents,
          settled: settled,
          failed: failed,
        );
    if (cached != null) yield shown();

    deviceEvents = await _readDeviceEvents(month);
    if (!isCurrentSession()) return;
    _deviceMemory[_monthKey(month)] = deviceEvents;
    if (cached != null) yield shown();

    final api = Get.find<ApiClient>();
    final eventsRequest = api.getEventsForCalendar(
      year: month.year,
      month: month.month,
      bookmarked: bookmarks,
    );
    final jobsRequest = withJobs
        ? api.getJobPostingsForCalendar(
            year: month.year,
            month: month.month,
            bookmarked: bookmarks,
          )
        : null;
    final eventsResult = await eventsRequest;
    final jobsResult = await jobsRequest;
    if (!isCurrentSession()) return;

    final events = eventsResult is RequestSuccess<List<Event>>
        ? eventsResult.data
        : null;
    final jobs = jobsResult is RequestSuccess<List<JobPosting>>
        ? jobsResult.data
        : null;
    if (events == null) _reportFailure(month, eventsResult);
    if (jobsResult != null && jobs == null) _reportFailure(month, jobsResult);
    if (events != null || jobs != null) {
      cached = _CachedMonth(
        bookmarks: bookmarks,
        events: events ?? cached?.events ?? const [],
        jobs: jobs ?? cached?.jobs,
      );
      _remember(memoryKey, cached);
      if (bookmarks) {
        await _storeMonth(uid, month, cached, isCurrentSession);
        if (!isCurrentSession()) return;
      }
    }
    yield shown(
      settled: true,
      failed: events == null || (withJobs && jobs == null),
    );
  }

  /// The month's entries for the layers turned on. An event the app put on
  /// the device's calendar shows once, as the Duit event.
  List<CalendarEntry> entriesFor(CalendarMonthData data) {
    final layers = this.layers;
    final deviceCalendar = Get.find<CalendarService>();
    final copies = layers.eventDays
        ? data.events
              .map((e) => deviceCalendar.getRegisteredEventId(e.id.toString()))
              .whereType<String>()
              .toSet()
        : const <String>{};
    return [
      for (final event in data.events)
        ...CalendarEntry.forEvent(
          event,
          eventDays: layers.eventDays,
          recruitment: layers.recruitment,
        ),
      if (layers.jobs)
        for (final job in data.jobs ?? const <JobPosting>[])
          ...CalendarEntry.forJob(job),
      for (final event in data.deviceEvents)
        if (!copies.contains(event.eventId))
          CalendarEntry.forDeviceEvent(event),
    ];
  }

  Future<void> clearCache() async {
    _sessionRevision.value++;
    _memory.clear();
    _deviceMemory.clear();
    var box = await _cacheStorageFuture;
    await box.erase();
  }

  /// The calendar shows the bookmarked events, so a bookmark changed on any
  /// screen, such as an event's page opened from here, reloads it.
  void applyEventBookmark(int eventId, bool isBookmarked) {
    for (final month in _memory.values) {
      month.events = [
        for (final event in month.events)
          if (event.id != eventId)
            event
          else if (isBookmarked || !month.bookmarks)
            event.copyWith(isBookmarked: isBookmarked),
      ];
    }
    _sessionRevision.value++;
  }

  void applyJobBookmark(int jobId, bool isBookmarked) {
    for (final month in _memory.values) {
      final jobs = month.jobs;
      if (jobs == null) continue;
      month.jobs = [
        for (final job in jobs)
          if (job.id != jobId)
            job
          else if (isBookmarked || !month.bookmarks)
            job.copyWith(isBookmarked: isBookmarked),
      ];
    }
    _sessionRevision.value++;
  }

  void _remember(String key, _CachedMonth month) {
    _memory.remove(key);
    _memory[key] = month;
    while (_memory.length > _memoryMonths) {
      _memory.remove(_memory.keys.first);
    }
  }

  /// The device's own events, or none when its calendar cannot be read: Duit's
  /// events show regardless.
  Future<List<dcp.Event>> _readDeviceEvents(DateTime month) async {
    final deviceCalendar = Get.find<CalendarService>();
    try {
      if (!await deviceCalendar.checkPermission()) return const [];
      if (!_settings.includeDeviceEvents.value) return const [];
      return await deviceCalendar.retrieveEvents(
        AppUtils.startOfMonth(month),
        DateUtils.addMonthsToMonthDate(month, 1),
      );
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st, fatal: false);
      return const [];
    }
  }

  String _monthKey(DateTime month) => '${month.year}-${month.month}';

  String _storageKey(String uid, String kind, DateTime month) =>
      '${_cachePrefix}uid:${Uri.encodeComponent(uid)}:$kind:${_monthKey(month)}';

  Future<_CachedMonth?> _readStoredMonth(String uid, DateTime month) async {
    try {
      final storage = await _cacheStorageFuture;
      final events = storage.read<List>(_storageKey(uid, 'events', month));
      if (events == null) return null;
      final jobs = storage.read<List>(_storageKey(uid, 'jobs', month));
      return _CachedMonth(
        bookmarks: true,
        events: [
          for (final json in events)
            Event.fromJson(Map<String, dynamic>.from(json as Map)),
        ],
        jobs: jobs == null
            ? null
            : [
                for (final json in jobs)
                  JobPosting.fromJson(Map<String, dynamic>.from(json as Map)),
              ],
      );
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st, fatal: false);
      return null;
    }
  }

  Future<void> _storeMonth(
    String uid,
    DateTime month,
    _CachedMonth cached,
    bool Function() isCurrentSession,
  ) async {
    try {
      final storage = await _cacheStorageFuture;
      if (!isCurrentSession()) return;
      await storage.write(_storageKey(uid, 'events', month), [
        for (final event in cached.events) event.toJson(),
      ]);
      final jobs = cached.jobs;
      if (jobs != null) {
        await storage.write(_storageKey(uid, 'jobs', month), [
          for (final job in jobs) job.toJson(),
        ]);
      }
    } catch (e, st) {
      FirebaseCrashlytics.instance.recordError(e, st, fatal: false);
    }
  }

  void _reportFailure(DateTime month, RequestResult<Object?>? result) {
    if (!kDebugMode || result is! RequestFail) return;
    AppUtils.showSnackBar(
      '${month.year}년 ${month.month}월 캘린더를 불러오지 못했어요.\n${result.serverFail?.message ?? ''}',
    );
  }

  @override
  void onInit() {
    super.onInit();
    _cacheStorageFuture = _initStorage();
    var lastUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (user?.uid == lastUid) return;
      lastUid = user?.uid;
      _uid.value = lastUid;
      _sessionRevision.value++;
    });
  }

  @override
  void onClose() {
    _authSubscription?.cancel();
    super.onClose();
  }

  void showDateSelectionBottomModal() {
    showDuitBottomSheet(
      context: Get.context!,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          primary: false,
          child: const DateSelectionBottomModal(),
        ),
      ),
    );
  }

  Future<GetStorage> _initStorage() async {
    await GetStorage.init(_cacheStorageName);
    final storage = GetStorage(_cacheStorageName);
    // Entries from previous versions have no trustworthy owner or shape.
    final legacyKeys = storage
        .getKeys<Iterable<String>>()
        .where((key) => !key.startsWith(_cachePrefix))
        .toList();
    for (final key in legacyKeys) {
      await storage.remove(key);
    }
    return storage;
  }
}

/// A month as last loaded for one account and scope.
class _CachedMonth {
  _CachedMonth({required this.bookmarks, required this.events, this.jobs});

  /// Whether it holds only bookmarks, which an unbookmarked item leaves.
  final bool bookmarks;
  List<Event> events;
  List<JobPosting>? jobs;
}
