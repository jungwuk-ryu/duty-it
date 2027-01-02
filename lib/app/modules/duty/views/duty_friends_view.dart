import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/gathering.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/card_columns.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/first_friend.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_now.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/gathering_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meeting_days.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetups_section.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/new_group_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/overlap_weeks.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/roster_viewers.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/wake_promises.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_chip.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_create_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_door.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_join_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_page.dart';
import 'package:duty_it/app/modules/home/widgets/home_app_bar.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/wards.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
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
    unawaited(WakeHelp.current?.refreshIfOld());
  }

  @override
  void dispose() {
    if (_space.scrollToTop == _scrollToTop) _space.scrollToTop = null;
    // Who went on elsewhere is not brought there when they come back.
    _space.friends.isWardMonthDue = false;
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
      final book = isSignedIn ? _service.book.value : null;
      final hasPeople =
          book != null &&
          (book.friends.isNotEmpty || _service.wards.all.isNotEmpty);
      return RefreshIndicator(
        // The spinner comes in below the app bar, not behind it.
        edgeOffset: DuitTopAppBarSliver.extentOf(context),
        notificationPredicate: (notification) =>
            isSignedIn && defaultScrollNotificationPredicate(notification),
        onRefresh: () =>
            Future.wait([_service.refresh(), ?WakeHelp.current?.refresh()]),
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
                // Rosters fill whatever room there is.
                maxWidth: hasPeople ? 1280 : 640,
                avoidFold:
                    !hasPeople || CardColumns.besideFold(context) == null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 4),
                    _Head(book: book),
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
    title: '친구와 같이 쉬는 날 찾기',
    note: '근무를 주고받으려면 계정이 필요해요. 내 근무표는 그대로예요.',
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
    final invitations = book.meetups.unanswered;
    final wards = _service.wards;
    // The one that is looked at, or would be.
    final ward = _service.ward.ward;
    final wakes = WakeHelp.current?.waitingAt(now.seoulInstant) ?? const [];
    final isWaited =
        wakes.isNotEmpty ||
        requests.isNotEmpty ||
        invitations.isNotEmpty ||
        wards.all.any((it) => it.ward?.requests.isNotEmpty ?? false);
    final look = _space.friends;
    final scope =
        (look.scope.value ??
                (book.friends.isEmpty && ward != null
                    ? FriendScope.ward
                    : FriendScope.everyone))
            .within(book, hasWard: ward != null);
    final friends = scope.friendsIn(book);
    return [
      if (scope.isWard) ...[
        if (wards.isBehind.value) _Behind('병동 근무표는', at: wards.at, now: now),
      ] else if (_service.isBehind.value)
        _Behind('친구 근무는', at: book.at, now: now),
      if (isWaited)
        WaitingForMe(
          now: now,
          wards: wards.all,
          wakes: wakes,
          requests: requests,
          invitations: invitations,
          together: together,
        ),
      if (isWaited) const SizedBox(height: 10),
      if (book.friends.isNotEmpty || book.groups.isNotEmpty || ward != null)
        AdaptiveContent(
          maxWidth: double.infinity,
          // From where everything else starts, also where all of it fits.
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            heightFactor: 1,
            child: _Scopes(
              book: book,
              wards: wards,
              scope: scope,
              onPick: look.open,
            ),
          ),
        ),
      if (ward != null && scope.isWard)
        // What belongs to one ward does not stay for the next.
        WardPage(key: ValueKey(ward.me.id), ward: ward, now: now, look: look)
      else if (book.friends.isEmpty) ...[
        AdaptiveContent(
          maxWidth: 640,
          avoidFold: false,
          child: FirstFriend(
            together: together,
            title: isWaited ? '친구와 같이 쉬는 날' : '첫 친구를 불러 볼까요?',
            note: '근무와 쉬는 날만 공개. 개인 일정은 비공개',
            action: '친구 추가',
            onAction: () => unawaited(AddFriendSheet.show(context)),
          ),
        ),
        if (book.requests.sent case final sent when sent.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: RecordNote('${sent.length}명의 답 기다리는 중', top: 12),
          ),
      ] else if (scope.groupId case final id?)
        _GroupHead(book.group(id)!, count: friends.length),
      CardColumns(
        // The two weeks of everybody take the wider one.
        leftShare: .4,
        children: [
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
          WakePromises(now: now),
          if (wards.isKnown && (scope.isEveryone || scope.isWard))
            if (wards.applications.value case final all when all.isNotEmpty)
              for (final it in all) WardDoor(it, key: ValueKey(it.id))
            else if (ward == null)
              const WardDoor(null),
        ],
      ),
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

/// Everyone, the favorites, one of my wards, or one of the groups.
class _Scopes extends StatelessWidget {
  const _Scopes({
    required this.book,
    required this.wards,
    required this.scope,
    required this.onPick,
  });

  final FriendBook book;
  final Wards wards;
  final FriendScope scope;
  final ValueChanged<FriendScope> onPick;

  /// With fewer the favorites are the first of the list anyway.
  static const _many = 12;

  Future<void> _add(BuildContext context) async {
    final kind = wards.hasRoom
        ? await NewGroupSheet.show(context)
        : NewGroup.friends;
    if (!context.mounted) return;
    switch (kind) {
      case NewGroup.ward:
        await WardCreateSheet.show(context);
      case NewGroup.code:
        await WardJoinSheet.show(context);
      case NewGroup.friends when book.friends.isEmpty:
        await AddFriendSheet.show(context, way: AddFriendWay.gather);
      case NewGroup.friends:
        final id = await GroupSheet.show(context);
        if (id != null) onPick(FriendScope.group(id));
      case null:
        break;
    }
  }

  /// With its hospital where another of [wards] is called the same.
  static String _nameOf(Ward ward, List<Ward> wards) =>
      wards.where((it) => it.name == ward.name).length > 1
      ? '${ward.hospital} ${ward.name}'
      : ward.name;

  @override
  Widget build(BuildContext context) {
    final favorites = FriendScope.favorites.friendsIn(book).length;
    final wards = [for (final it in this.wards.all) ?it.ward];
    final looksAt = this.wards.current.id;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        spacing: 6,
        children: [
          for (final (choice, name, count, me) in [
            if (book.friends.isEmpty)
              (FriendScope.everyone, '친구', null, null)
            else
              (FriendScope.everyone, '전체', book.friends.length, null),
            if (book.friends.length > _many && favorites > 0)
              (FriendScope.favorites, '즐겨찾기', favorites, null),
            for (final ward in wards)
              (
                FriendScope.ward,
                _nameOf(ward, wards),
                ward.members.length,
                ward.me.id,
              ),
            for (final group in book.groups)
              (
                FriendScope.group(group.id),
                group.name,
                FriendScope.group(group.id).friendsIn(book).length,
                null,
              ),
          ])
            CategoryTag(
              compact: true,
              name: [name, ?count].join(' '),
              leading: choice.isWard ? const Icon(WardHead.icon) : null,
              isSelected: choice == scope && (me == null || me == looksAt),
              onTap: () {
                if (me != null) this.wards.pick(me);
                onPick(choice);
              },
            ),
          if (book.friends.isNotEmpty || this.wards.hasRoom)
            CategoryTag(
              compact: true,
              name: '그룹',
              leading: const Icon(Icons.add_rounded),
              isSelected: false,
              onTap: () => unawaited(_add(context)),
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
        RecordNote(count == 0 ? '아직 아무도 없음' : '$count명 · 나만 보는 그룹', top: 0),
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
            if (group.hasFirstDays)
              DutyCardButton(
                icon: Icons.event_outlined,
                label: '시작일',
                onTap: () => unawaited(GatheringSheet.show(context, group.id)),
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
  const _Behind(this.what, {required this.at, required this.now});

  /// `친구 근무는`.
  final String what;
  final DateTime? at;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final time = at?.toUtc().seoulWallTime;
    if (time == null) return const SizedBox.shrink();
    final isToday = AppUtils.isSameDay(time, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: context.colors.icon),
          const SizedBox(width: 6),
          Expanded(
            child: RecordNote(
              '$what ${isToday ? '' : '${DutyWords.date(time)} '}${DutyWords.clockOf(time)}까지 받은 것',
              top: 0,
            ),
          ),
        ],
      ),
    );
  }
}
