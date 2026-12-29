import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';

/// Which roster to go on with where there are two.
enum DutyMerge {
  /// Each fills in what the other has nothing for. What both have is this
  /// phone's.
  both,
  phone,
  account,
}

typedef _Values = Map<String, Map<String, dynamic>>;

/// The first time this phone and an account see each other's rosters.
///
/// Whatever comes of it is made on this phone and then sent as edits of what
/// the account has, so that the account ends up with just what was shown here.
class DutyMeeting {
  DutyMeeting(this._records, this._account, {this.wasElsewhere = false});

  final DutyRecords _records;
  final DutyCopy _account;

  /// The roster on this phone belongs with another account.
  final bool wasElsewhere;

  /// What makes up a roster, and is kept or left as a whole. An alarm turned
  /// off once was so for a duty of that roster, and not for one of another.
  static const _roster = [
    DutyCollection.types,
    DutyCollection.days,
    DutyCollection.months,
    DutyCollection.wakeDays,
  ];

  /// How this phone is set up, whoever is signed in.
  static const _settings = [DutyCollection.settings, DutyCollection.alarms];

  /// A decorated calendar fills up from both sides, a day with an item here
  /// and a tape there included.
  static const _decor = [
    DutyCollection.decorDays,
    DutyCollection.decorMonths,
    DutyCollection.decorSettings,
  ];

  _Values _here(DutyCollection collection) =>
      _something(collection, _records.valuesOf(collection));

  _Values _there(DutyCollection collection) => _something(collection, {
    for (final MapEntry(:key, value: record)
        in (_account.records[collection] ?? const {}).entries)
      key: ?record.value,
  });

  /// A day that was filled and cleared again is as good as one that never was.
  static _Values _something(DutyCollection collection, _Values values) => {
    for (final MapEntry(:key, :value) in values.entries)
      if (switch (collection) {
        DutyCollection.days => !DutyDay.fromValue(value).isEmpty,
        DutyCollection.months => value['wishDeadline'] != null,
        DutyCollection.wakeDays => WakeDay.fromValue(value) != WakeDay.none,
        _ => true,
      })
        key: value,
  };

  late final _daysThere = _there(DutyCollection.days);
  _Values get _daysHere => _here(DutyCollection.days);

  bool get isAccountEmpty => _daysThere.isEmpty;

  /// Dates only this phone has something for, or has something else for.
  List<DateTime> get onlyHere => _missing(_daysHere, _daysThere);

  /// The same for the account.
  List<DateTime> get onlyThere => _missing(_daysThere, _daysHere);

  static List<DateTime> _missing(_Values from, _Values than) => [
    for (final MapEntry(key: date, :value) in from.entries)
      if (DutyDay.fromValue(value) != DutyDay.fromValue(than[date] ?? const {}))
        _date(date),
  ]..sort();

  /// Dates with a different duty on each side.
  List<DateTime> get inConflict {
    final here = _daysHere;
    return [
      for (final MapEntry(key: date, :value) in here.entries)
        if ((value['typeId'], _daysThere[date]?['typeId'])
            case (final mine?, final theirs?) when mine != theirs)
          _date(date),
    ]..sort();
  }

  static DateTime _date(String iso) => DateTime.parse('${iso}T00:00:00Z');

  /// Whether only the person can say what to go on with. Where one side has
  /// all that the other does, putting them together loses nothing.
  bool get needsAnswer =>
      onlyHere.isNotEmpty && (wasElsewhere || onlyThere.isNotEmpty);

  /// What to do where there is nothing to ask.
  DutyMerge get plain => wasElsewhere ? DutyMerge.account : DutyMerge.both;

  _Values _after(DutyMerge choice, DutyCollection collection) {
    final here = _here(collection);
    final there = _there(collection);
    return switch (choice) {
      DutyMerge.phone => here,
      DutyMerge.account => there,
      DutyMerge.both => {
        for (final MapEntry(:key, :value) in there.entries)
          // The duty it was turned off for gives way to the one here.
          if (collection != DutyCollection.wakeDays ||
              !inConflict.contains(_date(key)))
            key: value,
        for (final MapEntry(:key, :value) in here.entries)
          key: collection == DutyCollection.days && there.containsKey(key)
              ? _filled(value, there[key]!)
              : value,
      },
    };
  }

  /// [mine], and for what it says nothing about, [theirs].
  static Map<String, dynamic> _filled(
    Map<String, dynamic> mine,
    Map<String, dynamic> theirs,
  ) {
    final empty = DutyDay.empty.toValue();
    return {
      ...theirs,
      for (final MapEntry(key: field, :value) in mine.entries)
        if (value is List ? value.isNotEmpty : value != empty[field])
          field: value,
    };
  }

  DutyRoster rosterAfter(DutyMerge choice) => DutyRoster.fromValues(
    types: _after(choice, DutyCollection.types),
    days: _after(choice, DutyCollection.days),
  );

  /// Goes on with [choice] on this phone. What the account still has to hear
  /// about it is unsent, as after any other edit.
  void settle(DutyMerge choice) {
    final after = {
      for (final collection in _roster) collection: _after(choice, collection),
    };
    final before = _records.copy();
    _records.replaceWith(_account);
    for (final MapEntry(key: collection, value: values) in after.entries) {
      for (final key in _there(collection).keys) {
        if (!values.containsKey(key)) _records.delete(collection, key);
      }
      for (final MapEntry(:key, :value) in values.entries) {
        _put(collection, key, value);
      }
    }
    for (final collection in DutyCollection.values) {
      if (_roster.contains(collection)) continue;
      for (final MapEntry(:key, value: mine)
          in before.records[collection]!.entries) {
        // What the other account knows of is safe there.
        final staysBehind =
            wasElsewhere &&
            choice == DutyMerge.account &&
            !_settings.contains(collection) &&
            mine.unsent.isEmpty;
        if (!staysBehind) _settle(collection, key, mine);
      }
    }
  }

  /// Everything but the roster is not asked about. Each side has what the other
  /// lacks. Of what both have the account's counts, but for what was set on
  /// this phone after it.
  void _settle(DutyCollection collection, String key, DutyRecord mine) {
    final value = mine.value;
    if (value == null) return;
    final theirs = _account.records[collection]?[key];
    if (theirs?.value case final there?) {
      _put(collection, key, {
        if (_decor.contains(collection)) ..._lacking(collection, value, there),
        if (mine.changedAt > theirs!.changedAt)
          for (final field in mine.unsent)
            if (value.containsKey(field)) field: value[field],
      });
    } else {
      _put(collection, key, value);
    }
  }

  /// What of [mine] the account has nothing for. Fields that go together are
  /// looked at together.
  static Map<String, dynamic> _lacking(
    DutyCollection collection,
    Map<String, dynamic> mine,
    Map<String, dynamic> theirs,
  ) => {
    for (final group in [
      ...collection.setTogether,
      for (final field in collection.fields)
        if (!collection.setTogether.any((group) => group.contains(field)))
          [field],
    ])
      if (group.every((field) => theirs[field] == null))
        for (final field in group) field: ?mine[field],
  };

  void _put(DutyCollection collection, String key, Map<String, dynamic> value) {
    if (_records.find(collection, key)?.value == null) {
      _records.create(collection, key, value);
    } else {
      _records.edit(collection, key, value, initial: const {});
    }
  }
}
