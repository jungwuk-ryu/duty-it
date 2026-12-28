import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/first_friend.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_now.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meeting_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetups_section.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/overlap_weeks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/roster_viewers.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Friends: how their day stands, when all of us have time, and what they see
/// of me.
class DutyFriendsView extends StatefulWidget {
  const DutyFriendsView({super.key});

  @override
  State<DutyFriendsView> createState() => _DutyFriendsViewState();
}

class _DutyFriendsViewState extends State<DutyFriendsView> {
  final _space = Get.find<DutySpaceController>();
  final _store = Get.find<DutyStore>();
  final _service = Get.find<FriendService>();
  final _scroll = ScrollController();

  /// So many rosters can be laid over mine. More are counted instead.
  static const _few = 6;

  @override
  void initState() {
    super.initState();
    _space.scrollToTop = _scrollToTop;
    unawaited(_service.refreshIfOld());
  }

  @override
  void dispose() {
    if (_space.scrollToTop == _scrollToTop) _space.scrollToTop = null;
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (!_scroll.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final isSignedIn = _service.isSignedIn.value;
      return RefreshIndicator(
        // The spinner comes in below the app bar, not behind it.
        edgeOffset: DuitTopAppBarSliver.extentOf(context),
        notificationPredicate: (notification) =>
            isSignedIn && defaultScrollNotificationPredicate(notification),
        onRefresh: _service.refresh,
        child: CustomScrollView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            DuitTopAppBarSliver(
              child: HomeAppBar(
                section: '근무',
                middle: DutySyncChip.of(context),
              ),
            ),
            SliverToBoxAdapter(
              child: AdaptiveContent(
                maxWidth: 640,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 4),
                    _Head(book: isSignedIn ? _service.book.value : null),
                    ...isSignedIn ? _friends(now) : [_signedOut(now)],
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + 24,
              ),
            ),
          ],
        ),
      );
    }),
  );

  /// Why friends need an account, before anybody is asked for one.
  Widget _signedOut(DateTime now) => FirstFriend(
    together: Together(
      now: now,
      roster: _store.roster.value,
      rosters: const {},
    ),
    title: '친구와 같이 쉬는 날을 찾아보세요',
    note:
        '서로의 근무를 주고받고 누구에게 보일지는 계정으로 정해요. '
        '내 근무표는 로그인해도 그대로예요.',
    action: '로그인하기',
    onAction: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
  );

  List<Widget> _friends(DateTime now) {
    final book = _service.book.value;
    if (book.at == null) {
      return [
        if (_service.isBehind.value)
          EmptyStateMessage(
            icon: Icons.cloud_off_rounded,
            title: '친구를 불러오지 못했어요',
            message: '연결을 확인하고 다시 시도해 주세요.',
            actionLabel: '다시 시도',
            onAction: () => unawaited(_service.refresh()),
          )
        else
          const Padding(
            padding: EdgeInsets.only(top: 96),
            child: Center(child: CircularProgressIndicator.adaptive()),
          ),
      ];
    }

    final together = Together(
      now: now,
      roster: _store.roster.value,
      rosters: book.rosters,
    );
    final requests = book.requests.received;
    final invitations = [
      for (final invitation in book.meetups.invited)
        if (invitation.comes == null && !invitation.isSettled) invitation,
    ];
    final isWaited = requests.isNotEmpty || invitations.isNotEmpty;
    final look = _space.friends;
    final scope = look.scope.value.within(book);
    final friends = scope.friendsIn(book);
    return [
      if (_service.isBehind.value) _Behind(at: book.at!, now: now),
      if (isWaited)
        WaitingForMe(
          requests: requests,
          invitations: invitations,
          together: together,
        ),
      if (isWaited) const SizedBox(height: 10),
      if (book.friends.isEmpty) ...[
        FirstFriend(
          together: together,
          title: isWaited ? '친구가 되면 같이 쉬는 날이 보여요' : '첫 친구를 불러 볼까요?',
          note: '서로 근무와 쉬는 날만 보이고, 개인 일정은 보이지 않아요.',
          action: '친구 추가',
          onAction: () => unawaited(AddFriendSheet.show(context)),
        ),
        if (book.requests.sent case final sent when sent.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: RecordNote('${sent.length}명의 답을 기다리고 있어요.', top: 12),
          ),
      ] else ...[
        if (book.friends.length > 1 || book.groups.isNotEmpty)
          _Scopes(book: book, scope: scope, onPick: look.open),
        if (scope.groupId case final id?)
          _GroupHead(book.group(id)!, count: friends.length),
        if (friends.isNotEmpty) ...[
          FriendsNow(
            now: now,
            me: PersonNow.at(now, together.mine),
            friends: [
              for (final friend in friends)
                (
                  friend,
                  PersonNow.at(
                    now,
                    together.rosterOf(friend.id),
                    status: friend.status,
                  ),
                ),
            ],
          ),
          if (scope.isEveryone && MeetupsSection.hasAny(book.meetups))
            MeetupsSection(meetups: book.meetups, today: together.today),
          if (friends.length <= _few)
            OverlapWeeks(
              together: together,
              friends: friends,
              leftOut: look.leftOut.toSet(),
              onToggle: (id) => look.leftOut.contains(id)
                  ? look.leftOut.remove(id)
                  : look.leftOut.add(id),
              meetups: book.meetups,
            )
          else
            MeetingDays(
              together: together,
              friends: friends,
              look: look,
              meetups: book.meetups,
            ),
          RosterViewers(book: book, scope: scope),
        ],
      ],
    ];
  }
}

/// What the page is about, with looking somebody up and adding more. [book] is
/// null while nobody is signed in.
class _Head extends StatelessWidget {
  const _Head({required this.book});

  final FriendBook? book;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final book = this.book;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 14, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  '함께',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.8,
                  ),
                ),
              ),
            ),
            if (book != null && book.friends.isNotEmpty)
              IconButton(
                tooltip: '친구 ${book.friends.length}명 모두 보기',
                onPressed: () => unawaited(FriendListView.open()),
                icon: Icon(Icons.search_rounded, color: colors.text),
              ),
            if (book?.at != null)
              TextButton.icon(
                onPressed: () => unawaited(AddFriendSheet.show(context)),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                label: const Text('친구 추가'),
                style: TextButton.styleFrom(
                  shape: const StadiumBorder(),
                  backgroundColor: colors.mutedSurface,
                  foregroundColor: colors.text,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Everyone, the favorites, or one of the groups.
class _Scopes extends StatelessWidget {
  const _Scopes({
    required this.book,
    required this.scope,
    required this.onPick,
  });

  final FriendBook book;
  final FriendScope scope;
  final ValueChanged<FriendScope> onPick;

  /// With fewer the favorites are the first of the list anyway.
  static const _many = 12;

  @override
  Widget build(BuildContext context) {
    final favorites = FriendScope.favorites.friendsIn(book).length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 6,
        children: [
          for (final (choice, name, count) in [
            (FriendScope.everyone, '전체', book.friends.length),
            if (book.friends.length > _many && favorites > 0)
              (FriendScope.favorites, '즐겨찾기', favorites),
            for (final group in book.groups)
              (
                FriendScope.group(group.id),
                group.name,
                FriendScope.group(group.id).friendsIn(book).length,
              ),
          ])
            CategoryTag(
              compact: true,
              name: '$name $count',
              isSelected: choice == scope,
              onTap: () => onPick(choice),
            ),
          CategoryTag(
            compact: true,
            name: '그룹',
            leading: const Icon(Icons.add_rounded),
            isSelected: false,
            onTap: () async {
              final id = await GroupSheet.show(context);
              if (id != null) onPick(FriendScope.group(id));
            },
          ),
        ],
      ),
    );
  }
}

class _GroupHead extends StatelessWidget {
  const _GroupHead(this.group, {required this.count});

  final FriendGroup group;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RecordNote(
          count == 0 ? '아직 아무도 없어요. 친구를 넣어 보세요.' : '$count명 · 그룹 이름은 나만 봐요',
          top: 0,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            DutyCardButton(
              icon: Icons.edit_outlined,
              label: '그룹 고치기',
              onTap: () => unawaited(GroupSheet.show(context, group: group)),
            ),
            if (group.isGathering)
              DutyCardButton(
                icon: Icons.group_add_outlined,
                label: '더 부르기',
                onTap: () =>
                    unawaited(FriendRoomSheet.show(context, group: group)),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Until when what is shown was so, while the server cannot be asked.
class _Behind extends StatelessWidget {
  const _Behind({required this.at, required this.now});

  final DateTime at;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final time = at.toUtc().seoulWallTime;
    final isToday = AppUtils.isSameDay(time, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: context.colors.icon),
          const SizedBox(width: 6),
          Expanded(
            child: RecordNote(
              '친구 근무는 ${isToday ? '' : '${DutyWords.date(time)} '}'
              '${DutyWords.clockOf(time)}까지 받은 거예요',
              top: 0,
            ),
          ),
        ],
      ),
    );
  }
}
