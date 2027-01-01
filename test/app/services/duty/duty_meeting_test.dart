import 'dart:math';

import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/duty/duty_meeting.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_duty_server.dart';
import '../../../helpers/memory_box.dart';

const _start = 1798300800000;
const _type = {'letter': '콜', 'name': '콜 대기', 'kind': 'CALL', 'sortOrder': 1};

class _Phone {
  _Phone(this.server, this.id);

  final FakeDutyServer server;
  final int id;
  int now = _start;
  late DutyRecords records;

  Future<void> open() async {
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    records = DutyRecords(
      box,
      now: () => DateTime.fromMillisecondsSinceEpoch(now),
    );
  }

  void day(String date, Map<String, dynamic> fields) => records.edit(
    DutyCollection.days,
    date,
    fields,
    initial: DutyDay.empty.toValue(),
  );

  Map<String, dynamic>? value(DutyCollection collection, String key) =>
      records.find(collection, key)?.value;

  Future<({Map<String, dynamic>? answer, DutySyncFailure? failure})> _send(
    Map<String, dynamic> request,
  ) async => (answer: server.sync(id, request, now: now), failure: null);

  Future<void> sync() async => expect(
    await DutySyncEngine(
      records,
      send: _send,
      now: () => DateTime.fromMillisecondsSinceEpoch(now),
    ).run(),
    isNull,
  );

  Future<DutyMeeting> meet({bool wasElsewhere = false}) async {
    final (:account, :failure) = await DutySyncEngine.fetch(
      send: _send,
      owner: 'A',
    );
    expect(failure, isNull);
    return DutyMeeting(records, account!, wasElsewhere: wasElsewhere);
  }
}

void main() {
  late FakeDutyServer server;
  late _Phone phone;

  Future<_Phone> another(int id) async {
    final other = _Phone(server, id);
    await other.open();
    return other;
  }

  /// Puts [days] into the account from another phone.
  Future<_Phone> accountHas(Map<String, Map<String, dynamic>> days) async {
    final other = await another(9);
    days.forEach(other.day);
    await other.sync();
    return other;
  }

  setUp(() async {
    server = FakeDutyServer();
    phone = await another(1);
  });

  DutyRoster accountRoster() => DutyRoster.fromValues(
    types: {
      for (final MapEntry(:key, :value) in server.of('dutyTypes').entries)
        key: ?value,
    },
    days: {
      for (final MapEntry(:key, :value) in server.of('dutyDays').entries)
        key: ?value,
    },
  );

  test('a phone with nothing takes the roster of the account', () async {
    await accountHas({
      '2026-12-01': {'typeId': 'D'},
    });
    // Something tried out and taken back is not a wish to delete it.
    phone
      ..now = _start + 1000
      ..day('2026-12-01', {'typeId': 'N'})
      ..records.delete(DutyCollection.days, '2026-12-01')
      ..day('2026-12-02', {'wishedOff': true})
      ..day('2026-12-02', {'wishedOff': false});
    final met = await phone.meet();
    expect(met.needsAnswer, isFalse);
    met.settle(met.plain);
    expect(phone.value(DutyCollection.days, '2026-12-01')!['typeId'], 'D');
    expect(phone.records.hasUnsent, isFalse);
    expect(phone.records.owner, 'A');
    expect(phone.records.cursor, isNotNull);
  });

  test('an empty account gets the roster of the phone', () async {
    phone
      ..day('2026-12-01', {'typeId': 'D'})
      ..records.create(DutyCollection.types, 'abcdefgh', _type);
    final met = await phone.meet();
    expect(met.isAccountEmpty, isTrue);
    expect(met.needsAnswer, isFalse);
    met.settle(met.plain);
    await phone.sync();
    expect(server.of('dutyDays')['2026-12-01']!['typeId'], 'D');
    expect(server.of('dutyTypes')['abcdefgh']!['letter'], '콜');
  });

  test('asks only where each has something of its own', () async {
    await accountHas({
      '2026-12-01': {'typeId': 'D'},
      '2026-12-02': {'typeId': 'E'},
    });
    phone.day('2026-12-01', {'typeId': 'D'});
    expect((await phone.meet()).needsAnswer, isFalse);
    // Another account's is not mixed in unasked, unless it is the same.
    expect((await phone.meet(wasElsewhere: true)).needsAnswer, isFalse);

    phone.day('2026-12-03', {'typeId': 'N'});
    final met = await phone.meet();
    expect(met.needsAnswer, isTrue);
    expect(met.onlyHere, [DateTime.utc(2026, 12, 3)]);
    expect(met.onlyThere, [DateTime.utc(2026, 12, 2)]);
    expect(met.inConflict, isEmpty);

    phone.day('2026-12-02', {'typeId': 'O'});
    expect(met.inConflict, [DateTime.utc(2026, 12, 2)]);
  });

  test("asks before another account's roster goes anywhere", () async {
    phone.day('2026-12-03', {'typeId': 'N'});
    expect((await phone.meet()).needsAnswer, isFalse);
    expect((await phone.meet(wasElsewhere: true)).needsAnswer, isTrue);
  });

  test('puts both together day by day', () async {
    await accountHas({
      '2026-12-01': {'typeId': 'D', 'overtimeMinutes': 30},
      '2026-12-02': {'typeId': 'E'},
      '2026-12-03': {'typeId': 'O'},
    });
    phone
      ..day('2026-12-01', {'typeId': 'N'})
      ..day('2026-12-02', {'wishedOff': true})
      ..day('2026-12-04', {'typeId': 'N'});
    final met = await phone.meet();
    met.settle(DutyMerge.both);
    await phone.sync();
    final days = accountRoster().days;
    expect(
      days[DateTime.utc(2026, 12, 1)],
      const DutyDay(typeId: 'N', overtimeMinutes: 30),
    );
    expect(
      days[DateTime.utc(2026, 12, 2)],
      const DutyDay(typeId: 'E', wishedOff: true),
    );
    expect(days[DateTime.utc(2026, 12, 3)], const DutyDay(typeId: 'O'));
    expect(days[DateTime.utc(2026, 12, 4)], const DutyDay(typeId: 'N'));
  });

  test('the account ends up with what was shown, whichever is kept', () async {
    const typeIds = ['D', 'E', 'N', 'O', null];
    for (var seed = 0; seed < 30; seed++) {
      final random = Random(seed);
      Map<String, dynamic> something() => {
        'typeId': typeIds[random.nextInt(typeIds.length)],
        if (random.nextBool()) 'wishedOff': random.nextBool(),
        if (random.nextInt(3) == 0) 'overtimeMinutes': random.nextInt(90),
      };
      Map<String, Map<String, dynamic>> days() => {
        for (var day = 1; day <= 9; day++)
          if (random.nextBool()) '2026-12-0$day': something(),
      };
      server = FakeDutyServer();
      final other = await accountHas(days());
      phone = await another(1);
      phone.now = _start - 50000 + random.nextInt(100000);
      days().forEach(phone.day);
      if (random.nextBool()) {
        phone.records.create(DutyCollection.types, 'abcdefgh', _type);
      }
      final met = await phone.meet();
      final choice = DutyMerge.values[random.nextInt(3)];
      final shown = met.rosterAfter(choice);
      met.settle(choice);
      phone.now = other.now = _start + 200000;
      await phone.sync();
      await other.sync();
      expect(accountRoster().days, shown.days, reason: 'seed $seed');
      expect(accountRoster().types, shown.types);
      expect(
        DutyRoster.fromValues(
          types: other.records.valuesOf(DutyCollection.types),
          days: other.records.valuesOf(DutyCollection.days),
        ).days,
        shown.days,
      );
      expect(phone.records.hasUnsent, isFalse);
    }
  });

  test('an alarm turned off stays with the roster it is of', () async {
    void skip(_Phone phone, String date, {bool skips = true}) =>
        phone.records.edit(DutyCollection.wakeDays, date, {
          'skipsWake': skips,
        }, initial: WakeDay.none.toValue());
    for (final choice in DutyMerge.values) {
      server = FakeDutyServer();
      final other = await another(9);
      other
        ..day('2026-12-01', {'typeId': 'D'})
        ..day('2026-12-03', {'typeId': 'D'})
        ..day('2026-12-04', {'typeId': 'D'});
      skip(other, '2026-12-01');
      skip(other, '2026-12-04');
      skip(other, '2026-12-03');
      skip(other, '2026-12-03', skips: false);
      await other.sync();
      phone = await another(1);
      phone
        ..day('2026-12-01', {'typeId': 'N'})
        ..day('2026-12-02', {'typeId': 'D'});
      skip(phone, '2026-12-02');
      final met = await phone.meet();
      met.settle(choice);
      await phone.sync();
      final skipped = {
        for (final MapEntry(:key, :value)
            in phone.records.valuesOf(DutyCollection.wakeDays).entries)
          if (value['skipsWake'] == true) key,
      };
      expect(skipped, switch (choice) {
        DutyMerge.phone => {'2026-12-02'},
        DutyMerge.account => {'2026-12-01', '2026-12-04'},
        // The first is a night by now, which nothing was turned off for.
        DutyMerge.both => {'2026-12-02', '2026-12-04'},
      });
      expect({
        for (final MapEntry(:key, :value) in server.of('wakeAlarmDays').entries)
          if (value?['skipsWake'] == true) key,
      }, skipped);
    }
  });

  group('the role', () {
    void choose(_Phone on, Map<String, dynamic> fields) => on.records.edit(
      DutyCollection.settings,
      'main',
      fields,
      initial: const {'role': null, 'opensFirst': false},
    );
    Map<String, dynamic>? role() =>
        phone.value(DutyCollection.settings, 'main');

    test('is the one chosen last, with what goes along with it', () async {
      final other = await another(9);
      choose(other, {'role': 'NURSE', 'opensFirst': true});
      await other.sync();
      phone.now = _start - 1000;
      choose(phone, {'role': 'STUDENT'});
      final earlier = await phone.meet();
      earlier.settle(earlier.plain);
      expect(role(), {'role': 'NURSE', 'opensFirst': true});

      phone = await another(2);
      phone.now = _start + 1000;
      choose(phone, {'role': 'STUDENT'});
      final later = await phone.meet();
      later.settle(DutyMerge.account);
      expect(role(), {'role': 'STUDENT', 'opensFirst': true});
      await phone.sync();
      expect(server.of('dutySpaceSettings')['main']!['role'], 'STUDENT');
    });

    test('stays where the account has none', () async {
      choose(phone, {'role': 'NURSE'});
      await phone.sync();
      server = FakeDutyServer();
      final moved = _Phone(server, 1)..records = phone.records;
      final met = await moved.meet(wasElsewhere: true);
      met.settle(met.plain);
      expect(moved.value(DutyCollection.settings, 'main')!['role'], 'NURSE');
    });
  });

  group('jobs applied for', () {
    void apply(_Phone on, String id, String day, [String? interview]) =>
        on.records.create(DutyCollection.applications, id, {
          'appliedOn': day,
          'interviewOn': interview,
          'interviewManual': interview != null,
        });
    Map<String, Object?> appliedOn(_Phone on) => {
      for (final MapEntry(:key, :value)
          in on.records.valuesOf(DutyCollection.applications).entries)
        key: value['appliedOn'],
    };

    for (final choice in DutyMerge.values) {
      test('are all there with the roster of ${choice.name}', () async {
        final other = await accountHas({
          '2026-12-01': {'typeId': 'D'},
        });
        apply(other, '1', '2026-12-01', '2027-01-14');
        apply(other, '2', '2026-12-02');
        await other.sync();
        phone
          ..now = _start - 1000
          ..day('2026-12-01', {'typeId': 'N'});
        apply(phone, '1', '2026-12-05');
        phone.now = _start + 1000;
        apply(phone, '3', '2026-12-03');
        (await phone.meet()).settle(choice);
        expect(appliedOn(phone), {
          '1': '2026-12-01',
          '2': '2026-12-02',
          '3': '2026-12-03',
        });
        expect(
          phone.value(DutyCollection.applications, '1')!['interviewOn'],
          '2027-01-14',
          reason: 'the later word on it',
        );
        await phone.sync();
        expect(server.of('jobApplications').keys, ['1', '2', '3']);
      });
    }

    test('stay with the account that knows of them', () async {
      apply(phone, '1', '2026-12-01');
      await phone.sync();
      server = FakeDutyServer();
      final moved = _Phone(server, 1)..records = phone.records;
      final met = await moved.meet(wasElsewhere: true);
      expect(met.needsAnswer, isFalse);
      met.settle(met.plain);
      expect(appliedOn(moved), isEmpty);
      await moved.sync();
      expect(server.of('jobApplications'), isEmpty);
    });

    for (final (choice, there) in [
      (DutyMerge.both, ['1', '2']),
      (DutyMerge.account, <String>[]),
    ]) {
      test('go to another account only when told to: ${choice.name}', () async {
        apply(phone, '1', '2026-12-01');
        await phone.sync();
        // This one the first account has not heard of. It is nowhere else.
        apply(phone, '2', '2026-12-02');
        server = FakeDutyServer();
        final moved = _Phone(server, 1)..records = phone.records;
        final met = await moved.meet(wasElsewhere: true);
        expect(met.needsAnswer, isTrue);
        expect(met.onlyHere, isEmpty);
        expect(met.onlyOnPhone, 1);
        expect(met.alsoHere, {DutyCollection.applications: 2});
        met.settle(choice);
        await moved.sync();
        expect(server.of('jobApplications').keys, there);
      });
    }

    test('are nothing to ask about where that account has them too', () async {
      final other = await another(9);
      apply(other, '1', '2026-12-01');
      await other.sync();
      apply(phone, '1', '2026-12-01');
      final met = await phone.meet(wasElsewhere: true);
      expect(met.needsAnswer, isFalse);
      met.settle(met.plain);
      expect(appliedOn(phone), {'1': '2026-12-01'});
    });
  });

  group('a decorated calendar', () {
    void decorate(_Phone on, String date, Map<String, dynamic> fields) =>
        on.records.edit(DutyCollection.decorDays, date, {
          for (final field in DutyCollection.decorDays.fields) field: null,
          ...fields,
        }, initial: const {});
    const tape = {'tapePattern': 'dot', 'tapeDays': 2, 'tapeText': '둘이서'};

    test('fills up from both sides', () async {
      final other = await another(9);
      decorate(other, '2026-12-01', {'sticker': 'heart'});
      decorate(other, '2026-12-02', {'sticker': 'star', ...tape});
      await other.sync();
      phone.now = _start - 1000;
      decorate(phone, '2026-12-01', tape);
      decorate(phone, '2026-12-02', {
        'sticker': 'cake',
        'tapePattern': 'ribbon',
        'tapeDays': 1,
        'tapeText': null,
      });
      decorate(phone, '2026-12-03', {'sticker': 'gift'});
      final met = await phone.meet();
      expect(met.needsAnswer, isFalse);
      met.settle(met.plain);
      final days = phone.records.valuesOf(DutyCollection.decorDays);
      expect(days['2026-12-01'], {'sticker': 'heart', ...tape});
      expect(days['2026-12-02'], {'sticker': 'star', ...tape});
      expect(days['2026-12-03']!['sticker'], 'gift');
      await phone.sync();
      expect(server.of('decorDays')['2026-12-01'], {
        'sticker': 'heart',
        ...tape,
      });
    });

    test('has the items made on either side', () async {
      void make(_Phone on, String id) => on.records.create(
        DutyCollection.myItems,
        id,
        {'name': id, 'look': 'so', 'image': id, 'madeAt': _start},
      );
      final other = await another(9);
      make(other, 'myAAAAAAAAAA');
      await other.sync();
      make(phone, 'myBBBBBBBBBB');
      final met = await phone.meet();
      expect(met.needsAnswer, isFalse);
      met.settle(met.plain);
      expect(phone.records.valuesOf(DutyCollection.myItems).keys, {
        'myAAAAAAAAAA',
        'myBBBBBBBBBB',
      });
      await phone.sync();
      expect(server.of('myItems'), hasLength(2));
    });

    test('counts down to one day only', () async {
      void count(_Phone on, String date, String? name) => on.records.edit(
        DutyCollection.dDays,
        'main',
        {'date': date, 'name': name, 'image': null},
        initial: const {},
      );
      final other = await another(9);
      count(other, '2026-12-29', null);
      await other.sync();
      phone.now = _start - 1000;
      count(phone, '2027-01-20', '강릉 여행');
      final met = await phone.meet();
      met.settle(met.plain);
      // The name of another day would be wrong on this one.
      expect(phone.value(DutyCollection.dDays, 'main'), {
        'date': '2026-12-29',
        'name': null,
        'image': null,
      });
    });
  });

  test('can be taken back as it was', () async {
    await accountHas({
      '2026-12-02': {'typeId': 'E'},
    });
    phone
      ..day('2026-12-01', {'typeId': 'N'})
      ..records.create(DutyCollection.types, 'abcdefgh', _type);
    final before = phone.records.copy();
    final met = await phone.meet();
    met.settle(DutyMerge.account);
    expect(phone.value(DutyCollection.days, '2026-12-01'), isNull);
    phone.records.replaceWith(before);
    expect(phone.records.owner, isNull);
    expect(phone.records.cursor, isNull);
    expect(phone.records.valuesOf(DutyCollection.days).keys, ['2026-12-01']);
    expect(phone.records.unsentCount, 2);
    expect(met.needsAnswer, isTrue);
  });

  test('stays taken back after the app was closed', () async {
    final storage = MemoryStorage();
    Future<DutyRecords> reopened() async {
      final box = LocalBox.open(storage);
      await box.initStorage;
      return DutyRecords(box);
    }

    await accountHas({
      '2026-12-02': {'typeId': 'E'},
    });
    phone.records = await reopened();
    phone.day('2026-12-01', {'typeId': 'N'});
    await phone.records.save();
    final met = await phone.meet();
    met.settle(DutyMerge.account);
    await phone.records.save();
    final kept = await reopened();
    expect(kept.valuesOf(DutyCollection.days).keys, ['2026-12-02']);
    expect(kept.owner, 'A');
    expect(kept.cursor, isNotNull);
  });
}
