import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// DuIt's event types, as the server lists them.
///
/// An administrator adds, renames and removes types, so the app shows the
/// list it last read. Kept on the device, that list is there at once and
/// offline; once five minutes old it is read again in the background when the
/// app comes to the front or a screen offering the types opens, and an
/// unchanged list costs a 304. Until the first answer, and from a server that
/// keeps no list, the built-in types stand in.
class EventTypeCatalogService extends GetxService with WidgetsBindingObserver {
  static const String storageBoxName = 'eventTypeCatalog';
  static const String _storageKey = 'catalog';
  static const Duration freshFor = Duration(minutes: 5);
  static const Duration retryAfter = Duration(seconds: 30);

  EventTypeCatalogService({
    ApiClient? api,
    LocalBox? box,
    DateTime Function()? now,
  }) : _givenApi = api,
       _givenBox = box,
       _now = now ?? DateTime.now;

  static EventTypeCatalogService ensureRegistered() =>
      Get.isRegistered<EventTypeCatalogService>()
      ? Get.find<EventTypeCatalogService>()
      : Get.put(EventTypeCatalogService(), permanent: true);

  /// The types to offer now: the server's list when the app has read one.
  static EventTypeCatalog get current =>
      Get.isRegistered<EventTypeCatalogService>()
      ? Get.find<EventTypeCatalogService>().catalog
      : EventTypeCatalog.builtIn;

  /// The name of the type [code] as [current] has it.
  static String nameFor(String code) => current.nameOf(code);

  final ApiClient? _givenApi;
  final LocalBox? _givenBox;
  final DateTime Function() _now;

  ApiClient get _api => _givenApi ?? Get.find<ApiClient>();
  late final LocalBox _box = _givenBox ?? LocalBox(storageBoxName);

  /// The types to offer; an Obx reading it rebuilds when the list changes.
  final Rx<EventTypeCatalog> catalogRx = Rx(EventTypeCatalog.builtIn);
  EventTypeCatalog get catalog => catalogRx.value;

  String? _etag;
  DateTime? _readAt;
  DateTime? _failedAt;
  Future<void>? _reading;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    // The splash has opened the box, so the kept list is there for the
    // first frame; a box still opening is read once it is open.
    _restore();
    unawaited(
      _box.initStorage.then((_) {
        if (isClosed) return null;
        if (_readAt == null) _restore();
        return refreshIfStale();
      }),
    );
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refreshIfStale());
  }

  /// Reads the list again unless the last answer is under five minutes old
  /// or the last attempt failed under 30 seconds ago. Calls made while a
  /// read is under way share it.
  Future<void> refreshIfStale() {
    final reading = _reading;
    if (reading != null) return reading;
    final now = _now();
    if (_within(_readAt, freshFor, now) ||
        _within(_failedAt, retryAfter, now)) {
      return Future.value();
    }
    return _reading = _read().whenComplete(() => _reading = null);
  }

  static bool _within(DateTime? at, Duration span, DateTime now) {
    if (at == null) return false;
    final age = now.difference(at);
    // A clock set back makes the last answer look newer than it is.
    return !age.isNegative && age < span;
  }

  Future<void> _read() async {
    await _box.initStorage;
    if (isClosed) return;
    final sentTag = catalog.listed ? _etag : null;
    EventTypeListAnswer answer;
    try {
      answer = await _api.getEventTypes(etag: sentTag);
    } catch (_) {
      answer = const EventTypesUnavailable();
    }
    if (isClosed) return;
    final now = _now();
    switch (answer) {
      case EventTypesListed(:final types, :final etag):
        _accept(EventTypeCatalog.listed(types), etag: etag, at: now);
      case EventTypesUnchanged():
        if (catalog.listed && sentTag != null) {
          _accept(catalog, etag: sentTag, at: now);
        } else {
          _failedAt = now;
        }
      case EventTypesNotListed():
        _accept(EventTypeCatalog.builtIn, etag: null, at: now);
      case EventTypesUnavailable():
        // Keep showing the last list.
        _failedAt = now;
    }
  }

  void _accept(EventTypeCatalog next, {String? etag, required DateTime at}) {
    _etag = _usableTag(etag);
    _readAt = at;
    _failedAt = null;
    if (next != catalog) catalogRx.value = next;
    unawaited(
      _box.write(_storageKey, {
        'listed': next.listed,
        if (next.listed)
          'types': [for (final type in next.types) type.toJson()],
        'etag': ?_etag,
        'readAt': at.millisecondsSinceEpoch,
      }),
    );
  }

  // A damaged header value can prevent every subsequent refresh.
  static String? _usableTag(Object? tag) =>
      tag is String && tag.isNotEmpty && !tag.contains(RegExp(r'[^ -~]'))
      ? tag
      : null;

  void _restore() {
    final Object? saved;
    try {
      saved = _box.read<Object?>(_storageKey);
    } catch (_) {
      return;
    }
    if (saved is! Map) return;
    final readAt = saved['readAt'];
    final listed = saved['listed'];
    if (readAt is! int || listed is! bool) return;
    final DateTime at;
    try {
      at = DateTime.fromMillisecondsSinceEpoch(readAt);
    } on ArgumentError {
      // A timestamp in a different unit can exceed DateTime's range.
      return;
    }
    final EventTypeCatalog restored;
    if (listed) {
      final types = saved['types'];
      if (types is! List) return;
      final parsed = [for (final item in types) ?EventTypeInfo.tryParse(item)];
      // Sending the old ETag could otherwise confirm a truncated list.
      if (parsed.isEmpty || parsed.length != types.length) return;
      restored = EventTypeCatalog.listed(parsed);
    } else {
      restored = EventTypeCatalog.builtIn;
    }
    _etag = _usableTag(saved['etag']);
    _readAt = at;
    if (restored != catalog) catalogRx.value = restored;
  }
}

extension EventTypeName on Event {
  /// The event's type as people see it: the name the server sent with the
  /// event, else the name of its code in the server's list.
  String get typeName =>
      eventTypeName ?? EventTypeCatalogService.nameFor(eventTypeCode);
}

/// A shorter form of DuIt's own name for narrow places such as event cards.
/// A renamed type shows its name as it is, as on the web.
String compactEventTypeName(String name) => switch (name) {
  '컨퍼런스/학술대회' => '학술대회',
  _ => name,
};
