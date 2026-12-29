import 'package:duty_it/app/modules/duty/widgets/friends/friends_now.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meeting_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/overlap_weeks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/roster_viewers.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/roster_table.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_board.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_door.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/friend_space.dart';
import '../../../helpers/shown_text.dart';
import '../../../helpers/ward_space.dart';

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

  group('the ward', () {
    ScrollPosition days(WidgetTester tester) => tester
        .stateList<ScrollableState>(
          within(RosterTable, find.byType(Scrollable)),
        )
        .firstWhere((it) => it.position.axis == Axis.horizontal)
        .position;

    testWidgets('has its whole month in sight, and first', (tester) async {
      final space = await WardSpace.open(friends: 1);
      for (final size in const [_landscape, _portrait]) {
        await tester.pumpWidget(const SizedBox());
        await pumpWard(tester, space, size: size);
        expect(days(tester).maxScrollExtent, 0, reason: '$size');
        final last = within(RosterTable, find.text('31'));
        expect(
          tester.getRect(last).right,
          lessThan(of(tester, RosterTable).right),
        );
        await tester.dragUntilVisible(
          find.byType(WardBoard),
          find.byType(CustomScrollView).first,
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
        expect(
          of(tester, WardBoard).top,
          greaterThan(of(tester, RosterTable).bottom),
        );
      }
      await closeFriends(tester);
    });

    testWidgets('has today first where the month does not fit', (tester) async {
      final space = await WardSpace.open(friends: 1);
      await pumpWard(tester, space);
      expect(days(tester).maxScrollExtent, greaterThan(300));
      expect(
        of(tester, WardBoard).bottom,
        lessThan(of(tester, RosterTable).top),
      );
      await closeFriends(tester);
    });

    testWidgets('is named in one line', (tester) async {
      final space = await WardSpace.open(friends: 1);
      Rect at(String text) => tester.getRect(within(WardHead, findText(text)));
      await pumpWard(tester, space, size: _landscape);
      expect(at('초대').center.dy, greaterThan(at('72병동').top));
      expect(at('초대').center.dy, lessThan(at('가나대학교병원').bottom));
      expect(
        at('10명이 들어왔어요').left,
        greaterThan(of(tester, WardHead).center.dx),
      );
      await tester.pumpWidget(const SizedBox());
      await pumpWard(tester, space);
      expect(at('초대').top, greaterThan(at('가나대학교병원').bottom));
      await closeFriends(tester);
    });

    testWidgets('has the shifts of a day beside each other', (tester) async {
      final space = await WardSpace.open(friends: 1);
      await pumpWard(tester, space, size: const Size(1086, 1600));
      Rect at(String shift) =>
          tester.getRect(within(WardBoard, find.text(shift)));
      expect({
        for (final shift in ['데이', '이브닝', '나이트', '쉬어요']) at(shift).top,
      }, hasLength(1));
      expect(at('이브닝').left, greaterThan(at('데이').right));
      // Whoever works stands under the shift.
      final person = tester.getRect(
        find.byWidgetPredicate((it) => it is WardPill && it.name == '강예린'),
      );
      expect(person.left, lessThan(at('나이트').left));
      expect(person.right, greaterThan(at('이브닝').left));
      expect(person.top, greaterThan(at('이브닝').bottom));
      await closeFriends(tester);
    });
  });
}
