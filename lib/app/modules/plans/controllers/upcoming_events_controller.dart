import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_sorting_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';

/// The events of the next weeks one can still sign up for, for somebody's days
/// off to be held against. They load once something asks for them.
class UpcomingEventsController extends GetxController {
  UpcomingEventsController({FirebaseAuth? auth, DateTime Function()? now})
    : _firebaseAuth = auth,
      _now = now ?? DateTime.now;

  final FirebaseAuth? _firebaseAuth;
  FirebaseAuth get _auth => _firebaseAuth ?? FirebaseAuth.instance;
  final DateTime Function() _now;
  StreamSubscription<User?>? _authSubscription;

  /// Hardly any roster is out for longer.
  static const _ahead = Duration(days: 62);

  /// As many as the server gives at once. Two months have had fewer.
  static const _most = 100;

  /// How long a list is good for, and how soon to try again after the server
  /// could not be reached.
  static const _fresh = Duration(hours: 6);
  static const _pause = Duration(minutes: 10);

  /// The first to begin on top.
  final RxList<Rx<Event>> events = RxList();
  final _bookmarkChanges = BookmarkChanges();
  DateTime? _askAgainAt;
  int _revision = 0;

  @override
  void onInit() {
    super.onInit();
    // They carry the bookmarks of an account.
    var lastUid = _auth.currentUser?.uid;
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (isClosed || lastUid == user?.uid) return;
      lastUid = user?.uid;
      if (_revision == 0) return;
      events.clear();
      unawaited(_load());
    });
  }

  @override
  void onClose() {
    unawaited(_authSubscription?.cancel());
    super.onClose();
  }

  /// Loads them unless that was done a short while ago.
  void ensureFresh() {
    final next = _askAgainAt;
    if (next == null || !_now().isBefore(next)) unawaited(_load());
  }

  Future<void> _load() async {
    final revision = ++_revision;
    _askAgainAt = _now().add(_pause);
    _bookmarkChanges.restart();
    final today = kstToday(now: _now());
    final result = await Get.find<ApiClient>().getEvents(
      field: EventSortingType.eventStartSoon.field,
      size: _most,
      withoutClosed: true,
      eventDateFrom: today,
      eventDateTo: today.add(_ahead),
    );
    if (isClosed || revision != _revision) return;
    if (result is! RequestSuccess<EventsResponse>) return;
    _askAgainAt = _now().add(_fresh);
    events.value = [
      for (final event in result.data.events)
        _bookmarkChanges.event(event).obs
          ..needsBookmarkRefresh = result.guestFallback,
    ];
  }

  void applyEventBookmark(int eventId, bool isBookmarked) {
    _bookmarkChanges.add(eventId, isBookmarked);
    for (final event in events) {
      if (event.value.id != eventId) continue;
      event.value = event.value.copyWith(isBookmarked: isBookmarked);
    }
  }
}
