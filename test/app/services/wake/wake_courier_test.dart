import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_courier.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/fake_wake_server.dart';
import '../../../helpers/friend_line.dart';

void main() {
  late FakeWakePhone phone;
  late FakeFriendServer server;
  late FakePerson me;
  late FriendLine line;

  final rings = FakeWakeServer.instantOf('2026-12-09 05:20');
  final up = FakeWakeServer.instantOf('2026-12-09 05:21');

  setUp(() {
    phone = FakeWakePhone();
    server = FakeFriendServer(now: () => dutyTime('2026-12-09 05:22'));
    me = server.add('김가나');
    server.wake!.rings(me, '2026-12-09', '2026-12-09 05:20');
    line = FriendLine(server, me: me);
  });

  Future<bool> run() => WakeCourier(
    phone: WakePhone(),
    api: WakeApi(line),
    now: () => DateTime.fromMillisecondsSinceEpoch(up + 60000, isUtc: true),
    rest: Duration.zero,
  ).run();

  Map<String, Object?> record({
    String key = '2026-12-09:WAKE',
    int? offAt,
    bool isSent = false,
  }) => {
    'key': key,
    'title': '데이 기상',
    'at': rings,
    'rangAt': rings,
    'offAt': offAt,
    'isSent': isSent,
  };

  int? awakeAt() =>
      server.wake!.phones[me.id]!.alarms['2026-12-09:WAKE']!.awakeAt;

  test('tells what the app could not', () async {
    phone.records = [
      record(key: '2026-12-08:WAKE', offAt: up, isSent: true),
      record(offAt: up),
      record(key: 'TEST', offAt: up),
      record(key: '2026-12-10:WAKE'),
    ];
    expect(await run(), isTrue);
    expect(awakeAt(), up);
    expect(line.asked, hasLength(1));
    expect(
      [for (final it in phone.records) it['isSent']],
      [isTrue, isTrue, isFalse, isFalse],
    );
    line.asked.clear();
    expect(await run(), isTrue);
    expect(line.asked, isEmpty);
  });

  test('gives a line that is not there yet some time', () async {
    phone.records = [record(offAt: up)];
    line.trouble = 0;
    expect(await run(), isFalse);
    expect(line.asked.length, greaterThan(3));
    expect(phone.records.single['isSent'], isFalse);
    line
      ..trouble = 409
      ..asked.clear();
    // The same answer will not do later either.
    expect(await run(), isTrue);
    expect(line.asked, hasLength(1));
    expect(phone.records.single['isSent'], isTrue);
  });

  test('keeps an answer nobody waits for any more to itself', () async {
    phone.records = [
      record(offAt: up - const Duration(days: 2).inMilliseconds),
    ];
    expect(await run(), isTrue);
    expect(line.asked, isEmpty);
  });

  test('has quiet what they turned off elsewhere', () async {
    WakeCall call(int at) => WakeCall(
      key: '2026-12-09:WAKE',
      rings: [DateTime.fromMillisecondsSinceEpoch(at, isUtc: true)],
      title: '데이 기상',
      text: '',
      page: const WakePage(kind: WakePageKind.wake),
    );
    await phone.ring(call(rings));
    await run();
    expect(phone.names, isNot(contains('off')));
    server.wake!.phones[me.id]!.alarms['2026-12-09:WAKE']!.awakeAt = up;
    await run();
    expect(phone.calls.singleWhere((it) => it.$1 == 'off').$2, {
      'key': '2026-12-09:WAKE',
      'isKnown': true,
    });
    // Not one that has moved since.
    await phone.ring(call(rings + 60000));
    phone.calls.clear();
    await run();
    expect(phone.names, isNot(contains('off')));
  });
}
