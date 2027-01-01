import 'dart:async';
import 'dart:convert';

import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/calendar/widgets/date_selection_bottom_modal.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_settings_service.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/models/app_setting.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class CalendarViewController extends GetxController {
  static const String _cacheStorageName = "calendarCache";

  /// Stored months carry this prefix; anything else is from an older version.
  static const String _cachePrefix = 'v2:';

  // The whole box is rewritten on each save. Bound it across all accounts
  // to two years of event and job lists, at most 6 MiB of JSON in total.
  static const _maxStoredLayers = 48;
  static const _maxLayerBytes = 128 * 1024;
  static const _maxLayerItems = 1024;
  static const _deviceReadTimeout = Duration(seconds: 5);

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

  /// Brings its page back to the top and to today, while it is up.
  VoidCallback? scrollToTop;

  late Future<LocalBox?> _cacheStorageFuture;
  // Kept in the order used, so that the least recent leaves first.
  final _memory = <String, _CachedMonth>{};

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
      _openedForBookmarks.value ?? _own.bookmarkedOnly.value;

  /// The person's own choices, of which a calendar under a roster has others:
  /// whoever opens it looks for the duties.
  _Choices get _own => _isUnderRoster
      ? (
          bookmarkedOnly: _settings.rosterBookmarkedOnly,
          eventDays: _settings.rosterEventDays,
          recruitment: _settings.rosterRecruitment,
          jobs: _settings.rosterJobs,
        )
      : (
          bookmarkedOnly: _settings.calendarBookmarkedOnly,
          eventDays: _settings.calendarEventDays,
          recruitment: _settings.calendarRecruitment,
          jobs: _settings.calendarJobs,
        );

  /// Whether the calendar shows only bookmarks.
  bool get showsBookmarksOnly => _keepsToBookmarks(_uid.value);

  /// Bookmarks need an account. Without one the calendar shows everything
  /// instead, though not under a roster: dozens of events a day would bury
  /// the duties, so there it shows none until everything is asked for.
  bool _keepsToBookmarks(String? uid) =>
      _wantsBookmarksOnly && (uid != null || _isUnderRoster);

  bool get _isUnderRoster => DutyStore.current?.isNurse ?? false;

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
    return '${uid ?? '-'}|${_keepsToBookmarks(uid) ? 'bookmarks' : 'all'}';
  }

  /// The kinds of dates the calendar marks. A widget that opens it for an
  /// event or a posting has them shown under a roster as well.
  CalendarLayers get layers =>
      _isUnderRoster && _openedForBookmarks.value != null
      ? const CalendarLayers()
      : ownLayers;

  /// Those the person has turned on.
  CalendarLayers get ownLayers {
    final own = _own;
    return CalendarLayers(
      eventDays: own.eventDays.value,
      recruitment: own.recruitment.value,
      jobs: own.jobs.value,
    );
  }

  /// Makes what a widget opened the person's own, before they change some of
  /// it: the rest would leave with that.
  void _keepWhatIsShown() {
    final bookmarksOnly = _openedForBookmarks.value;
    if (bookmarksOnly == null || !_isUnderRoster) return;
    showAllLayers();
    _own.bookmarkedOnly.value = bookmarksOnly;
    returnToOwnScope();
  }

  /// Switches between bookmarks and everything; without an account, offers
  /// to sign in instead, since bookmarks need one.
  void toggleBookmarksOnly() {
    if (!isSignedIn && !_isUnderRoster) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    _setBookmarksOnly(!showsBookmarksOnly);
  }

  void showEverything() => _setBookmarksOnly(false);

  void _setBookmarksOnly(bool on) {
    _keepWhatIsShown();
    _own.bookmarkedOnly.value = on;
    returnToOwnScope();
  }

  void showAllLayers() {
    final own = _own;
    own.eventDays.value = true;
    own.recruitment.value = true;
    own.jobs.value = true;
  }

  void toggleLayer(CalendarLayer layer) {
    _keepWhatIsShown();
    final own = _own;
    final setting = switch (layer) {
      CalendarLayer.eventDays => own.eventDays,
      CalendarLayer.recruitment => own.recruitment,
      CalendarLayer.jobs => own.jobs,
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
    final bookmarks = _keepsToBookmarks(uid);
    final withJobs = layers.jobs;
    bool isCurrentSession() =>
        !isClosed &&
        _auth.currentUser?.uid == uid &&
        _sessionRevision.value == revision;

    final memoryKey = '$scope|${_monthKey(month)}';
    var cached = _memory[memoryKey];
    if (cached == null && bookmarks && uid != null) {
      cached = await _readStoredMonth(uid, month);
      if (!isCurrentSession()) return;
    }
    // Permission may have been revoked since this month was last visible.
    // Never replay a device calendar before checking the current permission.
    var deviceEvents = const <dcp.Event>[];
    CalendarMonthData shown({bool settled = false, bool failed = false}) =>
        CalendarMonthData(
          events: cached?.events ?? const [],
          jobs: withJobs ? (cached?.jobs ?? const []) : null,
          deviceEvents: deviceEvents,
          settled: settled,
          failed: failed,
        );
    if (cached != null) yield shown();

    deviceEvents =
        await readDeviceEvents(
          AppUtils.startOfMonth(month),
          DateUtils.addMonthsToMonthDate(month, 1),
        ) ??
        const [];
    if (!isCurrentSession()) return;
    if (bookmarks && uid == null) {
      // There are no bookmarks to ask for.
      yield shown(settled: true);
      return;
    }
    // On first launch after 1.6 the old month has no trustworthy account.
    // Even without a cache, show device events before waiting on the server.
    if (deviceEvents.isNotEmpty) yield shown();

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
      if (bookmarks && uid != null) {
        // Only replace layers the server actually returned.
        await _storeMonth(uid, month, events, jobs, isCurrentSession);
        if (!isCurrentSession()) return;
      }
    }
    yield shown(
      settled: true,
      failed: events == null || (withJobs && jobs == null),
    );
  }

  /// The account's bookmarks in the months that were on the screen since the
  /// app started, those that are over among them.
  ({List<Event> events, List<JobPosting> jobs}) get bookmarksSeen {
    final uid = _auth.currentUser?.uid;
    final events = <int, Event>{};
    final jobs = <int, JobPosting>{};
    for (final MapEntry(key: scope, value: month) in _memory.entries) {
      if (uid == null || !scope.startsWith('$uid|')) continue;
      for (final event in month.events) {
        if (month.bookmarks || event.isBookmarked) events[event.id] = event;
      }
      for (final job in month.jobs ?? const <JobPosting>[]) {
        if (month.bookmarks || job.isBookmarked) jobs[job.id] = job;
      }
    }
    return (events: [...events.values], jobs: [...jobs.values]);
  }

  /// The month's entries for the [layers], or those shown. An event the app put on
  /// the device's calendar shows once, as the Duit event. The device's
  /// [foreign] ones, by the IDs of their instances, are none of one's own.
  List<CalendarEntry> entriesFor(
    CalendarMonthData data, {
    Set<String> foreign = const {},
    CalendarLayers? layers,
  }) {
    layers ??= this.layers;
    final deviceCalendar = Get.find<CalendarService>();
    final events = [
      for (final event in data.events)
        ...CalendarEntry.forEvent(
          event,
          eventDays: layers.eventDays,
          recruitment: layers.recruitment,
        ),
    ];
    // A registration from 1.6 may refer to a date added at bookmark time
    // even when the event had no period. Only a visible event date can
    // stand in for a device event, never a recruitment notice.
    final copies = <String, CalendarEntry>{};
    for (final entry in events) {
      if (entry.type != CalendarEntryType.eventDays) continue;
      final id = deviceCalendar.getRegisteredEventId(
        entry.event!.id.toString(),
      );
      if (id != null) copies[id] = entry;
    }
    return [
      ...events,
      if (layers.jobs)
        for (final job in data.jobs ?? const <JobPosting>[])
          ...CalendarEntry.forJob(job),
      for (final event in data.deviceEvents)
        if (!_sameOccurrence(copies[event.eventId], event))
          CalendarEntry.forDeviceEvent(
            event,
            isForeign: foreign.contains(event.instanceId),
          ),
    ];
  }

  /// A user can move or rename their copy, or make it repeat. Retain its
  /// own agenda entry unless it still matches what the app is displaying.
  bool _sameOccurrence(CalendarEntry? entry, dcp.Event device) {
    if (entry == null || entry.title != device.title || device.isAllDay) {
      return false;
    }
    bool sameMinute(DateTime a, DateTime b) =>
        AppUtils.isSameDay(a, b) && a.hour == b.hour && a.minute == b.minute;
    if (!sameMinute(entry.startDate, device.startDate)) return false;
    if (sameMinute(entry.endDate, device.endDate)) return true;
    // A missing end used the start itself in 1.6 and one hour later in 1.7.
    return entry.startDate == entry.endDate &&
        sameMinute(
          entry.startDate.add(const Duration(hours: 1)),
          device.endDate,
        );
  }

  Future<void> clearCache() async {
    _sessionRevision.value++;
    _memory.clear();
    final box = await _cacheStorageFuture;
    await box?.erase();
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

  /// The device's own events from [first] until [end]. Null when they are
  /// turned off or its calendar cannot be read: Duit's events show regardless.
  Future<List<dcp.Event>?> readDeviceEvents(
    DateTime first,
    DateTime end,
  ) async {
    final deviceCalendar = Get.find<CalendarService>();
    try {
      if (!_settings.includeDeviceEvents.value) return null;
      if (!await deviceCalendar.checkPermission().timeout(_deviceReadTimeout)) {
        return null;
      }
      final hiddenOnPhone = _hiddenOnPhone(deviceCalendar);
      final events = await deviceCalendar
          .retrieveEvents(first, end)
          .timeout(_deviceReadTimeout);
      final hidden = {
        ...(await hiddenOnPhone).difference(
          _settings.shownDeviceCalendars.value.toSet(),
        ),
        ..._settings.hiddenDeviceCalendars.value,
      };
      return [
        for (final event in events)
          if (!hidden.contains(event.calendarId)) event,
      ];
    } catch (e, st) {
      unawaited(reportError(e, st));
      return null;
    }
  }

  /// Their events show where the phone does not say which these are.
  Future<Set<String>> _hiddenOnPhone(CalendarService calendars) async {
    try {
      return await calendars.hiddenCalendars().timeout(_deviceReadTimeout);
    } catch (e, st) {
      unawaited(reportError(e, st));
      return {};
    }
  }

  String _monthKey(DateTime month) => '${month.year}-${month.month}';

  String _storageKey(String uid, String kind, DateTime month) =>
      '${_cachePrefix}uid:${Uri.encodeComponent(uid)}:$kind:${_monthKey(month)}';

  Future<_CachedMonth?> _readStoredMonth(String uid, DateTime month) async {
    final storage = await _cacheStorageFuture;
    if (storage == null) return null;
    final events = _readLayer(
      storage,
      _storageKey(uid, 'events', month),
      Event.fromJson,
    );
    final jobs = _readLayer(
      storage,
      _storageKey(uid, 'jobs', month),
      JobPosting.fromJson,
    );
    if (events == null && jobs == null) return null;
    return _CachedMonth(
      bookmarks: true,
      events: events ?? const [],
      jobs: jobs,
    );
  }

  List<T>? _readLayer<T>(
    LocalBox storage,
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    try {
      final value = storage.read<Object>(key);
      if (value is! List) return null;
      return [for (final item in value) fromJson(item as Map<String, dynamic>)];
    } catch (_, st) {
      // A changed posting format should not discard a readable event list.
      unawaited(
        reportError(const FormatException('Invalid calendar layer'), st),
      );
      return null;
    }
  }

  bool _fits(String key, Object? value) =>
      key.startsWith(_cachePrefix) &&
      value is List &&
      value.length <= _maxLayerItems &&
      value.every(
        (item) => item is Map && item['id'] is int && item['id'] > 0,
      ) &&
      JsonUtf8Encoder().convert({key: value}).length <= _maxLayerBytes;

  Future<void> _storeMonth(
    String uid,
    DateTime month,
    List<Event>? events,
    List<JobPosting>? jobs,
    bool Function() isCurrentSession,
  ) async {
    try {
      final storage = await _cacheStorageFuture;
      if (storage == null || !isCurrentSession()) return;
      final updates = {
        if (events != null && events.length <= _maxLayerItems)
          _storageKey(uid, 'events', month): [
            for (final event in events) event.toJson(),
          ],
        if (jobs != null && jobs.length <= _maxLayerItems)
          _storageKey(uid, 'jobs', month): [
            for (final job in jobs) job.toJson(),
          ],
      }..removeWhere((key, value) => !_fits(key, value));
      if (updates.isEmpty) return;
      final older = storage.keys
          .where((key) => !updates.containsKey(key))
          .toList();
      final excess = older.length + updates.length - _maxStoredLayers;
      // Enqueue evictions and both updates together, before a logout can
      // clear the cache or a parallel month can change the size again.
      await Future.wait([
        for (var i = 0; i < excess; i++) storage.remove(older[i]),
        for (final update in updates.entries)
          storage.write(update.key, update.value),
      ]);
    } catch (e, st) {
      unawaited(reportError(e, st));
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

  Future<LocalBox?> _initStorage() async {
    try {
      if (!await LocalBox.init(_cacheStorageName)) return null;
      final storage = LocalBox(_cacheStorageName);
      // Old installations can have years of previews. Check the newest
      // first and avoid serializing all those too old to be kept.
      final keys = storage.keys.toList();
      var kept = 0;
      final discard = <String>[];
      for (final key in keys.reversed) {
        if (kept < _maxStoredLayers && _fits(key, storage.read<Object>(key))) {
          kept++;
        } else {
          discard.add(key);
        }
      }
      try {
        await Future.wait(discard.map(storage.remove));
      } catch (error, stack) {
        // Keep valid previews available and let the next refresh retry.
        unawaited(reportError(error, stack));
      }
      return storage;
    } catch (e, st) {
      // This future starts before any month is opened, including for guests.
      unawaited(reportError(e, st));
      return null;
    }
  }
}

typedef _Choices = ({
  AppSetting<bool> bookmarkedOnly,
  AppSetting<bool> eventDays,
  AppSetting<bool> recruitment,
  AppSetting<bool> jobs,
});

/// A month as last loaded for one account and scope.
class _CachedMonth {
  _CachedMonth({required this.bookmarks, required this.events, this.jobs});

  /// Whether it holds only bookmarks, which an unbookmarked item leaves.
  final bool bookmarks;
  List<Event> events;
  List<JobPosting>? jobs;
}
