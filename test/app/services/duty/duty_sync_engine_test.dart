import 'dart:math';

import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_duty_server.dart';
import '../../../helpers/memory_box.dart';

const _hour = 60 * 60 * 1000;
const _dates = [
  '2026-12-01',
  '2026-12-02',
  '2026-12-03',
  '2026-12-04',
  '2026-12-05',
  '2026-12-06',
];
const _typeIds = ['D', 'E', 'N', 'O', null];

class _Phone {
  _Phone(this.server, this.id, {this.skew = 0});

  FakeDutyServer server;
  final int id;

  /// How far its clock is off.
  final int skew;
  int now = 0;

  final storage = MemoryStorage();
  late DutyRecords records;

  Future<void> start() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    records = DutyRecords(box, now: _clock);
  }

  DateTime _clock() => DateTime.fromMillisecondsSinceEpoch(now + skew);

  /// The days as the screen shows them.
  Map<String, DutyDay> get days => {
    for (final MapEntry(:key, value: record)
        in records.of(DutyCollection.days).entries)
      if (record.value case final value?) key: DutyDay.fromValue(value),
  }..removeWhere((_, day) => day.isEmpty);

  bool edit(String date, Map<String, dynamic> fields) => records.edit(
    DutyCollection.days,
    date,
    fields,
    initial: DutyDay.empty.toValue(),
  );

  String editAnything(Random random, int now) {
    this.now = now;
    final date = _dates[random.nextInt(_dates.length)];
    switch (random.nextInt(5)) {
      case 0:
        records.delete(DutyCollection.days, date);
      case 1:
        edit(date, {'overtimeMinutes': random.nextInt(600)});
      case 2:
        edit(date, {'wishedOff': !(days[date]?.wishedOff ?? false)});
      default:
        edit(date, {'typeId': _typeIds[random.nextInt(_typeIds.length)]});
    }
    return date;
  }

  Future<DutySyncFailure?> sync(
    int now, {
    bool losesAnswer = false,
    void Function()? whileWaiting,
    int batchSize = 1000,
    int pageSize = 1000,
    List<DutyOverruled>? overruled,
    DutyPictureSend? sendPicture,
  }) {
    this.now = now;
    var waiting = whileWaiting;
    return DutySyncEngine(
      records,
      now: _clock,
      batchSize: batchSize,
      sendPicture: sendPicture,
      send: (request) async {
        final answer = server.sync(id, request, now: now, pageSize: pageSize);
        waiting?.call();
        waiting = null;
        return losesAnswer
            ? (answer: null, failure: DutySyncFailure.unreachable)
            : (answer: answer, failure: null);
      },
    ).run(onOverruled: overruled?.add);
  }
}

Future<_Phone> _phone(FakeDutyServer server, int id, {int skew = 0}) async {
  final phone = _Phone(server, id, skew: skew);
  await phone.start();
  return phone;
}

void main() {
  const start = 1798300800000;

  for (var seed = 1; seed <= 40; seed++) {
    test(
      'phones that edit and lose answers in any order end alike ($seed)',
      () async {
        final random = Random(seed);
        final server = FakeDutyServer();
        final phones = [
          await _phone(server, 1, skew: -3 * _hour),
          await _phone(server, 2),
          await _phone(server, 3, skew: 2 * _hour),
        ];
        var now = start;
        for (var step = 0; step < 150; step++) {
          now += 1 + random.nextInt(_hour);
          final phone = phones[random.nextInt(3)];
          switch (random.nextInt(13)) {
            case < 5:
              phone.editAnything(random, now);
            case < 8:
              await phone.sync(now, pageSize: 3, batchSize: 2);
            case 8:
              await phone.sync(now, losesAnswer: true);
            case 9:
              await phone.sync(
                now,
                whileWaiting: () => phone.editAnything(random, now),
              );
            case 10:
              // The app was closed and opened again.
              await phone.start();
            case 11:
              if (random.nextInt(6) == 0) server.epoch++;
            default:
              for (final date in _dates) {
                server.editByServer('dutyDays', date, {
                  'typeId': _typeIds[random.nextInt(_typeIds.length)],
                });
              }
          }
        }
        for (var round = 0; round < 2; round++) {
          for (final phone in phones) {
            expect(await phone.sync(++now), isNull);
          }
        }
        final fresh = await _phone(server, 9);
        await fresh.sync(++now);
        for (final phone in phones) {
          expect(phone.days, fresh.days);
          expect(phone.records.hasUnsent, isFalse);
        }
        expect(fresh.days, isNotEmpty);
      },
    );
  }

  test(
    'an edit after everyone is even stays, whatever the clock says',
    () async {
      final server = FakeDutyServer();
      final behind = await _phone(server, 1, skew: -3 * _hour);
      final ahead = await _phone(server, 2, skew: 2 * _hour);
      ahead
        ..now = start
        ..edit('2026-12-01', {'typeId': 'D'});
      await ahead.sync(start);
      await behind.sync(start + 100);
      behind
        ..now = start + 200
        ..edit('2026-12-01', {'typeId': 'N'});
      await behind.sync(start + 200);
      await ahead.sync(start + 300);
      expect(ahead.days['2026-12-01']!.typeId, 'N');
    },
  );

  test('a roster from the ward leaves what was written down here', () async {
    final server = FakeDutyServer();
    final phone = await _phone(server, 1);
    phone
      ..now = start
      ..edit('2026-12-01', {'overtimeMinutes': 40});
    server.editByServer('dutyDays', '2026-12-01', {'typeId': 'E'});
    await phone.sync(start);
    expect(
      phone.days['2026-12-01'],
      const DutyDay(typeId: 'E', overtimeMinutes: 40),
    );
    expect(server.of('dutyDays')['2026-12-01']!['typeId'], 'E');
    expect(server.of('dutyDays')['2026-12-01']!['overtimeMinutes'], 40);
  });

  test('takes everything again once it knows of more kinds', () async {
    final server = FakeDutyServer();
    final newer = await _phone(server, 1);
    final older = await _phone(server, 2);
    newer.records.create(DutyCollection.applications, '7', const {
      'appliedOn': '2026-12-11',
    });
    newer.edit('2026-12-01', {'typeId': 'D'});
    await newer.sync(start);
    await older.sync(start + 1);
    // What a version without them leaves behind.
    older.storage.saved.remove('jobApplications/7');
    older.storage.saved['collections'] = 'dutyDays dutyTypes';
    await older.start();
    expect(older.records.valuesOf(DutyCollection.applications), isEmpty);
    older.edit('2026-12-01', {'overtimeMinutes': 30});

    await older.sync(start + 2);
    expect(older.records.valuesOf(DutyCollection.applications), {
      '7': {'appliedOn': '2026-12-11'},
    });
    expect(
      older.days['2026-12-01'],
      const DutyDay(typeId: 'D', overtimeMinutes: 30),
    );
    await older.records.save();
    final cursor = older.records.cursor;
    expect(cursor, isNotNull);
    await older.start();
    expect(older.records.cursor, cursor, reason: 'only once');
  });

  test('what the account has lost goes there again', () async {
    final server = FakeDutyServer();
    final phone = await _phone(server, 1);
    phone
      ..edit('2026-12-01', {'typeId': 'D'})
      ..edit('2026-12-02', {'typeId': 'E'})
      ..edit('2026-12-03', {'typeId': 'N'});
    await phone.sync(start);
    phone.records.delete(DutyCollection.days, '2026-12-03');
    await phone.sync(start + 1);

    // The server is back from a backup just as the app came to know of more
    // kinds and asks for everything: no cursor tells the two apart.
    phone
      ..server = (FakeDutyServer()..epoch = 2)
      ..records.cursor = null;
    final other = await _phone(phone.server, 2);
    other.edit('2026-12-05', {'typeId': 'O'});
    await other.sync(start + 2);

    await phone.sync(start + 3, pageSize: 1);
    expect(phone.days.keys, {'2026-12-01', '2026-12-02', '2026-12-05'});
    expect(phone.records.hasUnsent, isFalse);
    await other.sync(start + 4);
    expect(other.days, phone.days);
  });

  test('what was not chosen here stays as the account has it', () async {
    final server = FakeDutyServer();
    final other = await _phone(server, 1);
    other.records.create(DutyCollection.applications, '7', const {
      'appliedOn': null,
      'interviewOn': '2027-01-15',
      'interviewManual': true,
    });
    await other.sync(start);
    final phone = await _phone(server, 2);
    phone.now = start + 1;
    phone.records.create(
      DutyCollection.applications,
      '7',
      const {
        'appliedOn': '2026-12-11',
        'interviewOn': '2027-01-14',
        'interviewManual': false,
      },
      chosen: {'appliedOn'},
    );
    await phone.sync(start + 1);
    expect(phone.records.valuesOf(DutyCollection.applications)['7'], {
      'appliedOn': '2026-12-11',
      'interviewOn': '2027-01-15',
      'interviewManual': true,
    });
  });

  test('tells of an edit that gave way to a later one', () async {
    final server = FakeDutyServer();
    final first = await _phone(server, 1);
    final second = await _phone(server, 2);
    first
      ..now = start
      ..edit('2026-12-01', {'typeId': 'D'});
    second
      ..now = start + 1000
      ..edit('2026-12-01', {'typeId': 'N'});
    await second.sync(start + 2000);
    final overruled = <DutyOverruled>[];
    await first.sync(start + 3000, overruled: overruled);
    expect(first.days['2026-12-01']!.typeId, 'N');
    expect(overruled.single.mine!['typeId'], 'D');
    expect(overruled.single.deviceName, 'device 2');
  });

  test('leaves alone what the server turned down, until it changes', () async {
    final server = FakeDutyServer()..unknown = {'dutyDays'};
    final phone = await _phone(server, 1);
    phone
      ..now = start
      ..edit('2026-12-01', {'typeId': 'D'});
    await phone.sync(start);
    expect(phone.days['2026-12-01']!.typeId, 'D');
    expect(phone.records.hasUnsent, isFalse);

    // A server that has learned of it gets it after the next start.
    server.unknown = {};
    await phone.sync(start + 1);
    expect(server.of('dutyDays'), isEmpty);
    await phone.start();
    expect(phone.records.hasUnsent, isTrue);
    await phone.sync(start + 2);
    expect(server.of('dutyDays')['2026-12-01']!['typeId'], 'D');
  });

  test('sends a lot in parts and takes a lot in pages', () async {
    final server = FakeDutyServer();
    final phone = await _phone(server, 1);
    phone.now = start;
    for (var i = 0; i < 25; i++) {
      phone.edit(
        DateTime.utc(2026, 12, 1 + i).toIso8601String().substring(0, 10),
        {'typeId': 'D'},
      );
    }
    await phone.sync(start, batchSize: 10);
    expect(server.of('dutyDays'), hasLength(25));
    final other = await _phone(server, 2);
    await other.sync(start, pageSize: 10);
    expect(other.days, hasLength(25));
  });

  test('keeps everything unsent without an answer', () async {
    final server = FakeDutyServer();
    final phone = await _phone(server, 1);
    phone
      ..now = start
      ..edit('2026-12-01', {'typeId': 'D'});
    await phone.records.save();
    expect(
      await phone.sync(start, losesAnswer: true),
      DutySyncFailure.unreachable,
    );
    await phone.start();
    expect(phone.records.unsentCount, 1);
    expect(phone.records.cursor, isNull);
  });

  group('a record that names a picture', () {
    late FakeDutyServer server;
    late _Phone phone;
    late List<String> pictures;

    void make(String id, String image) => phone.records.create(
      DutyCollection.myItems,
      id,
      {'name': '고양이', 'look': 'so', 'image': image, 'madeAt': start},
    );

    setUp(() async {
      server = FakeDutyServer();
      phone = await _phone(server, 1);
      pictures = [];
      make('myAAAAAAAAAA', 'aa');
      make('myBBBBBBBBBB', 'bb');
      phone.edit('2026-12-01', {'typeId': 'D'});
    });

    /// Takes the pictures, and [refused] ones not.
    DutyPictureSend takes({String? refused, DutySyncFailure? otherwise}) =>
        (hash) async {
          // None of what names it is there before it is.
          expect(
            server.of('myItems').values.nonNulls.map((item) => item['image']),
            isNot(contains(hash)),
          );
          pictures.add(hash);
          return hash == refused ? otherwise : null;
        };

    test('goes after it', () async {
      expect(await phone.sync(start, sendPicture: takes()), isNull);
      expect(pictures, ['aa', 'bb']);
      expect(server.of('myItems'), hasLength(2));
      expect(phone.records.hasUnsent, isFalse);
      // Another name is no other picture.
      phone.records.edit(DutyCollection.myItems, 'myAAAAAAAAAA', {
        'name': '나비',
      }, initial: const {});
      expect(await phone.sync(start + 1, sendPicture: takes()), isNull);
      expect(pictures, hasLength(2));
      expect(server.of('myItems')['myAAAAAAAAAA']!['name'], '나비');
    });

    test('stays here where the account does not take it', () async {
      expect(
        await phone.sync(
          start,
          sendPicture: takes(refused: 'aa', otherwise: DutySyncFailure.refused),
        ),
        isNull,
      );
      expect(server.of('myItems').keys, ['myBBBBBBBBBB']);
      expect(server.of('dutyDays'), hasLength(1));
      bool isOnlyHere(String id) =>
          phone.records.isTurnedDown(DutyCollection.myItems, id);
      expect(isOnlyHere('myAAAAAAAAAA'), isTrue);
      expect(isOnlyHere('myBBBBBBBBBB'), isFalse);
      // It is no reason to say that something waits to be saved.
      expect(phone.records.hasUnsent, isFalse);
      expect(phone.records.valuesOf(DutyCollection.myItems), hasLength(2));
    });

    test('waits with everything else for a server that is away', () async {
      expect(
        await phone.sync(
          start,
          sendPicture: takes(
            refused: 'aa',
            otherwise: DutySyncFailure.unreachable,
          ),
        ),
        DutySyncFailure.unreachable,
      );
      expect(server.of('myItems'), isEmpty);
      expect(phone.records.unsentCount, 3);
      expect(await phone.sync(start + 1, sendPicture: takes()), isNull);
      expect(server.of('myItems'), hasLength(2));
      expect(phone.records.hasUnsent, isFalse);
    });

    test('goes without it once it is thrown away', () async {
      phone.records.delete(DutyCollection.myItems, 'myAAAAAAAAAA');
      expect(await phone.sync(start, sendPicture: takes()), isNull);
      expect(pictures, ['bb']);
    });
  });
}
