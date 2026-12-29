import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:get/get.dart';

/// The diary of whoever holds this phone: a page a day, for the days they want
/// to keep something of.
///
/// It is written here, with or without an account. Patients may come up in it,
/// so nothing takes it along by itself: it leaves this phone only locked, once
/// somebody asks for that.
class DiaryBook extends GetxService {
  DiaryBook({
    required this._store,
    LocalBox? box,
    DiaryPhotos? photos,
    this._now = DateTime.now,
  }) : _box = box ?? LocalBox(boxName),
       photos = photos ?? DiaryPhotos();

  static DiaryBook? get current =>
      Get.isRegistered<DiaryBook>() ? Get.find<DiaryBook>() : null;

  /// Apart from the roster, whose box goes to the account.
  static const boxName = 'diary';
  static const _prefix = 'page/';

  final DutyStore _store;
  final LocalBox _box;
  final DateTime Function() _now;
  final DiaryPhotos photos;

  /// Whether the pages could be read; null until that is known.
  final isReadable = Rxn<bool>();

  /// Every page there is.
  final pages = Rx(const <DiaryDay, DiaryPage>{});

  @override
  void onInit() {
    super.onInit();
    unawaited(_open());
  }

  Future<void> _open() async {
    await _box.initStorage;
    if (isClosed) return;
    pages.value = {
      for (final key in _box.keys)
        if (key.startsWith(_prefix))
          if (DiaryPage.fromValue(_box.read<Map<String, dynamic>>(key))
              case final page?)
            page.at: page,
    };
    isReadable.value = _box.isAvailable;
    if (_box.isAvailable) {
      unawaited(
        photos.keepOnly({for (final page in pages.value.values) ?page.photo}),
      );
    }
  }

  static String _keyOf(DiaryDay at) =>
      '$_prefix${at.role.code}/${AppUtils.formatIsoDate(at.day)}';

  /// Whose pages there are to see and to write, going by what the person does
  /// now; null for nobody's.
  DiaryRole? get role => isReadable.value ?? false
      ? DiaryRole.of(_store.settings.value.role)
      : null;

  DiaryPage? find(DiaryDay at) => pages.value[at];

  /// The pages of [role], the last day first; only those of [month] if there is
  /// one.
  List<DiaryPage> pagesOf(DiaryRole role, {DateTime? month}) => [
    for (final page in pages.value.values)
      if (page.role == role &&
          (month == null ||
              page.day.year == month.year && page.day.month == month.month))
        page,
  ]..sort((a, b) => b.day.compareTo(a.day));

  /// Puts [fields] on the page of a day, or takes them off where they are null.
  /// A page with nothing left on it is gone.
  void edit(DiaryDay at, Map<String, Object?> fields) {
    final now = _now().toUtc().seoulWallTime;
    final before = find(at);
    var page = (before ?? DiaryPage.blank(at.role, at.day)).edited(
      fields,
      now: now,
    );
    // With the first word it is at the same place as the last time.
    if (at.role == DiaryRole.student &&
        before?.writtenAt == null &&
        page.writtenAt != null &&
        page.place.isEmpty) {
      page = page.edited({DiaryPage.placeField: placeBefore(at.day)}, now: now);
    }
    if (page.isEmpty) {
      remove(at);
    } else if (page != before) {
      put(page);
    }
  }

  /// Has [page] be the one of its day.
  void put(DiaryPage page) {
    pages.value = {...pages.value, page.at: page};
    unawaited(_box.write(_keyOf(page.at), page.value).catchError((_) {}));
  }

  void remove(DiaryDay at) {
    if (find(at) == null) return;
    pages.value = {...pages.value}..remove(at);
    unawaited(_box.remove(_keyOf(at)).catchError((_) {}));
  }

  /// Where the practice before [day] was. It is mostly the same one for weeks.
  String placeBefore(DateTime day) =>
      pagesOf(DiaryRole.student)
          .where(
            (page) => page.day.isBefore(day) && page.place.trim().isNotEmpty,
          )
          .firstOrNull
          ?.place ??
      '';

  // ---------- Which days have one ----------

  /// The duties that were over at [now], by Korea's wall clock.
  Iterable<DutyShift> _endedDuties(DateTime now) =>
      _store.roster.value.work.where((shift) => !shift.end.isAfter(now));

  /// The last duty that was over at [now].
  DutyShift? lastDuty(DateTime now) => _endedDuties(now).lastOrNull;

  /// Whether there is something to write on a day: after a duty, or on any day
  /// so far for a student.
  bool isDue(DiaryDay at, {required DateTime now}) => switch (at.role) {
    DiaryRole.nurse => _endedDuties(now).any((shift) => shift.day == at.day),
    DiaryRole.student => !at.day.isAfter(now),
  };

  /// The days to leaf through: those with a page, and those one may be written
  /// for. A student was not at practice every day, so of these there is only
  /// today.
  List<DateTime> daysOf(DiaryRole role, {required DateTime now}) => {
    for (final at in pages.value.keys)
      if (at.role == role) at.day,
    ...switch (role) {
      DiaryRole.nurse => _endedDuties(now).map((shift) => shift.day),
      DiaryRole.student => [AppUtils.calendarDay(now)],
    },
  }.toList()..sort();
}
