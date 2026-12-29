import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_check.dart';
import 'package:flutter/foundation.dart';

DateTime _instant(Object? millis) =>
    DateTime.fromMillisecondsSinceEpoch(millis! as int, isUtc: true);

DateTime? _instantOrNull(Object? millis) =>
    millis == null ? null : _instant(millis);

/// An alarm of a roster as the account knows it: when it rings, and whether
/// somebody got up for it. Its backups are nobody's business but the phone's.
@immutable
class AccountAlarm {
  const AccountAlarm({
    required this.day,
    required this.kind,
    required this.ringsAt,
    this.awakeAt,
  });

  factory AccountAlarm.fromValue(Map<String, dynamic> value) => AccountAlarm(
    day: value['dutyDate'] as String,
    kind: value['kind'] as String,
    ringsAt: _instant(value['ringsAt']),
    awakeAt: _instantOrNull(value['awakeAt']),
  );

  /// The alarm of [key] that rings [at], or null where it is of no roster.
  static AccountAlarm? of(String key, DateTime at, {DateTime? awakeAt}) =>
      switch (WakeCall.dutyOf(key)) {
        null => null,
        (:final day, :final kind) => AccountAlarm(
          day: day,
          kind: kind,
          ringsAt: at.toUtc(),
          awakeAt: awakeAt?.toUtc(),
        ),
      };

  /// The answer to an alarm of this phone, or null where there was none, or
  /// nobody has to know.
  static AccountAlarm? answered(WakeRecord record) => record.offAt == null
      ? null
      : of(record.key, record.at, awakeAt: record.offAt);

  /// The day the duty starts on, as `2026-12-28`.
  final String day;

  /// `WAKE`, `NAP` or `AFTER_NIGHT`.
  final String kind;
  final DateTime ringsAt;

  /// When they said that they are up, on whatever device.
  final DateTime? awakeAt;

  /// As the phone calls it, see `WakeAlarm.key`.
  String get key => '$day:$kind';

  /// Whether both mean the very same ring. One that was moved is another.
  bool isSameAs(AccountAlarm other) =>
      other.key == key && other.ringsAt.isAtSameMomentAs(ringsAt);

  /// Which one it is and when it rings, as a phone hands it in.
  Map<String, Object?> toValue() => {
    'dutyDate': day,
    'kind': kind,
    'ringsAt': ringsAt.millisecondsSinceEpoch,
  };

  /// With the answer to it.
  Map<String, Object?> toAnswer() => {
    ...toValue(),
    'awakeAt': ?awakeAt?.millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is AccountAlarm && other.isSameAs(this) && other.awakeAt == awakeAt;

  @override
  int get hashCode => Object.hash(key, ringsAt);
}

/// One thing the phone that rings was looked over for, without the words, for
/// the other devices of the account.
@immutable
class AccountCheckItem {
  const AccountCheckItem(this.name, {required this.isOk, this.value, this.max});

  factory AccountCheckItem.of(WakePoint point) => AccountCheckItem(
    point.kind.code,
    isOk: !point.isOpen,
    value: point.level?.value,
    max: point.level?.max,
  );

  factory AccountCheckItem.fromValue(Map<String, dynamic> value) =>
      AccountCheckItem(
        value['name'] as String,
        isOk: value['ok'] as bool,
        value: value['value'] as int?,
        max: value['max'] as int?,
      );

  /// See [WakePointKind.code]. A newer app may look for more.
  final String name;
  final bool isOk;

  /// How much there is of it, as of a battery.
  final int? value;
  final int? max;

  Map<String, Object?> toValue() => {
    'name': name,
    'ok': isOk,
    'value': ?value,
    'max': ?max,
  };
}

/// The phone that rings for the account.
@immutable
class AccountPhone {
  const AccountPhone({
    required this.name,
    required this.isIPhone,
    required this.confirmedAt,
    required this.isUpToDate,
    this.checkedAt,
    this.items = const [],
  });

  factory AccountPhone.fromValue(Map<String, dynamic> value) {
    final check = value['check'] as Map<String, dynamic>?;
    return AccountPhone(
      name: value['name'] as String,
      isIPhone: value['platform'] == 'IPHONE',
      confirmedAt: _instant(value['confirmedAt']),
      isUpToDate: value['upToDate'] as bool,
      checkedAt: _instantOrNull(check?['checkedAt']),
      items: check == null
          ? const []
          : ServerValue.list(check['items'], AccountCheckItem.fromValue),
    );
  }

  final String name;
  final bool isIPhone;

  /// When it last told what it is going to ring.
  final DateTime confirmedAt;

  /// Whether that was by the roster as it is now. A phone that nobody opens
  /// may not have heard of the last change.
  final bool isUpToDate;

  /// When it was looked over, null where it never was.
  final DateTime? checkedAt;
  final List<AccountCheckItem> items;

  /// Whether it is to ring at all. One that was told to be quiet hands in an
  /// empty list, and is not looked over for that.
  bool get isOn => items.isNotEmpty;

  /// Whether nothing of it can be heard before somebody lets it ring.
  bool get isSilent =>
      isIPhone &&
      items.any((item) => item.name == WakePointKind.leave.code && !item.isOk);

  WakeCheck get check => WakeCheck.told(
    [
      for (final AccountCheckItem(:name, :isOk, :value, :max) in items)
        (name: name, isOk: isOk, value: value, max: max),
    ],
    isIPhone: isIPhone,
    isUpToDate: isUpToDate,
  );

  Map<String, Object?> toValue() => {
    'name': name,
    'platform': isIPhone ? 'IPHONE' : 'ANDROID_PHONE',
    'confirmedAt': confirmedAt.millisecondsSinceEpoch,
    'upToDate': isUpToDate,
    'check': switch (checkedAt) {
      null => null,
      final at => {
        'checkedAt': at.millisecondsSinceEpoch,
        'items': [for (final item in items) item.toValue()],
      },
    },
  };
}

/// What the account knows of the alarms of its phone.
@immutable
class AccountAlarms {
  const AccountAlarms({this.phone, this.alarms = const []});

  factory AccountAlarms.fromValue(Map<String, dynamic> value) => AccountAlarms(
    phone: switch (value['phone']) {
      final Map<String, dynamic> phone => AccountPhone.fromValue(phone),
      _ => null,
    },
    alarms: ServerValue.list(value['alarms'], AccountAlarm.fromValue),
  );

  /// Null where no phone rings for the account.
  final AccountPhone? phone;

  /// The next one first, after those of the last twelve hours.
  final List<AccountAlarm> alarms;

  /// The alarm that rings when [alarm] does, for the same duty.
  AccountAlarm? same(AccountAlarm alarm) =>
      alarms.where(alarm.isSameAs).firstOrNull;

  /// Those that nobody got up for yet, the next one first.
  List<AccountAlarm> after(DateTime instant) => [
    for (final alarm in alarms)
      if (alarm.awakeAt == null && alarm.ringsAt.isAfter(instant)) alarm,
  ];

  /// When the phone is going to ring for the alarm of [key], as far as it told.
  DateTime? timeOf(String key) =>
      alarms.where((alarm) => alarm.key == key).firstOrNull?.ringsAt;

  /// In the shape it came in.
  Map<String, Object?> toValue() => {
    'phone': phone?.toValue(),
    'alarms': [for (final alarm in alarms) alarm.toAnswer()],
  };
}

/// All a phone tells the account of its alarms at once: what it is going to
/// ring, and whether it is able to.
@immutable
class AlarmReport {
  const AlarmReport({
    required this.cursor,
    required this.sentAt,
    required this.alarms,
    this.items = const [],
  });

  /// How far this phone knew the roster when it worked them out.
  final String? cursor;

  /// By the phone's own clock, which is what it rings by.
  final DateTime sentAt;
  final List<AccountAlarm> alarms;
  final List<AccountCheckItem> items;

  Map<String, Object?> toValue() => {
    'cursor': cursor,
    'sentAt': sentAt.millisecondsSinceEpoch,
    'alarms': [for (final alarm in alarms) alarm.toValue()],
    'check': items.isEmpty
        ? null
        : {
            'checkedAt': sentAt.millisecondsSinceEpoch,
            'items': [for (final item in items) item.toValue()],
          },
  };
}
