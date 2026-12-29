import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/fake_wake_server.dart';
import '../../../helpers/friend_phone.dart';

/// My phone, and what its server knows of waking each other.
class _Phone extends FriendPhone {
  late final waking = FakeWakeServer(server);
  late WakeHelp help;

  Future<void> start({DutyRole? role = DutyRole.nurse}) async {
    server.wake = waking;
    await open(role: role);
    await restart();
  }

  /// The app opened once more, with what is in the phone.
  Future<void> restart() async {
    line.asked.clear();
    help = WakeHelp(
      store: store,
      api: WakeApi(line),
      isOffered: () => isOffered,
      currentUid: () => uid,
      authChanges: auth.stream,
      now: () => now.subtract(const Duration(hours: 9)),
    )..onInit();
    addTearDown(help.onClose);
    await settle();
  }

  /// What the server was asked about it.
  Iterable<String> get asked =>
      line.asked.where((line) => line.contains('/wake/'));

  FakePerson friend(String name) {
    final person = server.add(name);
    server.connect(me, person);
    return person;
  }

  WakePerson known(FakePerson person) =>
      WakePerson(friendId: server.friendIdOf(me.id, person.id));

  Future<void> refresh() => help.refresh();

  List<String> get names => [
    for (final request in help.requests.value) request.name,
  ];
}

void main() {
  late _Phone phone;
  setUp(() => phone = _Phone());

  group('asking', () {
    test('somebody counts once they said yes', () async {
      final sora = phone.friend('소라');
      await phone.start();
      expect(phone.help.isOffered.value, true);
      expect(phone.help.helper.value, null);

      expect(await phone.help.ask(phone.known(sora)), null);
      expect(phone.waking.told, ['ASK ${sora.id}']);
      final helper = phone.help.helper.value!;
      expect((helper.name, helper.state), ('소라', WakeHelperState.waiting));

      phone.waking.ask(phone.me, sora, isAccepted: true);
      await phone.refresh();
      expect(phone.help.helper.value!.state, WakeHelperState.accepted);
      phone.waking.unreachable.add(sora.id);
      await phone.refresh();
      expect(phone.help.helper.value!.state, WakeHelperState.unreachable);
    });

    test('there is one at a time, or none', () async {
      final (sora, mina) = (phone.friend('소라'), phone.friend('미나'));
      await phone.start();
      await phone.help.ask(phone.known(sora));
      await phone.help.ask(phone.known(mina));
      expect(phone.help.helper.value!.name, '미나');
      expect(await phone.help.drop(), null);
      expect(phone.help.helper.value, null);
      await phone.refresh();
      expect(phone.help.helper.value, null);
    });

    test('tells why it does not work, and keeps who was asked', () async {
      final (sora, mina) = (phone.friend('소라'), phone.friend('미나'));
      await phone.start();
      await phone.help.ask(phone.known(sora));

      expect(
        await phone.help.ask(const WakePerson(friendId: 999)),
        HelpFailure.gone,
      );
      for (final (status, why) in [
        (409, HelpFailure.blocked),
        (0, HelpFailure.failed),
        (500, HelpFailure.failed),
      ]) {
        phone.line.trouble = status;
        expect(await phone.help.ask(phone.known(mina)), why);
      }
      expect(await phone.help.drop(), HelpFailure.failed);
      expect(phone.help.helper.value!.name, '소라');
    });

    test('is there at the next start, before the server says so', () async {
      final sora = phone.friend('소라');
      await phone.start();
      phone.waking.ask(phone.me, sora, isAccepted: true);
      await phone.refresh();
      final at = phone.help.at.value!;

      phone.line.trouble = 0;
      await phone.restart();
      final helper = phone.help.helper.value!;
      expect((helper.name, helper.state), ('소라', WakeHelperState.accepted));
      expect(helper.person, phone.known(sora));
      expect(phone.help.at.value!.isAtSameMomentAs(at), true);
      expect(phone.help.isBehind.value, true);
    });
  });

  group('being asked', () {
    test('has those first who wait for something', () async {
      final people = [
        for (final name in ['가', '나', '다', '라']) phone.friend(name),
      ];
      await phone.start();
      final [calm, urgent, up, waiting] = people;
      for (final person in [calm, urgent, up]) {
        phone.waking
          ..ask(person, phone.me, isAccepted: true)
          ..rings(person, '2026-12-08', '2026-12-08 11:40');
      }
      phone.waking
        ..ask(waiting, phone.me)
        ..alert(urgent, '2026-12-08:WAKE')
        ..alert(up, '2026-12-08:WAKE');
      phone.waking.phones[up.id]!.alarms.values.single.awakeAt =
          FakeWakeServer.instantOf('2026-12-08 11:55');
      await phone.refresh();
      expect(phone.names, ['나', '라', '다', '가']);

      final now = phone.now.subtract(const Duration(hours: 9));
      final [first, second, third, last] = phone.help.requests.value;
      expect(first.isUrgentAt(now), true);
      expect(first.alertedAt, now);
      expect((second.isAccepted, second.isUrgentAt(now)), (false, false));
      expect(third.awakeAt, now.subtract(const Duration(minutes: 5)));
      expect(third.isUrgentAt(now), false);
      expect((last.isAccepted, last.alertedAt), (true, null));
      // Three hours later a call wakes nobody for that duty.
      expect(first.isUrgentAt(now.add(const Duration(hours: 3))), false);

      phone.line.trouble = 0;
      await phone.restart();
      expect(phone.names, ['나', '라', '다', '가']);
    });

    test('knows of a missing answer as soon as a push tells', () async {
      final (sora, mina) = (phone.friend('소라'), phone.friend('미나'));
      await phone.start();
      final id = phone.waking.ask(sora, phone.me, isAccepted: true);
      final waiting = phone.waking.ask(mina, phone.me);
      await phone.refresh();
      final now = phone.now.subtract(const Duration(hours: 9));
      final ringsAt = now.subtract(const Duration(minutes: 11));
      Map<String, dynamic> push(int id) => {
        'type': 'wake_no_answer',
        'requestId': '$id',
        'ringsAt': '${ringsAt.millisecondsSinceEpoch}',
        'link': '/wake/requests',
      };

      // There is no line to ask by.
      phone.line.trouble = 0;
      phone.help.hear(push(id));
      expect(phone.names, ['소라', '미나']);
      final told = phone.help.requests.value.first;
      expect(told.alertedAt, now.subtract(const Duration(minutes: 1)));
      expect(told.isUrgentAt(now), true);
      expect(phone.help.waitingAt(now), hasLength(2));
      await settle();
      await phone.restart();
      expect(phone.names, ['소라', '미나']);
      expect(phone.help.requests.value.first.isUrgentAt(now), true);

      // Not of somebody I have not said yes to, and not of a broken one.
      phone.help
        ..hear(push(waiting))
        ..hear({...push(id), 'ringsAt': '-'});
      expect(phone.help.requests.value.last.alertedAt, null);

      // What the server says then counts.
      phone.line.trouble = null;
      phone.help.hear({'type': 'wake_answered', 'link': '/wake/requests'});
      await settle();
      expect(phone.help.requests.value.last.alertedAt, null);
      expect(phone.help.waitingAt(now).single.$1.name, '미나');
    });

    test('takes a yes, and hears of one that was taken back', () async {
      final (sora, mina) = (phone.friend('소라'), phone.friend('미나'));
      await phone.start();
      phone.waking
        ..ask(sora, phone.me)
        ..ask(mina, phone.me);
      await phone.refresh();
      final [ofMina, ofSora] = phone.help.requests.value;

      phone.line.trouble = 0;
      expect(await phone.help.accept(ofSora), HelpFailure.failed);
      expect(phone.help.requests.value.last.isAccepted, false);
      phone.line.trouble = null;
      expect(await phone.help.accept(ofSora), null);
      expect(phone.waking.isAccepted(sora, phone.me), true);
      expect(phone.names, ['미나', '소라']);
      expect(phone.help.requests.value.last.isAccepted, true);

      phone.waking.ask(mina, sora);
      expect(await phone.help.accept(ofMina), HelpFailure.gone);
      expect(phone.names, ['소라']);
    });

    testWidgets('nobody hears of a no that is taken back', (tester) async {
      final sora = phone.friend('소라');
      await phone.start();
      phone.waking.ask(sora, phone.me);
      await phone.refresh();
      final request = phone.help.requests.value.single;

      phone.help.decline(request);
      expect(phone.names, isEmpty);
      // The server still has it.
      await phone.refresh();
      expect(phone.names, isEmpty);
      phone.help.undo.undo();
      expect(phone.names, ['소라']);
      await tester.pump(const Duration(seconds: 10));
      expect(phone.line.told, isEmpty);

      phone.help.decline(request);
      await tester.pump(const Duration(seconds: 7));
      expect(phone.line.told, ['DELETE /v1/wake/requests/${request.id}']);
      await phone.refresh();
      expect(phone.names, isEmpty);
      phone.help.onClose();
    });

    testWidgets('a no that did not get through is back', (tester) async {
      final sora = phone.friend('소라');
      await phone.start();
      phone.waking.ask(sora, phone.me, isAccepted: true);
      await phone.refresh();
      phone.line.trouble = 0;
      phone.help.decline(phone.help.requests.value.single);
      await tester.pump(const Duration(seconds: 7));
      expect(phone.names, ['소라']);

      // Before signing out it goes at once.
      phone.line.trouble = null;
      phone.help.decline(phone.help.requests.value.single);
      await phone.help.finish();
      expect(phone.waking.told, ['END ${sora.id}']);
      expect(phone.names, isEmpty);
      phone.help.onClose();
    });
  });

  group('the number to call', () {
    const contact = WakeContact(name: '소라 언니', number: '010-0000-0000');

    test('is on the phone alone, for as long as it is needed', () async {
      final sora = phone.friend('소라');
      await phone.start();
      final id = phone.waking.ask(sora, phone.me, isAccepted: true);
      await phone.refresh();
      phone.help.saveContact(id, contact);
      expect(phone.help.contacts.value, {id: contact});

      await phone.restart();
      expect(phone.help.contacts.value, {id: contact});
      expect(
        [...phone.line.asked].where((line) => line.contains('010')),
        isEmpty,
      );

      // They asked somebody else.
      phone.waking.ask(sora, phone.friend('미나'));
      await phone.refresh();
      expect(phone.help.contacts.value, isEmpty);
      expect(
        phone.store.box.keys.where((key) => key.contains('wakeContact')),
        isEmpty,
      );
    });

    test('is not for whoever signs in next', () async {
      final sora = phone.friend('소라');
      await phone.start();
      final id = phone.waking.ask(sora, phone.me, isAccepted: true);
      await phone.refresh();
      phone.help.saveContact(id, contact);

      phone.signIn(null);
      await settle();
      expect(phone.help.contacts.value, isEmpty);
      expect(phone.names, isEmpty);
      phone.signIn('A');
      await settle();
      expect(phone.help.contacts.value, {id: contact});
      expect(phone.names, ['소라']);

      phone.line.trouble = 0;
      phone.signIn('B');
      await settle();
      expect(phone.help.contacts.value, isEmpty);
      expect(phone.names, isEmpty);
      phone.signIn('A');
      await settle();
      expect(phone.help.contacts.value, isEmpty);
    });

    test('goes with the account', () async {
      final sora = phone.friend('소라');
      await phone.start();
      final id = phone.waking.ask(sora, phone.me, isAccepted: true);
      await phone.refresh();
      phone.help
        ..saveContact(id, contact)
        ..forgetAccount();
      expect(
        phone.store.box.keys.where((key) => key.startsWith('local/wake')),
        isEmpty,
      );
    });
  });

  group('the server', () {
    test('is not asked where it knows nothing of it', () async {
      await phone.start();
      phone.server.wake = null;
      await phone.refresh();
      expect(phone.help.isOffered.value, false);

      // Nothing shows at the next start until it has come to it.
      phone.line.holdsBack = Completer();
      await phone.restart();
      expect(phone.help.isOffered.value, false);
      phone.server.wake = phone.waking;
      phone.line.holdsBack!.complete();
      await settle();
      expect(phone.help.isOffered.value, true);
      expect(phone.help.at.value, isNotNull);
    });

    test('is asked by those who may have somebody there', () async {
      await phone.start(role: DutyRole.student);
      expect(phone.line.asked, isEmpty);
      phone.isOffered = false;
      phone.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      await phone.restart();
      expect(phone.line.asked, isEmpty);
      expect(phone.help.isOffered.value, false);

      phone
        ..isOffered = true
        ..uid = null;
      await phone.restart();
      expect(phone.line.asked, isEmpty);
      expect(phone.help.isOffered.value, true);
      expect(phone.help.isSignedIn.value, false);

      phone.uid = 'A';
      await phone.restart();
      expect(phone.line.asked, [
        'GET /v1/wake/helper',
        'GET /v1/wake/requests',
      ]);
    });

    test('is not believed about what has changed since', () async {
      final sora = phone.friend('소라');
      await phone.start();
      phone.line
        ..holdsBack = Completer()
        ..troubledAt = 'PUT';
      final asking = phone.help.refresh();
      await settle();
      // The choice is made while the answer from before is on its way.
      final before = phone.line.holdsBack!;
      phone.line.holdsBack = null;
      await phone.help.ask(phone.known(sora));
      before.complete();
      await asking;
      expect(phone.help.helper.value?.name, '소라');
      expect(
        phone.line.asked.where((line) => line == 'GET /v1/wake/helper'),
        hasLength(3),
      );
    });

    testWidgets('is asked again when the app comes back', (tester) async {
      final sora = phone.friend('소라');
      await phone.start();
      Future<void> comeBack() async {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await settle();
      }

      phone.now = dutyTime('2026-12-08 13:00');
      phone.line.asked.clear();
      await comeBack();
      expect(phone.asked, isEmpty);

      phone.waking.ask(sora, phone.me);
      await phone.refresh();
      phone.line.asked.clear();
      await comeBack();
      expect(phone.asked, isEmpty);
      phone.now = dutyTime('2026-12-08 13:05');
      await comeBack();
      expect(phone.asked, hasLength(2));
      phone.help.onClose();
    });
  });
}
