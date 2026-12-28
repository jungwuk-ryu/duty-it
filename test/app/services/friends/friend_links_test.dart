import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:duty_it/app/services/friends/friend_links.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/friend_line.dart';
import '../../../helpers/memory_box.dart';

void main() {
  late DateTime now;
  late MemoryStorage storage;
  late FriendLine line;
  late FriendLinks links;

  Future<FriendLinks> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    return FriendLinks(
      api: FriendApi(line),
      box: box,
      now: () => now.subtract(const Duration(hours: 9)),
      isThere: line.isOnWeb,
    )..recall();
  }

  setUp(() async {
    now = dutyTime('2026-12-08 12:00');
    storage = MemoryStorage();
    final server = FakeFriendServer(now: () => now);
    line = FriendLine(server, me: server.add('나'));
    links = await open();
  });

  String code() => links.code.value!.url;

  group('while the website has no page for them', () {
    test('no code is shown, and what was made is closed again', () async {
      await links.renewCode();
      expect(links.code.value, isNull);
      expect(links.isOpen.value, isFalse);
      expect(line.told, [
        'POST /v1/friend-links {"kind":"QR"}',
        startsWith('DELETE /v1/friend-links/'),
      ]);
    });

    test('no link is handed out', () async {
      final result = await links.create(FriendLinkKind.one);
      expect(result, isA<RequestFail>());
      expect(line.told.last, startsWith('DELETE'));
    });

    test('nobody can look at my roster over the web', () async {
      final result = await links.openDuty(hidesPast: true, showsSleep: false);
      expect(result, isA<RequestFail>());
      expect(line.told.last, 'DELETE /v1/duty-link');
      expect(links.duty.value?.url, isNull);
      // Nor is there a reason to ask how it stands.
      line.asked.clear();
      await links.loadDuty();
      expect(line.asked, isEmpty);
    });
  });

  group('once it has', () {
    setUp(() => line.pages.addAll(['f', 'o', 'd']));

    test('it is not asked again, not even after a restart', () async {
      expect(await links.leads('https://www.dutyit.net/f/abc'), isTrue);
      line.pages.clear();
      expect(await links.leads('https://www.dutyit.net/f/other'), isTrue);
      expect(await links.leads('https://www.dutyit.net/o/other'), isFalse);
      links = await open();
      expect(links.isOpen.value, isTrue);
      expect(await links.leads('https://www.dutyit.net/f/another'), isTrue);
    });

    test('a page for one kind says nothing about the others', () async {
      await links.leads('https://www.dutyit.net/d/abc');
      expect(links.isOpen.value, isFalse);
    });

    test('a code is changed before it stops making friends at once', () async {
      await links.renewCode();
      final first = code();
      now = now.add(const Duration(minutes: 4));
      await links.renewCode();
      expect(code(), first);
      expect(line.told, hasLength(1));

      now = now.add(const Duration(minutes: 1));
      await links.renewCode();
      expect(code(), isNot(first));
    });

    test('a code stays through a silence, until it is over', () async {
      await links.renewCode();
      final first = code();
      line.trouble = 0;
      now = now.add(const Duration(minutes: 9));
      await links.renewCode();
      expect(code(), first);
      now = now.add(const Duration(minutes: 1));
      await links.renewCode();
      expect(links.code.value, isNull);
    });

    test('looks at the same moment make one code', () async {
      await Future.wait([links.renewCode(), links.renewCode()]);
      expect(line.told, hasLength(1));
    });

    test('a code made for the last account is not shown', () async {
      final making = links.renewCode();
      links.forget();
      await making;
      expect(links.code.value, isNull);
    });

    test('my roster is there until I close it', () async {
      await links.openDuty(hidesPast: true, showsSleep: true);
      final address = links.duty.value!.url;
      expect(address, isNotNull);
      await links.openDuty(hidesPast: false, showsSleep: true);
      expect(links.duty.value!.url, address);
      expect(links.duty.value!.hidesPast, isFalse);

      await links.closeDuty();
      expect(links.duty.value!.url, isNull);
      // How it was comes back with a new address.
      expect(links.duty.value!.hidesPast, isFalse);
      await links.openDuty(hidesPast: false, showsSleep: true);
      expect(links.duty.value!.url, isNot(address));
    });

    test('a link to it from before is found again', () async {
      await links.leads('https://www.dutyit.net/f/abc');
      line.server.answer(
        line.me!.id,
        'PUT',
        '/v1/duty-link',
        body: {'hidesPast': false, 'showsSleep': false},
      );
      await links.loadDuty();
      expect(links.duty.value!.url, isNotNull);
      expect(links.duty.value!.showsSleep, isFalse);
    });
  });
}
