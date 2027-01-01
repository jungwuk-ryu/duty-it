import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'duty_space.dart';
import 'fake_friend_server.dart';
import 'fake_wake_phone.dart';
import 'friend_line.dart';

/// The duty space of somebody with friends, at noon of the 8th of December
/// 2026. All of [names] have the 13th off with them.
class FriendSpace {
  FriendSpace._();

  late final DutySpaceFixture duty;
  late final FakeFriendServer server;
  late final FriendLine line;
  late final FakePerson me;
  final people = <String, FakePerson>{};

  /// The numbers I have for them.
  final numbers = <String, int>{};

  static const _mine = 'E O D E E O O D D D E E O O';
  static const _theirs = [
    'D O O D D O D D D E E O O N',
    'N N N O O O E E O O N N O O',
    'N O O D D O O D E E O D D D',
  ];

  /// They are friends from this month on, or [since] another day.
  ///
  /// [before] sets the scene on the server while the phone has not seen it.
  /// The website has [pages] for links, such as `f`. The [wake] phone is there
  /// to ring for my duties.
  static Future<FriendSpace> open({
    List<String> names = const ['김서연', '박지우'],
    Map<String, String> since = const {},
    String ids = _mine,
    String now = '2026-12-08 12:00',
    bool isSignedIn = true,
    bool isSilent = false,
    Set<String> pages = const {},
    FakeWakePhone? wake,
    void Function(FriendSpace space)? before,
  }) async {
    // Whatever became of the test, the next one starts afresh.
    addTearDown(closeDutySpace);
    final space = FriendSpace._();
    space.duty = await DutySpaceFixture.open(
      now: now,
      first: '2026-12-08',
      ids: ids,
      wake: wake,
      friends: (clock) {
        final server = space.server = FakeFriendServer(now: clock);
        space.me = server.add('나');
        for (final (index, name) in names.indexed) {
          final person = space.meet(name)
            ..works('2026-12-08', _theirs[index % _theirs.length]);
          space.numbers[name] = server.connect(
            space.me,
            person,
            since: since[name],
          );
        }
        before?.call(space);
        return space.line = FriendLine(server, me: isSignedIn ? space.me : null)
          ..trouble = isSilent ? 0 : null
          ..pages.addAll(pages);
      },
    );
    return space;
  }

  /// Signs me in, as the login page does before it closes.
  void signIn() => duty.signIn(line, me);

  /// Somebody else on the server, who is no friend yet.
  FakePerson meet(String name) => people[name] = server.add(name);

  /// Has [name] ask the server for something.
  Object? asks(String name, String method, String path, [Object? body]) {
    final (status, answer) = server.answer(
      people[name]!.id,
      method,
      path,
      body: body,
    );
    expect(status, lessThan(300), reason: '$method $path');
    return answer;
  }

  /// The number [name] has for me.
  int numberFor(String name) => server.connect(people[name]!, me);

  FriendService get service => duty.friends;

  Friend friend(String name) => service.book.value.friend(numbers[name]!)!;

  /// What went to the server besides questions, since the last look.
  List<String> takeTold() {
    final told = line.told.toList();
    line.asked.clear();
    return told;
  }
}

/// Shows the tab about friends.
Future<void> pumpFriends(
  WidgetTester tester, {
  Size size = const Size(390, 3000),
  double textScale = 1,
  bool isDark = false,
}) => pumpDutyPage(
  tester,
  const DutyFriendsView(),
  size: size,
  textScale: textScale,
  isDark: isDark,
  routes: [
    GetPage(name: '/friends', page: () => const FriendListView()),
    GetPage(name: '/login', page: () => const Text('로그인 화면')),
  ],
);

/// Puts everything away, and gives snack bars and what can be undone the time
/// to go.
Future<void> closeFriends(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }
  await tester.pumpWidget(const SizedBox());
  closeDutySpace();
}
