import 'package:duty_it/app/services/duty/duty_records.dart';

/// Why an exchange with the account did not go through.
enum DutySyncFailure {
  /// No answer, or one that says the server is in trouble. Everything stays
  /// unsent and goes again later.
  unreachable,

  /// The server has no such address yet, or this phone is signed in the way
  /// it was before phones had a name of their own.
  notOffered,

  /// The server does not take the request as it is. Asking again soon would
  /// not change that.
  refused,

  /// The sign-in is over.
  signedOut,
}

/// Sends one request and gives back the server's answer.
typedef DutySyncSend =
    Future<({Map<String, dynamic>? answer, DutySyncFailure? failure})> Function(
      Map<String, dynamic> request,
    );

/// Has the account take the picture of a hash. Gives null once it is there.
typedef DutyPictureSend = Future<DutySyncFailure?> Function(String hash);

/// An edit made here that gave way to a later one from another phone. The other
/// way round there is nothing to tell: what is on this screen stayed.
class DutyOverruled {
  const DutyOverruled({
    required this.collection,
    required this.key,
    required this.mine,
    required this.deviceName,
  });

  final DutyCollection collection;
  final String key;

  /// The record as it was here, to put back; null for a deletion.
  final Map<String, dynamic>? mine;
  final String? deviceName;
}

/// Brings this phone's records and the account's together, by the rules the
/// server lays down for its clients.
class DutySyncEngine {
  DutySyncEngine(
    this._records, {
    required this._send,
    this._sendPicture,
    this._now = DateTime.now,
    this._batchSize = 1000,
  });

  final DutyRecords _records;
  final DutySyncSend _send;
  final DutyPictureSend? _sendPicture;
  final DateTime Function() _now;
  final int _batchSize;

  /// Sends what is unsent and takes what is new until both sides are even.
  /// [opened] is true for the first exchange after a person opened the app.
  /// Returns null when it went through.
  Future<DutySyncFailure?> run({
    bool opened = false,
    void Function()? onNews,
    void Function(DutyOverruled overruled)? onOverruled,
  }) async {
    // Asked from its start, the account tells of all it has.
    final told = _records.cursor == null ? <DutyRecordKey>{} : null;
    // Two sides that keep changing are caught up with by the next run.
    for (var round = 0; round < 50; round++) {
      final asked = _records.cursor;
      final waiting = _records.unsentCount;
      final sending = _records.startSending(limit: _batchSize);
      told?.addAll(sending.keys);
      final more = waiting > sending.length;
      final (:without, failure: trouble) = await _sendPictures(sending);
      if (trouble != null) return trouble;
      final (:answer, :failure) = await _send({
        'cursor': asked,
        'sentAt': _now().millisecondsSinceEpoch,
        'opened': opened && round == 0,
        'more': more,
        'changes': _changes(sending, without: without),
      });
      if (answer == null) return failure ?? DutySyncFailure.unreachable;

      var isNews = false;
      final rejected = <DutyRecordKey>{
        ...without,
        for (final item in _items(answer['rejected']))
          if (_keyOf(item) case final at?) at,
      };
      _records.finishSending(sending, rejected: rejected);

      if (answer['reset'] == true && asked != null) {
        // The server came back from a backup and does not know what it told
        // this phone. All of it goes up again.
        _records.cursor = null;
        _records.markAllUnsent();
        await _save();
        continue;
      }

      _each(answer['changes'], (at, changedAt, value) {
        told?.add(at);
        _records.receive(
          at.collection,
          at.key,
          changedAt: changedAt,
          value: value,
        );
        isNews = true;
      });
      for (final item in _items(answer['conflicts'])) {
        final at = _keyOf(item);
        if (at == null || item['kept'] != 'STORED') continue;
        onOverruled?.call(
          DutyOverruled(
            collection: at.collection,
            key: at.key,
            mine: _valueOf(item['other']),
            deviceName: item['deviceName'] as String?,
          ),
        );
      }
      // One write with the records above: never a cursor without them.
      _records.cursor = answer['cursor'] as String?;
      await _save();
      if (isNews) onNews?.call();
      if (answer['more'] == true || more) continue;
      if (told == null || !_records.sendAgainBut(told)) return null;
    }
    return null;
  }

  /// The pictures go before the records that name them. A record stays here
  /// [without] a picture the account does not take: on the other phones there
  /// would be nothing to see.
  Future<({Set<DutyRecordKey> without, DutySyncFailure? failure})>
  _sendPictures(Map<DutyRecordKey, DutyRecord> sending) async {
    final without = <DutyRecordKey>{};
    for (final MapEntry(key: at, value: record) in sending.entries) {
      final hash = record.value?[DutyCollection.image];
      if (hash is! String || !record.unsent.contains(DutyCollection.image)) {
        continue;
      }
      switch (await _sendPicture?.call(hash)) {
        case null:
          break;
        case DutySyncFailure.refused || DutySyncFailure.notOffered:
          without.add(at);
        case final failure:
          return (without: without, failure: failure);
      }
    }
    return (without: without, failure: null);
  }

  Future<void> _save() async {
    try {
      await _records.save();
    } catch (_) {
      // The box tells the person and tries again. Until then the account is
      // the one place that has it all.
    }
  }

  static Map<String, dynamic> _changes(
    Map<DutyRecordKey, DutyRecord> sending, {
    required Set<DutyRecordKey> without,
  }) {
    final changes = <String, List<Map<String, dynamic>>>{};
    for (final MapEntry(key: at, value: record) in sending.entries) {
      if (without.contains(at)) continue;
      (changes[at.collection.code] ??= []).add({
        'key': at.key,
        'changedAt': record.changedAt,
        'value': record.value,
        if (record.value != null) 'changedFields': [...record.unsent],
      });
    }
    return changes;
  }

  static Map<String, dynamic>? _valueOf(Object? value) =>
      value is Map<String, dynamic> ? value : null;

  static Iterable<Map<String, dynamic>> _items(Object? list) =>
      list is List ? list.whereType<Map<String, dynamic>>() : const [];

  static DutyRecordKey? _keyOf(Map<String, dynamic> item) => switch (item) {
    {'collection': final String name, 'key': final String key} =>
      switch (DutyCollection.fromCode(name)) {
        final collection? => (collection: collection, key: key),
        null => null,
      },
    _ => null,
  };

  /// Reads each record in [changes].
  static void _each(
    Object? changes,
    void Function(DutyRecordKey at, int changedAt, Map<String, dynamic>? value)
    read,
  ) {
    if (changes is! Map<String, dynamic>) return;
    for (final MapEntry(key: name, value: items) in changes.entries) {
      // A newer app on another phone may keep more than this one knows.
      final collection = DutyCollection.fromCode(name);
      if (collection == null) continue;
      for (final item in _items(items)) {
        if (item case {'key': final String key}) {
          read(
            (collection: collection, key: key),
            item['changedAt'] is int ? item['changedAt'] as int : 0,
            _valueOf(item['value']),
          );
        }
      }
    }
  }

  /// All that the account has, leaving this phone's as it is.
  static Future<({DutyCopy? account, DutySyncFailure? failure})> fetch({
    required DutySyncSend send,
    required String owner,
    bool opened = false,
    DateTime Function() now = DateTime.now,
  }) async {
    final records = {
      for (final collection in DutyCollection.values)
        collection: <String, DutyRecord>{},
    };
    String? cursor;
    for (var page = 0; page < 200; page++) {
      final (:answer, :failure) = await send({
        'cursor': cursor,
        'sentAt': now().millisecondsSinceEpoch,
        'opened': opened && page == 0,
        'more': false,
        'changes': const <String, dynamic>{},
      });
      if (answer == null) {
        return (account: null, failure: failure ?? DutySyncFailure.unreachable);
      }
      // Pages from before and after the server lost its place do not make one
      // roster.
      if (answer['reset'] == true && cursor != null) break;
      _each(answer['changes'], (at, changedAt, value) {
        records[at.collection]![at.key] = DutyRecord(
          value: value,
          changedAt: changedAt,
        );
      });
      cursor = answer['cursor'] as String?;
      if (answer['more'] != true) {
        return (
          account: DutyCopy(records, cursor: cursor, owner: owner),
          failure: null,
        );
      }
    }
    return (account: null, failure: DutySyncFailure.unreachable);
  }
}
