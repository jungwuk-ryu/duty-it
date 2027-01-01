import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:flutter/foundation.dart';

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

  /// What is on this phone belongs with another account, at least in part.
  final bool wasElsewhere;

  /// What makes up a roster, and is kept or left as a whole. An alarm turned
  /// off once was so for a duty of that roster, and not for one of another.
  static const _roster = [
    DutyCollection.types,
    DutyCollection.days,
    DutyCollection.months,
    DutyCollection.wakeDays,
  ];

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

  static _Values _something(DutyCollection collection, _Values values) => {
    for (final MapEntry(:key, :value) in values.entries)
      if (!collection.saysNothing(value)) key: value,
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
        ?AppUtils.parseIsoDate(date),
  ]..sort();

  /// Dates with a different duty on each side.
  List<DateTime> get inConflict {
    final here = _daysHere;
    return [
      for (final MapEntry(key: date, :value) in here.entries)
        if ((value['typeId'], _daysThere[date]?['typeId'])
            case (final mine?, final theirs?) when mine != theirs)
          ?AppUtils.parseIsoDate(date),
    ]..sort();
  }

  /// Whether only the person can say what to go on with. Where one side has
  /// all that the other does, putting them together loses nothing. What was
  /// made with another account neither goes to this one unasked, nor is it left
  /// behind where that one does not have it.
  bool get needsAnswer => wasElsewhere
      ? onlyHere.isNotEmpty || onlyOnPhone > 0
      : onlyHere.isNotEmpty && onlyThere.isNotEmpty;

  /// How much of what somebody wrote down is on this phone alone. It would be
  /// gone with the account's.
  int get onlyOnPhone => [
    for (final collection in DutyCollection.values)
      if (!collection.isSetup)
        ..._lackingThere(collection)
            .where((key) => _records.find(collection, key)!.unsent.isNotEmpty),
  ].length;

  /// What there is here beside the roster that the account does not have, by
  /// how many of each.
  Map<DutyCollection, int> get alsoHere => {
    for (final collection in DutyCollection.values)
      if (!collection.isSetup && !_roster.contains(collection))
        if (_lackingThere(collection).length case final count when count > 0)
          collection: count,
  };

  /// The keys of what the account has nothing for, or something else.
  Iterable<String> _lackingThere(DutyCollection collection) {
    final there = _there(collection);
    return _here(collection).entries
        .where(
          (mine) => switch (there[mine.key]) {
            null => true,
            final theirs when collection == DutyCollection.days =>
              DutyDay.fromValue(mine.value) != DutyDay.fromValue(theirs),
            final theirs => !mapEquals(mine.value, theirs),
          },
        )
        .map((mine) => mine.key);
  }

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
              !inConflict.contains(AppUtils.parseIsoDate(key)))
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
    // Whoever goes on without what another account left here leaves all of it.
    final startsAnew = wasElsewhere && choice == DutyMerge.account;
    for (final collection in DutyCollection.values) {
      if (_roster.contains(collection)) continue;
      if (startsAnew && !collection.isSetup) continue;
      for (final MapEntry(:key, value: mine)
          in before.records[collection]!.entries) {
        _settle(collection, key, mine);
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
