import 'dart:async';

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';

import 'duty_rosters.dart';
import 'fake_friend_server.dart';
import 'friend_line.dart';
import 'memory_box.dart';

/// My phone with its line to the server, without a screen: what keeps friends
/// and the ward on it. Its clock stands at noon of the 8th of December 2026.
class FriendPhone {
  FriendPhone({MemoryStorage? storage, String myName = '나'})
    : storage = storage ?? MemoryStorage() {
    server = FakeFriendServer(now: () => now);
    me = server.add(myName);
    line = FriendLine(server, me: me);
  }

  final MemoryStorage storage;
  DateTime now = dutyTime('2026-12-08 12:00');
  late final FakeFriendServer server;
  late final FriendLine line;
  late final FakePerson me;

  final auth = StreamController<String?>.broadcast(sync: true);
  var isOffered = true;
  String? uid = 'A';
  late DutyStore store;
  late FriendService service;

  Future<void> open({DutyRole? role = DutyRole.nurse}) async {
    final duties = LocalBox.open(MemoryStorage());
    await duties.initStorage;
    store = DutyStore(box: duties)..onInit();
    if (role != null) store.saveSettings(DutySpaceSettings(role: role));
    service = FriendService(
      store: store,
      api: FriendApi(line),
      isOffered: () => isOffered,
      currentUid: () => uid,
      authChanges: auth.stream,
      now: () => now.subtract(const Duration(hours: 9)),
      box: LocalBox.open(storage),
    )..onInit();
    await settle();
  }

  void signIn(String? uid) {
    this.uid = uid;
    auth.add(uid);
  }
}

/// Lets all that is under way come to its end. The test's clock stands still.
Future<void> settle() async {
  for (var i = 0; i < 50; i++) {
    await null;
  }
}
