import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/storage/local_box.dart';

extension HomeEventPage on EventsResponse {
  // A missing cursor on a non-terminal page would request page one again.
  bool get hasUsableCursor =>
      !pageInfo.hasNext ||
      (events.isNotEmpty && (pageInfo.nextCursor?.trim().isNotEmpty ?? false));
}

typedef _Snapshot = ({Map<String, dynamic> row, EventsResponse response});

class HomeViewCache {
  static const String boxName = 'homeContainer';
  static const _snapshotKey = 'events_snapshot_v2';
  static const _maxAge = Duration(days: 7);

  // Only the first page (currently five cards) is a startup preview. Bound
  // both item count and encoded size, including URLs and any extra fields.
  static const _maxEvents = 50;
  static const _maxBytes = 256 * 1024;
  final LocalBox _box;

  HomeViewCache({LocalBox? box}) : _box = box ?? LocalBox(boxName);

  _Snapshot? _snapshot(String? uid) {
    final row = _box.read(_snapshotKey);
    if (row == null) return null;
    if (row is Map<String, dynamic> && row.containsKey('uid')) {
      final savedAt = row['savedAt'];
      final now = DateTime.now().millisecondsSinceEpoch;
      // Comparing integers also covers epochs outside Dart's DateTime range.
      if (savedAt is int &&
          savedAt <= now &&
          savedAt > now - _maxAge.inMilliseconds) {
        if (row['uid'] != uid) return null;
        final response = _decode(row);
        if (response != null) return (row: row, response: response);
      }
    }
    // Discard only this unusable preview, never other keys in the box.
    unawaited(_persist(() => _box.remove(_snapshotKey)));
    return null;
  }

  EventsResponse? _decode(Map<String, dynamic> row) {
    try {
      final data = row['response'];
      if (data is! Map<String, dynamic>) return null;
      final url = row['requestUrl'];
      if (url != null && _eventsPath(url) == null) return null;
      final events = data['content'];
      if (events is! List ||
          events.length > _maxEvents ||
          events.any(
            (event) => event is! Map || event['id'] is! int || event['id'] <= 0,
          ) ||
          JsonUtf8Encoder().convert(row).length > _maxBytes) {
        return null;
      }
      final response = EventsResponse.fromJson(data);
      return response.hasUsableCursor ? response : null;
    } catch (_) {
      // Invalid JSON fields, including timestamps or a changed wire format.
      return null;
    }
  }

  EventsResponse? getEvents(String? uid) => _snapshot(uid)?.response;

  /// A bookmark changed since the page was saved.
  Future<void> applyBookmark(
    String? uid,
    int eventId,
    bool isBookmarked,
  ) async {
    final snapshot = _snapshot(uid);
    if (snapshot == null) return;
    final events = snapshot.response.events;
    if (!events.any((event) => event.id == eventId)) return;
    // Do not extend the shelf life of the rest of the page.
    await _write({
      ...snapshot.row,
      'response': snapshot.response
          .copyWith(
            events: [
              for (final event in events)
                if (event.id == eventId)
                  event.copyWith(isBookmarked: isBookmarked)
                else
                  event,
            ],
          )
          .toJson(),
    });
  }

  String? getEventsPath(String? uid) =>
      _eventsPath(_snapshot(uid)?.row['requestUrl']);

  // GetConnect prepends the configured API base URL. Replay only the first
  // event page, never a cached absolute host, a search or another endpoint.
  String? _eventsPath(Object? url) {
    if (url is! String || url.length > 8192) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.path.endsWith('/v2/events')) return null;
    try {
      final query = uri.queryParametersAll;
      if (query.containsKey('cursor') ||
          query.containsKey('searchKeyword') ||
          (query['bookmarked']?.any((value) => value != 'false') ?? false)) {
        return null;
      }
      for (final value in query['size'] ?? const <String>[]) {
        final size = int.tryParse(value);
        if (size == null || size < 1 || size > _maxEvents) return null;
      }
      return uri.hasQuery ? '/v2/events?${uri.query}' : '/v2/events';
    } on FormatException {
      return null;
    }
  }

  Future<void> refresh({
    required String? uid,
    required bool Function() isCurrent,
    required Future<EventsResponse?> Function(String path) load,
  }) async {
    final snapshot = _snapshot(uid);
    if (snapshot == null || !isCurrent()) return;
    final path = _eventsPath(snapshot.row['requestUrl']);
    if (path == null) return;
    final EventsResponse? response;
    try {
      response = await load(path);
    } catch (error, stack) {
      log(
        'Could not refresh home preview (${error.runtimeType})',
        stackTrace: stack,
      );
      return;
    }
    if (response != null &&
        isCurrent() &&
        identical(snapshot.row, _box.read(_snapshotKey))) {
      await saveEvents(uid, response);
    }
  }

  Future<void> saveEvents(String? uid, EventsResponse response) async {
    if (!response.hasUsableCursor ||
        response.events.length > _maxEvents ||
        response.events.any((event) => event.id <= 0) ||
        (response.reqUrl != null && _eventsPath(response.reqUrl) == null)) {
      return;
    }
    // The previous keys had no recorded owner and cannot be migrated safely.
    const legacyKeys = ['event_list', 'request_url', 'last_update'];
    await Future.wait([
      _write({
        'uid': uid,
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'response': response.toJson(),
        'requestUrl': response.reqUrl,
      }),
      for (final key in legacyKeys)
        if (_box.hasData(key)) _persist(() => _box.remove(key)),
    ]);
  }

  Future<void> _write(Map<String, dynamic> row) => _persist(() async {
    if (JsonUtf8Encoder().convert(row).length > _maxBytes) return;
    await _box.write(_snapshotKey, row);
  });

  // A cache write can fail after a successful fetch or bookmark mutation.
  // Keep the live result and allow the next refresh to retry persistence.
  Future<void> _persist(Future<void> Function() update) async {
    try {
      await update();
    } catch (error, stack) {
      log(
        'Could not persist home preview (${error.runtimeType})',
        stackTrace: stack,
      );
    }
  }
}
