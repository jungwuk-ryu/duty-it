import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_pay.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/wake/wake_plan.dart';
import 'package:duty_it/app/core/wake/wake_settings.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/memory_box.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalBox box;
  var now = DateTime.utc(2026, 12, 8, 6);

  DutyStore open() => DutyStore(box: box, now: () => now)..onInit();

  setUp(() async {
    box = LocalBox.open(LocalBox.storageFactory('dutySpace'));
    await box.initStorage;
    now = DateTime.utc(2026, 12, 8, 6);
  });

  final first = dutyDate('2026-12-01');
  final second = dutyDate('2026-12-02');

  test('starts empty, with the duties every ward has', () {
    final store = open();
    expect(store.roster.value.days, isEmpty);
    expect(store.roster.value.usable, hasLength(10));
    expect(store.settings.value.role, isNull);
    expect(store.timing.value.knowsCommute, isFalse);
    expect(store.cardFolded.value, isTrue);
    expect(store.records.hasUnsent, isFalse);
  });

  test('invites nobody whose roster could not be read', () async {
    box = LocalBox.open(MemoryStorage()..isReadable = false);
    await box.initStorage;
    expect(open().hidesInvitation.value, isTrue);
  });

  test('starts without what is no date, and with all the rest', () {
    open()
      ..setDuties({first: 'D'})
      ..edit((records) {
        for (final key in ['2026-02-30', '2026-13-01', 'soon', '']) {
          records
            ..create(DutyCollection.days, key, const {'typeId': 'N'})
            ..create(DutyCollection.wakeDays, key, const {'enabled': false});
        }
        records
          ..create(DutyCollection.wakeDays, '2026-12-01', const {
            'enabled': false,
          })
          ..create(DutyCollection.months, '2026-13', const {
            'wishDeadline': '2026-12-20',
          })
          ..create(DutyCollection.months, '2027-01', const {
            'wishDeadline': 'soon',
          })
          ..create(DutyCollection.months, '2027-02', const {
            'wishDeadline': '2027-01-20',
          });
        return true;
      });
    final store = open();
    expect(store.roster.value.days.keys, [first]);
    expect(store.wakeDays.keys, [first]);
    expect(store.wishDeadlines, {
      dutyDate('2027-02-01'): dutyDate('2027-01-20'),
    });
    // It is only not shown: a later app may know what it is.
    expect(store.records.find(DutyCollection.days, 'soon'), isNotNull);
  });

  test('puts whole days back as they were', () {
    final store = open()
      ..setDuties({first: 'D'})
      ..setOvertime(first, 40);
    final was = store.records.find(DutyCollection.days, '2026-12-01')!.value;
    store
      ..setDuties({first: 'N', second: 'N'})
      ..setOvertime(first, null)
      ..putBackDays({first: was, second: null});
    expect(store.roster.value.dayOf(first).typeId, 'D');
    expect(store.roster.value.dayOf(first).overtimeMinutes, 40);
    expect(store.roster.value.dayOf(second).isEmpty, isTrue);
  });

  test('puts duties in as one change and takes it back', () {
    final store = open()..setDuties({first: 'D', second: 'N'});
    expect(store.roster.value.typeOn(second)!.isNight, isTrue);

    final before = store.setDuties({first: 'E', second: null});
    expect(before, {first: 'D', second: 'N'});
    expect(store.roster.value.typeOn(second), isNull);
    // A day with nothing on it is no day at all.
    expect(store.roster.value.days.keys, [first]);

    store.setDuties(before);
    expect(store.roster.value.typeOn(first)!.id, 'D');
    expect(store.roster.value.typeOn(second)!.id, 'N');
  });

  test('changes nothing where the duty is there already', () {
    final store = open()..setDuties({first: 'D'});
    var edits = 0;
    store.onEdit = () => edits++;
    expect(store.setDuties({first: 'D'}), isEmpty);
    expect(edits, 0);
    expect(store.setDuties({first: 'D', second: 'D'}), {second: null});
    expect(edits, 1);
  });

  test('keeps what was written about a day when its duty changes', () {
    final store = open()
      ..setDuties({first: 'D'})
      ..setOvertime(first, 40)
      ..setMealSkipped(first, true)
      ..setDuties({first: 'E'});
    expect(
      store.roster.value.dayOf(first),
      const DutyDay(typeId: 'E', overtimeMinutes: 40, mealSkipped: true),
    );
    // Only what a person touched is told to the account.
    final record = store.records.find(DutyCollection.days, '2026-12-01')!;
    expect(record.unsent, {'typeId', 'overtimeMinutes', 'mealSkipped'});
  });

  group('the alarms', () {
    test('are kept with the times they go by', () async {
      const timing = DutyTiming(
        commuteMinutes: 25,
        prepareMinutes: 50,
        dayAdjustMinutes: 10,
        nightAdjustMinutes: -20,
      );
      const wake = WakeSettings(eveningOn: true, mission: WakeMission.walk);
      final store = open()
        ..saveTimes(timing)
        ..saveWake(wake);
      await store.records.save();
      final next = open();
      expect(next.timing.value, timing);
      expect(next.wake.value, wake);
      // Neither takes anything from the other.
      next.saveTiming(commuteMinutes: 30, prepareMinutes: 50, earlyMinutes: 0);
      expect(next.wake.value, wake);
      expect(next.timing.value.dayAdjustMinutes, 10);
    });

    test('leave alone what this phone did not set', () {
      final store = open()
        ..saveTiming(commuteMinutes: 40, prepareMinutes: 60, earlyMinutes: 0);
      final record = store.records.find(DutyCollection.alarms, 'main')!;
      expect(record.unsent, {
        'commuteMinutes',
        'prepareMinutes',
        'earlyMinutes',
      });
      Set<String> unsent() =>
          store.records.find(DutyCollection.alarms, 'main')!.unsent;
      final before = unsent();
      store.saveWake(const WakeSettings(nightOn: false));
      expect(unsent().difference(before), {'nightOn'});
      store.saveTimes(store.timing.value.copyWith(nightAdjustMinutes: 10));
      expect(unsent().difference(before), {'nightOn', 'nightAdjustMinutes'});
      // Nothing changed, nothing to tell.
      final revision = store.revision.value;
      store.saveTimes(store.timing.value);
      expect(store.revision.value, revision);
    });

    test('are turned off once for one duty, and not for another', () {
      final store = open()
        ..setDuties({first: 'D', second: 'N'})
        ..setAlarmSkipped(first, WakeKind.wake, true)
        ..setAlarmSkipped(second, WakeKind.afterNight, true);
      expect(store.wakeDays, {
        first: const WakeDay(skipsWake: true),
        second: const WakeDay(skipsAfterNight: true),
      });
      // Anything else written about the day changes nothing.
      store
        ..setOvertime(first, 30)
        ..setDuties({first: 'D'});
      expect(store.wakeDays[first]!.skipsWake, isTrue);
      final before = store.setDuties({first: 'T'});
      expect(store.wakeDays[first], WakeDay.none);
      expect(store.wakeDays[second]!.skipsAfterNight, isTrue);
      // Better one alarm too many than one too few.
      store.setDuties(before);
      expect(store.wakeDays[first], WakeDay.none);
    });

    test('ring again when they are turned on again', () {
      final store = open()
        ..setDuties({first: 'N'})
        ..setAlarmSkipped(first, WakeKind.nap, true)
        ..setAlarmSkipped(first, WakeKind.afterNight, true)
        ..setAlarmSkipped(first, WakeKind.nap, false);
      expect(store.wakeDays[first], const WakeDay(skipsAfterNight: true));
    });
  });

  test('is there again the next time the app opens', () async {
    final store = open()
      ..setDuties({first: 'c1x'})
      ..setCallOuts(first, [(start: 1500, end: 1560), (start: 1100, end: 1200)])
      ..setWishedOff(second, true)
      ..setWishDeadline(dutyDate('2027-01-01'), dutyDate('2026-12-20'))
      ..saveSettings(const DutySpaceSettings(role: DutyRole.nurse))
      ..saveTiming(commuteMinutes: 40, prepareMinutes: 60, earlyMinutes: 10)
      ..saveWage(const DutyWage(monthlyWon: 3000000))
      ..saveMonthlyOffDays(9)
      ..savePayPeriodStart(16)
      ..saveCardFolded(false)
      ..saveNameLines(3)
      ..hideInvitation()
      ..hidePhoneOffer()
      ..savePayslip(first, {'nights': '6', 'leaveDays': '0.5'});
    await store.records.save();

    final next = open();
    expect(next.roster.value.dayOf(first).callOuts, [
      (start: 1100, end: 1200),
      (start: 1500, end: 1560),
    ]);
    expect(next.roster.value.wishes, {second});
    expect(next.wishDeadlines, {
      dutyDate('2027-01-01'): dutyDate('2026-12-20'),
    });
    expect(next.settings.value.role, DutyRole.nurse);
    // 40 minutes is what we suggest, yet it was looked at and kept.
    expect(next.timing.value.commuteMinutes, 40);
    expect(next.timing.value.earlyMinutes, 10);
    expect(next.wage.value.monthlyWon, 3000000);
    expect(next.monthlyOffDays.value, 9);
    expect(next.payPeriodStart.value, 16);
    expect(next.cardFolded.value, isFalse);
    expect(next.nameLines.value, 3);
    expect(next.hidesInvitation.value, isTrue);
    expect(next.hidesPhoneOffer.value, isTrue);
    expect(next.payslipOf(first), {'nights': '6', 'leaveDays': '0.5'});
    expect(next.payslipOf(dutyDate('2026-11-01')), isEmpty);
    next.savePayslip(first, const {});
    expect(open().payslipOf(first), isEmpty);
  });

  test('pay never becomes something to send', () {
    final store = open()
      ..saveWage(const DutyWage(monthlyWon: 3000000))
      ..saveMonthlyOffDays(9)
      ..savePayPeriodStart(16)
      ..savePayslip(first, {'nights': '6'});
    expect(store.records.hasUnsent, isFalse);
  });

  group('duties', () {
    test('of one’s own come after the ones that are there', () {
      final store = open();
      final id = store.newTypeId();
      expect(id, matches(RegExp(r'^[A-Za-z0-9]{8}$')));
      store.saveType(
        DutyType(
          id: id,
          letter: 'M',
          name: '중간 근무',
          kind: DutyKind.day,
          startMinute: 660,
          endMinute: 1140,
        ),
      );
      final usable = store.roster.value.usable;
      expect(usable[1].id, id);
      expect(usable[1].sortOrder, 1);
      final record = store.records.find(DutyCollection.types, id)!;
      expect(record.unsent, containsAll(DutyCollection.types.fields));
    });

    test('changed carry over to the days that have them', () {
      final store = open()..setDuties({first: 'D'});
      final day = DutyType.builtInById['D']!;
      store.saveType(
        DutyType(
          id: day.id,
          letter: day.letter,
          name: day.name,
          kind: day.kind,
          startMinute: 6 * 60 + 45,
          endMinute: day.endMinute,
        ),
      );
      expect(store.roster.value.shiftOn(first)!.start.minute, 45);
      // Both ends of the shift travel together.
      expect(store.records.find(DutyCollection.types, 'D')!.unsent, {
        'startMinute',
        'endMinute',
      });
    });

    test('go with the days that have them, unless everyone has them', () {
      final store = open();
      const mine = DutyType(
        id: 'mine0001',
        letter: 'M',
        name: '중간 근무',
        kind: DutyKind.day,
      );
      store
        ..saveType(mine)
        ..setDuties({first: mine.id})
        ..setOvertime(first, 30)
        ..deleteType(mine.id);
      expect(store.roster.value.types.containsKey(mine.id), isFalse);
      expect(store.roster.value.typeOn(first), isNull);
      // What was written down for the day stays.
      expect(store.roster.value.dayOf(first).overtimeMinutes, 30);
      store
        ..setDuties({first: 'D'})
        ..deleteType('D');
      expect(store.roster.value.typeOn(first)!.name, '데이');
    });
  });

  test('an edit counts as later even with the clock turned back', () {
    final store = open()..setDuties({first: 'D'});
    final before = store.records
        .find(DutyCollection.days, '2026-12-01')!
        .changedAt;
    now = now.subtract(const Duration(hours: 5));
    store.setDuties({first: 'E'});
    expect(
      store.records.find(DutyCollection.days, '2026-12-01')!.changedAt,
      before + 1,
    );
  });

  test('a record this version cannot read stays on the phone', () async {
    await box.write('dutyDays/2026-12-01', 'from a newer app');
    await box.write('somethingNew/1', {'v': {}, 't': 1});
    final store = open();
    expect(store.roster.value.days, isEmpty);
    expect(box.read<String>('dutyDays/2026-12-01'), 'from a newer app');
    expect(box.hasData('somethingNew/1'), isTrue);
  });
}
