import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:flutter/foundation.dart';

/// The kinds of records the duty space is made of, named as the server names
/// them, with the fields each has.
enum DutyCollection {
  days('dutyDays', [
    'typeId',
    'overtimeMinutes',
    'mealSkipped',
    'wishedOff',
    'callOuts',
  ]),
  types(
    'dutyTypes',
    [
      'letter',
      'name',
      'kind',
      'startMinute',
      'endMinute',
      'leaveQuarters',
      'sleepLeaveNights',
      'emergencyOff',
      'countsWholeStandby',
      'archived',
      'sortOrder',
    ],
    setTogether: [
      ['startMinute', 'endMinute'],
    ],
  ),
  months('dutyMonths', ['wishDeadline']),
  settings('dutySpaceSettings', ['role', 'opensFirst']),
  alarms('wakeAlarmSettings', [
    'prepareMinutes',
    'commuteMinutes',
    'earlyMinutes',
    'dayOn',
    'dayAdjustMinutes',
    'eveningOn',
    'eveningWakeMinute',
    'nightOn',
    'napOn',
    'afterNightOn',
    'nightAdjustMinutes',
    'afterNightMinutes',
    'educationOn',
    'educationAdjustMinutes',
    'missionDays',
    'mission',
    'missionItem',
    'asksAgain',
    'vibratesFirst',
    'wakesTogether',
    'checksEvening',
    'ringsOnTablet',
    'backupCount',
    'backupMinutes',
  ]),

  /// What holds for the alarms of one duty just once, by its day.
  wakeDays('wakeAlarmDays', [
    'skipsWake',
    'skipsNap',
    'skipsAfterNight',
    'usesMission',
  ]),
  applications(
    'jobApplications',
    [
      'appliedOn',
      'documentResultOn',
      'documentResultManual',
      'interviewOn',
      'interviewUntil',
      'interviewManual',
      'finalResultOn',
      'finalResultManual',
      'alarm',
    ],
    setTogether: [
      ['documentResultOn', 'documentResultManual'],
      ['interviewOn', 'interviewUntil', 'interviewManual'],
      ['finalResultOn', 'finalResultManual'],
    ],
  ),
  decorDays(
    'decorDays',
    ['sticker', 'tapePattern', 'tapeDays', 'tapeText'],
    setTogether: [
      ['tapePattern', 'tapeDays', 'tapeText'],
    ],
  ),
  decorMonths('decorMonths', ['title', 'titlePattern']),
  decorSettings('decorSettings', ['paper', 'paperLight', 'handwriting']),
  myItems('myItems', ['name', 'look', 'image', 'madeAt']),
  dDays(
    'dDays',
    ['date', 'name', 'image', 'sticker'],
    setTogether: [
      ['date', 'name', 'image', 'sticker'],
    ],
  );

  const DutyCollection(this.code, this.fields, {this.setTogether = const []});

  /// The field that names a picture by its hash, in the kinds that have one.
  static const image = 'image';

  final String code;
  final List<String> fields;

  /// Groups of fields that only make sense together, and so travel together.
  final List<List<String>> setTogether;

  /// How this phone is set up, whoever is signed in, and nothing that somebody
  /// wrote down.
  bool get isSetup => switch (this) {
    settings || alarms || decorSettings => true,
    _ => false,
  };

  /// Whether a record is as good as none, such as a day that was filled and
  /// cleared again.
  bool saysNothing(Map<String, dynamic> value) => switch (this) {
    days => DutyDay.fromValue(value).isEmpty,
    months => value['wishDeadline'] == null,
    wakeDays => WakeDay.fromValue(value) == WakeDay.none,
    _ => false,
  };

  static DutyCollection? fromCode(String code) =>
      values.where((collection) => collection.code == code).firstOrNull;
}

/// One record as this phone has it.
@immutable
class DutyRecord {
  const DutyRecord({
    required this.value,
    required this.changedAt,
    this.unsent = const {},
  });

  /// Null once it is deleted. The record itself stays, so that the deletion
  /// still reaches the account.
  final Map<String, dynamic>? value;

  /// When a person last changed it, in milliseconds since 1970 by this phone's
  /// clock.
  final int changedAt;

  /// The fields changed here that the account has not been told of.
  final Set<String> unsent;

  static DutyRecord? _fromSaved(Object? saved) => switch (saved) {
    {'t': final int changedAt, 'v': final Map<String, dynamic>? value} =>
      DutyRecord(
        value: value,
        changedAt: changedAt,
        unsent: {
          if (saved['u'] case final List fields) ...fields.whereType<String>(),
        },
      ),
    _ => null,
  };

  Map<String, dynamic> _toSaved() => {
    'v': value,
    't': changedAt,
    if (unsent.isNotEmpty) 'u': [...unsent],
  };
}

typedef DutyRecordKey = ({DutyCollection collection, String key});

/// All records at one moment: this phone's, to come back to, or an account's.
@immutable
class DutyCopy {
  const DutyCopy(this.records, {this.cursor, this.owner});

  final Map<DutyCollection, Map<String, DutyRecord>> records;
  final String? cursor;
  final String? owner;
}

/// Everything the duty space keeps on this phone, and which parts of it the
/// account still has to hear about. An edit is here first and on the screen at
/// once; the server only passes it on, so the roster opens and changes just the
/// same without it.
///
/// What the server and this phone each do with a record is laid down in the
/// server's rules for the duty space; [receive] and the marks follow them.
class DutyRecords {
  DutyRecords(this._box, {this._now = DateTime.now}) {
    for (final collection in DutyCollection.values) {
      _records[collection] = {};
    }
    for (final saved in _box.keys) {
      final slash = saved.indexOf('/');
      if (slash < 0) continue;
      final collection = DutyCollection.fromCode(saved.substring(0, slash));
      final record = DutyRecord._fromSaved(_box.read<Object>(saved));
      if (collection == null || record == null) continue;
      _records[collection]![saved.substring(slash + 1)] = record;
    }
    // An earlier version of the app passed over records it knew nothing of.
    final known = DutyCollection.values.map((each) => each.code).join(' ');
    if (_box.read<String>(_knownKey) != known) {
      cursor = null;
      _box.writeInMemory(_knownKey, known);
    }
  }

  static const boxName = 'dutySpace';

  /// The key of a collection's one record, where it has no more.
  static const onlyKey = 'main';

  /// That record as [box] keeps it, for whoever cannot wait for all of them.
  static Map<String, dynamic>? peek(LocalBox box, DutyCollection collection) =>
      DutyRecord._fromSaved(box.read<Object>('${collection.code}/$onlyKey'))
          ?.value;

  static const _cursorKey = 'cursor';
  static const _knownKey = 'collections';
  static const _ownerKey = 'owner';
  static const _keeperKey = 'keeper';

  /// The keeper of what several accounts had a part in.
  static const _several = '*';

  final LocalBox _box;
  final DateTime Function() _now;
  final _records = <DutyCollection, Map<String, DutyRecord>>{};

  /// Fields edited since [startSending], to be sent again after it.
  Map<DutyRecordKey, Set<String>>? _editedWhileSending;

  /// Records the server turned down, left alone until they change or the app
  /// starts again: it may only not know of them yet.
  final _rejected = <DutyRecordKey>{};

  Map<String, DutyRecord> of(DutyCollection collection) =>
      Map.unmodifiable(_records[collection]!);

  /// What there is of [collection], without the deleted ones.
  Map<String, Map<String, dynamic>> valuesOf(DutyCollection collection) => {
    for (final MapEntry(:key, value: record) in _records[collection]!.entries)
      key: ?record.value,
  };

  DutyRecord? find(DutyCollection collection, String key) =>
      _records[collection]![key];

  /// How far this phone has heard from the account. Goes to disk together with
  /// the records it stands for.
  String? get cursor => _box.read<String>(_cursorKey);
  set cursor(String? value) => _box.writeInMemory(_cursorKey, value);

  /// The account these records were brought together with, by its id in
  /// Firebase; null before the first. They stay when it signs out, and go on
  /// with it when it is back.
  String? get owner => _box.read<String>(_ownerKey);
  set owner(String? value) => _box.writeInMemory(_ownerKey, value);

  /// Whose records these are before any account has heard of them: of the one
  /// that was signed in while they were made. Null where nobody was.
  String? get _keeper => owner ?? _box.read<String>(_keeperKey);

  /// Whether another account than [uid] had a part in what is here, so that it
  /// does not go there unasked.
  bool isAnothers(String uid) => switch (_keeper) {
    null => false,
    final keeper => keeper != uid,
  };

  /// Notes that [uid] is signed in, and whether it has just [edited] something.
  /// Returns whether that makes a difference.
  bool noteKeeper(String uid, {bool edited = false}) {
    if (owner != null) return false;
    final before = _keeper;
    final after = switch (before) {
      _ when !_hasSomething => null,
      null => uid,
      _ when edited && before != uid => _several,
      _ => before,
    };
    if (after == before) return false;
    _box.writeInMemory(_keeperKey, after);
    return true;
  }

  bool get _hasSomething => DutyCollection.values.any(
    (each) =>
        !each.isSetup &&
        valuesOf(each).values.any((value) => !each.saysNothing(value)),
  );

  /// The account is gone for good. What is here is on this phone alone now, and
  /// goes to no other one unasked.
  void forgetOwner() {
    if (owner case final gone?) _box.writeInMemory(_keeperKey, gone);
    owner = null;
    cursor = null;
    markAllUnsent();
  }

  DutyCopy copy() => DutyCopy(
    {for (final MapEntry(:key, :value) in _records.entries) key: Map.of(value)},
    cursor: cursor,
    owner: owner,
  );

  /// Has [copy] in place of everything here.
  void replaceWith(DutyCopy copy) {
    for (final collection in DutyCollection.values) {
      final next = copy.records[collection] ?? const {};
      for (final key in [..._records[collection]!.keys]) {
        if (next.containsKey(key)) continue;
        _records[collection]!.remove(key);
        _box.removeInMemory('${collection.code}/$key');
      }
      for (final MapEntry(:key, value: record) in next.entries) {
        _put((collection: collection, key: key), record);
      }
    }
    _rejected.clear();
    // Anything on its way was sent by the records there were before.
    _editedWhileSending = null;
    cursor = copy.cursor;
    owner = copy.owner;
  }

  void _put(DutyRecordKey at, DutyRecord record) {
    _records[at.collection]![at.key] = record;
    _box.writeInMemory('${at.collection.code}/${at.key}', record._toSaved());
  }

  /// Sets [fields] of a record, starting from [initial] when there is none.
  /// Returns whether that changed anything.
  bool edit(
    DutyCollection collection,
    String key,
    Map<String, dynamic> fields, {
    required Map<String, dynamic> initial,
  }) {
    final before = find(collection, key);
    final value = before?.value ?? initial;
    final changed = {
      for (final MapEntry(:key, value: next) in fields.entries)
        if (!_same(value[key], next)) key,
    };
    if (changed.isEmpty) return false;
    for (final group in collection.setTogether) {
      if (changed.any(group.contains)) changed.addAll(group);
    }
    _mark(
      (collection: collection, key: key),
      before,
      {...value, ...fields},
      changed,
    );
    return true;
  }

  /// Makes a record with all of [value], or replaces one with it. Where the
  /// person chose only some of it, [chosen] names that: the account may have
  /// the record already, and keeps the rest as it is there.
  void create(
    DutyCollection collection,
    String key,
    Map<String, dynamic> value, {
    Set<String>? chosen,
  }) => _mark(
    (collection: collection, key: key),
    find(collection, key),
    value,
    chosen ?? {...collection.fields, ...value.keys},
  );

  void delete(DutyCollection collection, String key) {
    final before = find(collection, key);
    if (before?.value == null) return;
    _mark((collection: collection, key: key), before, null, collection.fields);
  }

  void _mark(
    DutyRecordKey at,
    DutyRecord? before,
    Map<String, dynamic>? value,
    Iterable<String> fields,
  ) {
    final now = _now().millisecondsSinceEpoch;
    final last = before?.changedAt ?? 0;
    _put(
      at,
      DutyRecord(
        value: value,
        // Even with the clock turned back, a later edit counts as later.
        changedAt: now > last ? now : last + 1,
        unsent: {...?before?.unsent, ...fields},
      ),
    );
    (_editedWhileSending?[at] ??= {})?.addAll(fields);
    _rejected.remove(at);
  }

  static bool _same(Object? a, Object? b) => switch ((a, b)) {
    (final List a, final List b) =>
      a.length == b.length &&
          Iterable.generate(a.length).every((i) => _same(a[i], b[i])),
    (final Map a, final Map b) =>
      a.length == b.length && a.keys.every((key) => _same(a[key], b[key])),
    _ => a == b,
  };

  Future<void> save() => _box.save();

  /// Whether the account does not take this record, so that it is on this phone
  /// alone.
  bool isTurnedDown(DutyCollection collection, String key) =>
      _rejected.contains((collection: collection, key: key));

  /// Whether the account has something to hear about.
  bool get hasUnsent => _unsent.isNotEmpty;

  /// How many records the account has not heard about, those it turned down
  /// left out.
  int get unsentCount => _unsent.length;

  Iterable<(DutyRecordKey, DutyRecord)> get _unsent => [
    for (final MapEntry(key: collection, value: records) in _records.entries)
      for (final MapEntry(:key, value: record) in records.entries)
        if (record.unsent.isNotEmpty &&
            !_rejected.contains((collection: collection, key: key)))
          ((collection: collection, key: key), record),
  ];

  /// Takes up to [limit] unsent records to send. Deletions come first, to make
  /// room for what is new. Follow with [finishSending] once the server has
  /// them; without it they stay unsent.
  Map<DutyRecordKey, DutyRecord> startSending({int limit = 1000}) {
    _editedWhileSending = {};
    final unsent = _unsent.toList();
    final deleted = unsent.where((item) => item.$2.value == null);
    final kept = unsent.where((item) => item.$2.value != null);
    return {
      for (final (key, record) in deleted.followedBy(kept).take(limit))
        key: record,
    };
  }

  /// The server has [sent]. What was edited in the meantime stays unsent, and
  /// so do the records it turned down.
  void finishSending(
    Map<DutyRecordKey, DutyRecord> sent, {
    Set<DutyRecordKey> rejected = const {},
  }) {
    final edited = _editedWhileSending ?? const {};
    _editedWhileSending = null;
    for (final at in sent.keys) {
      if (rejected.contains(at)) {
        if (!edited.containsKey(at)) _rejected.add(at);
        continue;
      }
      final record = find(at.collection, at.key);
      if (record == null) continue;
      _put(
        at,
        DutyRecord(
          value: record.value,
          changedAt: record.changedAt,
          unsent: edited[at] ?? const {},
        ),
      );
    }
  }

  /// Takes a record as the account has it, all but the fields changed here
  /// that it does not know of yet.
  void receive(
    DutyCollection collection,
    String key, {
    required int changedAt,
    required Map<String, dynamic>? value,
  }) {
    final at = (collection: collection, key: key);
    final mine = find(collection, key);
    if (mine == null || mine.unsent.isEmpty) {
      _put(at, DutyRecord(value: value, changedAt: changedAt));
      return;
    }
    // Deleted on one side and edited on the other, this phone's stays until
    // the server has weighed the two.
    final my = mine.value;
    if (my == null || value == null) return;
    _put(
      at,
      DutyRecord(
        value: {...value, for (final field in mine.unsent) field: my[field]},
        changedAt: mine.changedAt,
        unsent: mine.unsent,
      ),
    );
  }

  /// Everything here is to be sent again, as for an account that has none of
  /// it.
  void markAllUnsent() {
    _rejected.clear();
    for (final MapEntry(key: collection, value: records) in _records.entries) {
      for (final MapEntry(:key, value: record) in records.entries.toList()) {
        _sendAgain((collection: collection, key: key), record);
      }
    }
  }

  /// Has what stands here as sent go again where it is not among [told], all
  /// that the account has. A server that came back from a backup has lost it.
  /// Says whether there was any.
  bool sendAgainBut(Set<DutyRecordKey> told) {
    var isAny = false;
    for (final MapEntry(key: collection, value: records) in _records.entries) {
      for (final MapEntry(:key, value: record) in records.entries.toList()) {
        final at = (collection: collection, key: key);
        if (record.value == null || record.unsent.isNotEmpty) continue;
        if (told.contains(at)) continue;
        _sendAgain(at, record);
        isAny = true;
      }
    }
    return isAny;
  }

  void _sendAgain(DutyRecordKey at, DutyRecord record) => _put(
    at,
    DutyRecord(
      value: record.value,
      changedAt: record.changedAt,
      unsent: {...at.collection.fields, ...?record.value?.keys},
    ),
  );
}
