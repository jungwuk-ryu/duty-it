import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:flutter_test/flutter_test.dart';

/// Twenty past five in the morning of a day in December 2026, in Korea.
DateTime _at(int day) => DateTime.utc(2026, 12, day - 1, 20, 20);

Map<String, dynamic> _alarm(int day, {DateTime? awakeAt}) => {
  'dutyDate': '2026-12-${'$day'.padLeft(2, '0')}',
  'kind': 'WAKE',
  'ringsAt': _at(day).millisecondsSinceEpoch,
  'awakeAt': awakeAt?.millisecondsSinceEpoch,
};

void main() {
  final answer = {
    'phone': {
      'name': 'iPhone 17e',
      'platform': 'IPHONE',
      'confirmedAt': _at(8).millisecondsSinceEpoch,
      'upToDate': true,
      'check': {
        'checkedAt': _at(8).millisecondsSinceEpoch,
        'items': [
          {'name': 'LEAVE', 'ok': true},
          {'name': 'BATTERY', 'ok': true, 'value': 62, 'max': 100},
        ],
      },
    },
    'alarms': [
      _alarm(8, awakeAt: _at(8).add(const Duration(minutes: 1))),
      _alarm(9),
      // Up before it rang.
      _alarm(10, awakeAt: _at(10).subtract(const Duration(minutes: 20))),
      _alarm(11),
    ],
  };

  test('those to come are the ones nobody has answered', () {
    final account = AccountAlarms.fromValue(answer);
    List<String> after(DateTime time) => [
      for (final alarm in account.after(time)) alarm.day,
    ];
    expect(after(_at(7)), ['2026-12-09', '2026-12-11']);
    expect(after(_at(9)), ['2026-12-11']);
    expect(account.timeOf('2026-12-10:WAKE'), _at(10));
    expect(account.timeOf('2026-12-12:WAKE'), isNull);
  });

  test('is kept in the shape it came in', () {
    final kept = AccountAlarms.fromValue(answer).toValue();
    final again = AccountAlarms.fromValue(kept.cast<String, dynamic>());
    expect(again.toValue(), kept);
    expect(again.alarms.map((alarm) => alarm.awakeAt), [
      isNotNull,
      isNull,
      isNotNull,
      isNull,
    ]);
    expect(again.phone!.check.points, hasLength(2));
    expect(again.phone!.checkedAt, _at(8));
    // A phone that never handed any in, or was signed out since.
    final none = AccountAlarms.fromValue(const {'phone': null, 'alarms': []});
    expect(none.toValue(), {'phone': null, 'alarms': isEmpty});
  });

  test('a phone that was told to be quiet is not looked over', () {
    AccountPhone phone(Map<String, dynamic>? check) => AccountPhone.fromValue({
      ...answer['phone']! as Map<String, dynamic>,
      'check': check,
    });
    expect((phone(null).isOn, phone(null).isSilent), (false, false));
    Map<String, dynamic> of(String name, {required bool isOk}) => {
      'checkedAt': _at(8).millisecondsSinceEpoch,
      'items': [
        {'name': name, 'ok': isOk},
      ],
    };
    expect(phone(of('LEAVE', isOk: true)).isSilent, isFalse);
    expect(phone(of('LEAVE', isOk: false)).isSilent, isTrue);
    expect(phone(of('VOLUME', isOk: false)).isSilent, isFalse);
  });
}
