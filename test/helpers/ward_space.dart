import 'dart:math';

import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'duty_space.dart';
import 'fake_friend_server.dart';
import 'fake_ward_server.dart';
import 'friend_line.dart';

/// The duty space of 김하린, who works with eleven others on a ward, at noon of
/// the 8th of December 2026.
class WardSpace {
  WardSpace._();

  late final DutySpaceFixture duty;
  late final FakeFriendServer server;
  late final FriendLine line;
  late final FakeWard ward;
  late final FakePerson me;
  final people = <String, FakePerson>{};

  static const myName = '김하린';

  /// December of everybody, mine first.
  static const rows = {
    myName: 'D D E E O O N N O O D D O O E E E O O N N N O O D D E E O O D',
    '강예린': 'D D D O O E E E O O N N O O D D D O O E E O O N N N O O D D D',
    '박지수': 'E E O O D D D O O E E E O O N N O O D D O O D D E E O O N N O',
    '임은아': 'O O N N N O O D D E E O O D D E E O O N N O O D D O O E E E O',
    '최서진': 'N N O O D D E E O O D D E E O O N N O O D D E E O O D D O O N',
    '윤채원': 'O D D E E O O N N O O D D O O D D E E O O N N O O D D E E O O',
    '오지안': 'E O O D D E E O O N N O O D D E E O O D D E E O O N N O O D D',
    '한소희': 'D E E O O N N O O D D E E O O N N O O D D O O E E O O D D E E',
    '정예린': 'O O D D E E O O D D E E N N O O D D E E O O D D O O N N O O V',
    '이하은': 'N O O D D O O E E O O N N O O D D E E O O D D E E O O N N O O',
    '배나은': 'D D O O E E N N O O D D E E O O D D O O E E N N O O D D E E O',
    '신유진': 'E E N N O O D D E E O O D D O O E E N N O O D D O O E E O O D',
  };

  FakeWardServer get wards => server.wards!;
  WardKeeper get keeper => duty.friends.ward;
  FriendService get service => duty.friends;

  /// 강예린 looks after the ward, or I do where it [isMine]. The first
  /// [inside] of them came in, me among them if I am [isIn], and the first
  /// [friends] of the others are my friends. 박지수 put their December in
  /// unless there is no roster. My own calendar has [ids].
  ///
  /// [before] sets the scene on the server while the phone has not seen it.
  static Future<WardSpace> open({
    String now = '2026-12-08 12:00',
    bool isMine = false,
    bool isIn = true,
    int inside = 10,
    int friends = 0,
    bool hasRoster = true,
    String? ids,
    bool isSignedIn = true,
    Set<String> pages = const {},
    void Function(WardSpace space)? before,
  }) async {
    addTearDown(closeDutySpace);
    final space = WardSpace._();
    space.duty = await DutySpaceFixture.open(
      now: now,
      ids: ids ?? rows[myName]!,
      friends: (clock) {
        final server = space.server = FakeFriendServer(now: clock);
        final me = space.me = server.add(myName);
        final others = rows.keys.skip(1).toList();
        for (final name in others) {
          space.people[name] = server.add(name);
        }
        final yerin = space.people['강예린']!;
        final ward = space.ward = space.wards.open(isMine ? me : yerin);
        if (isMine && inside > 1) space.wards.enter(ward, yerin);
        if (!isMine && isIn) space.wards.enter(ward, me);
        for (final name in others.skip(1).take(max(0, inside - 2))) {
          space.wards.enter(ward, space.people[name]!);
        }
        if (hasRoster) {
          space.wards.upload(ward, space.people['박지수']!, '2026-12', rows);
        }
        for (final name in others.take(friends)) {
          server.connect(me, space.people[name]!);
        }
        before?.call(space);
        return space.line = FriendLine(server, me: isSignedIn ? me : null)
          ..pages.addAll(pages);
      },
    );
    return space;
  }

  /// Signs me in, as the login page does before it closes.
  void signIn() => duty.signIn(line, me);

  /// The number [name] has in the ward.
  int numberOf(String name) =>
      ward.memberOf(name == myName ? me.id : people[name]!.id)!.id;

  /// What went to the server besides questions, since the last look.
  List<String> takeTold() {
    final told = line.told.toList();
    line.asked.clear();
    return told;
  }
}

/// Shows the ward in the tab about friends.
Future<void> pumpWard(
  WidgetTester tester,
  WardSpace space, {
  Size size = const Size(390, 3000),
  double textScale = 1,
  bool isDark = false,
  bool opensWard = true,
  List<GetPage<dynamic>> routes = const [],
}) {
  if (opensWard) space.duty.space.friends.open(FriendScope.ward);
  return pumpDutyPage(
    tester,
    const DutyFriendsView(),
    size: size,
    textScale: textScale,
    isDark: isDark,
    routes: [
      GetPage(name: '/friends', page: () => const FriendListView()),
      GetPage(name: '/login', page: () => const Text('로그인 화면')),
      ...routes,
    ],
  );
}
