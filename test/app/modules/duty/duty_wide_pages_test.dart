import 'package:duty_it/app/modules/duty/widgets/friends/friends_now.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meeting_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/overlap_weeks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/roster_viewers.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_door.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';

const _landscape = Size(1086, 820);
const _portrait = Size(726, 1180);

void main() {
  Rect of(WidgetTester tester, Type type) => tester.getRect(find.byType(type));

  Finder within(Type type, Finder what) =>
      find.descendant(of: find.byType(type), matching: what);

  group('friends', () {
    testWidgets('stand beside the days they are laid over', (tester) async {
      await FriendSpace.open(names: ['김서연', '박지우', '최유나']);
      await pumpFriends(tester, size: _landscape);
      final now = of(tester, FriendsNow);
      final weeks = of(tester, OverlapWeeks);
      expect(weeks.left, greaterThan(now.right - 24));
      expect(weeks.top, now.top);
      // The weeks have the larger part, for all days in one table.
      expect(weeks.width, greaterThan(now.width * 1.3));
      double topOf(String day) =>
          tester.getTopLeft(within(OverlapWeeks, find.text(day)).first).dy;
      expect(topOf('21'), topOf('9'));
      expect(of(tester, RosterViewers).left, now.left);
      expect(of(tester, WardDoor).left, weeks.left);
      await closeFriends(tester);
    });

    testWidgets('stand above them without room for both', (tester) async {
      await FriendSpace.open(names: ['김서연', '박지우', '최유나']);
      await pumpFriends(tester, size: _portrait);
      final now = of(tester, FriendsNow);
      final weeks = of(tester, OverlapWeeks);
      expect(weeks.left, now.left);
      expect(weeks.top, now.bottom);
      expect(weeks.width, _portrait.width);
      await closeFriends(tester);
    });

    testWidgets('are looked at in even rows', (tester) async {
      await FriendSpace.open(names: ['김서연', '박지우', '최유나']);
      await pumpFriends(tester);
      // The name, not the letter in the face.
      Offset at(String name) =>
          tester.getTopLeft(within(FriendsNow, find.text(name)).last);
      // Four of us: two and two, not three and one.
      expect(at('김서연').dy, at('나').dy);
      expect(at('박지우').dy, greaterThan(at('나').dy));
      expect(at('최유나').dy, at('박지우').dy);
      expect(at('최유나').dx, at('김서연').dx);
      await closeFriends(tester);
    });

    testWidgets('get as many lines as the window is high', (tester) async {
      final names = [for (var i = 10; i < 32; i++) '친구$i'];
      Future<int> lines(Size size) async {
        await tester.pumpWidget(const SizedBox());
        await pumpFriends(tester, size: size);
        await tester.dragUntilVisible(
          find.byType(MeetingDays),
          find.byType(CustomScrollView).first,
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
        final rows = find.text('근무표');
        await tester.ensureVisible(rows);
        await tester.pumpAndSettle();
        await tester.tap(rows);
        await tester.pumpAndSettle();
        return names
            .where(
              (name) =>
                  within(MeetingDays, find.text(name)).evaluate().isNotEmpty,
            )
            .length;
      }

      await FriendSpace.open(names: names);
      expect(await lines(const Size(390, 844)), 11);
      expect(await lines(_landscape), 13);
      // One or two more are not worth a button.
      expect(await lines(_portrait), 22);
      expect(findTextContaining('더 보기'), findsNothing);
      await closeFriends(tester);
    });
  });
}
