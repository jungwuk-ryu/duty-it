import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/blocked_people_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sharing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/waiting_for_me.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/wake_promises.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/pinned_search_bar.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// All friends, to look one up or to change something for several at once.
class FriendListView extends StatefulWidget {
  const FriendListView({super.key});

  /// Opens it by name, or by how everybody's day stands. With [picks] several
  /// can be picked from the start.
  static Future<void> open({bool byState = false, bool picks = false}) async =>
      Get.toNamed<void>(
        Routes.FRIENDS,
        arguments: (byState: byState, picks: picks),
      );

  @override
  State<FriendListView> createState() => _FriendListViewState();
}

/// A line of the list: a heading, or somebody under it.
typedef _Line = ({String? heading, int count, Friend? friend});

class _FriendListViewState extends State<FriendListView> {
  final _service = Get.find<FriendService>();
  final _search = TextEditingController();
  bool _byState = false;

  /// The friends something is about to be changed for, null while a tap opens
  /// somebody.
  Set<int>? _picked;

  /// Fewer are found at a glance, without letters between them.
  static const _few = 12;

  /// So many are picked as fast one by one.
  static const _fewTaps = 3;

  @override
  void initState() {
    super.initState();
    if (Get.arguments case (:final bool byState, :final bool picks)) {
      _byState = byState;
      if (picks) _picked = {};
    }
    _search.addListener(_changed);
    unawaited(_service.refreshIfOld());
    unawaited(WakeHelp.current?.refreshIfOld());
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Line> _linesOf(
    FriendBook book,
    Map<int, PersonNow> now, {
    required bool isMany,
  }) {
    final found = [
      for (final friend in book.friends)
        if (book.finds(_search.text, friend)) friend,
    ];
    final parts = <String, List<Friend>>{};
    if (_byState) {
      for (final state in PersonState.values) {
        parts[state.label] = [
          for (final friend in found)
            if (now[friend.id]!.state == state) friend,
        ];
      }
    } else if (!isMany) {
      return [
        for (final friend in found) (heading: null, count: 0, friend: friend),
      ];
    } else {
      final isSearching = _search.text.trim().isNotEmpty;
      for (final friend in found) {
        final heading = friend.isFavorite && !isSearching
            ? '즐겨찾기'
            : HangulSearch.headingOf(friend.name);
        (parts[heading] ??= []).add(friend);
      }
    }
    return [
      for (final MapEntry(key: heading, value: friends) in parts.entries)
        if (friends.isNotEmpty) ...[
          (heading: heading, count: friends.length, friend: null),
          for (final friend in friends)
            (heading: null, count: 0, friend: friend),
        ],
    ];
  }

  void _toggle(int id) => setState(
    () => _picked!.contains(id) ? _picked!.remove(id) : _picked!.add(id),
  );

  /// Picks all of [ids] as well, or lets go of them where all are picked.
  void _toggleAll(List<int> ids) => setState(
    () => _picked!.containsAll(ids)
        ? _picked!.removeAll(ids)
        : _picked!.addAll(ids),
  );

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final book = _service.book.value;
      final states = {
        for (final friend in book.friends)
          friend.id: PersonNow.at(
            now,
            book.rosterOf(friend.id),
            status: friend.status,
          ),
      };
      final isWaiting =
          Get.find<DutyStore>().settings.value.role == DutyRole.waiting;
      final isMany = book.friends.length > _few;
      final lines = _linesOf(book, states, isMany: isMany);
      final picked = _picked?.where((id) => book.friend(id) != null).toList();
      final today = AppUtils.calendarDay(now);
      final layout = DuoLayoutData.of(context);
      final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
      final query = _search.text.trim();
      final found = [
        for (final (:friend, heading: _, count: _) in lines) ?friend?.id,
      ];

      Widget row(Friend friend) {
        final roster = book.rosterOf(friend.id);
        final type = roster.typeOn(today);
        final groups = book.groupsOf(friend.id).map((group) => group.name);
        final state = states[friend.id]!;
        return FriendRow(
          key: ValueKey(friend.id),
          face: FriendFace(name: friend.name),
          name: friend.name,
          note: [...groups, state.title].join(' · '),
          trailing: picked != null
              ? null
              : ExcludeSemantics(child: DutyTile(type, size: 34)),
          spoken: type == null ? null : '오늘 ${type.name}',
          isChecked: picked?.contains(friend.id),
          onTap: () => picked != null
              ? _toggle(friend.id)
              : unawaited(FriendSheet.show(context, friend.id)),
        );
      }

      return PopScope(
        canPop: picked == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _picked = null);
        },
        child: DuitDetailScaffold(
          title: Text(
            picked == null
                ? '친구 ${book.friends.length}명'
                : picked.isEmpty
                ? '여러 명 고르기'
                : '${picked.length}명 선택',
          ),
          onBack: () =>
              picked == null ? AppUtils.back() : setState(() => _picked = null),
          actions: picked != null
              ? found.length <= _fewTaps
                    ? null
                    : PickAllButton(
                        isAllPicked: picked.toSet().containsAll(found),
                        onTap: () => _toggleAll(found),
                      )
              : book.friends.length < 2
              ? null
              : IconButton(
                  tooltip: '여러 명 고르기',
                  icon: Icon(
                    Icons.checklist_rounded,
                    color: context.colors.text,
                  ),
                  onPressed: () => setState(() => _picked = {}),
                ),
          bottomNavigationBar: picked == null
              ? null
              : _PickedBar(
                  ids: picked,
                  onDone: () => setState(() => _picked = null),
                ),
          body: SafeArea(
            top: false,
            bottom: false,
            minimum: EdgeInsets.only(
              left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
              right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
            ),
            child: AdaptiveContent(
              maxWidth: 640,
              child: RefreshIndicator.adaptive(
                onRefresh: () => Future.wait([
                  _service.refresh(),
                  ?WakeHelp.current?.refresh(),
                ]),
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    PinnedSearchBar(
                      controller: _search,
                      hintText: '이름, 초성, 그룹으로 찾기',
                    ),
                    // Others have the tab for it.
                    if (isWaiting && picked == null && query.isEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.only(bottom: 8),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              WaitingForMe.from(book, now: now),
                              WakePromises(now: now),
                            ],
                          ),
                        ),
                      ),
                    if (isMany)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                        sliver: SliverToBoxAdapter(
                          child: AppSegmentedControl<bool>(
                            segments: const [
                              AppSegment(value: false, label: '이름순'),
                              AppSegment(value: true, label: '지금 상태'),
                            ],
                            selected: _byState,
                            onSelected: (byState) =>
                                setState(() => _byState = byState),
                          ),
                        ),
                      ),
                    if (lines.isEmpty)
                      SliverToBoxAdapter(
                        child: query.isEmpty
                            ? EmptyStateMessage(
                                icon: Icons.group_outlined,
                                title: '아직 친구 없음',
                                message: isWaiting
                                    ? '입사 동기는 캘린더 아래에서 한 번에'
                                    : '친구 추가는 함께 탭에서',
                              )
                            : EmptyStateMessage(
                                icon: Icons.search_off_rounded,
                                title: '‘$query’ 친구를 못 찾았어요',
                                message: '이름 · 초성(ㅈㅅ) · 그룹 이름으로 검색',
                              ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverList.builder(
                        itemCount: lines.length,
                        itemBuilder: (context, index) => switch (lines[index]) {
                          (:final heading?, :final count, friend: _) =>
                            RowsHeading(
                              heading,
                              count: _byState || heading == '즐겨찾기'
                                  ? count
                                  : null,
                            ),
                          (heading: _, count: _, :final friend) => row(friend!),
                        },
                      ),
                    ),
                    if (picked == null && query.isEmpty)
                      SliverToBoxAdapter(
                        child: Center(
                          child: TextButton(
                            onPressed: () =>
                                unawaited(BlockedPeopleSheet.show(context)),
                            style: TextButton.styleFrom(
                              foregroundColor: context.colors.muted,
                              minimumSize: const Size(48, 48),
                              textStyle: const TextStyle(
                                // A button's own style replaces the theme's
                                // font.
                                fontFamily: FontFamily.pretendard,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('차단한 사람'),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }),
  );
}

/// What can be done for those who were picked.
class _PickedBar extends StatelessWidget {
  const _PickedBar({required this.ids, required this.onDone});

  final List<int> ids;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const text = TextStyle(
      // A button's own style replaces the theme's font.
      fontFamily: FontFamily.pretendard,
      fontSize: 15,
      fontWeight: FontWeight.w700,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return ColoredBox(
      color: colors.canvas,
      child: SafeArea(
        minimum: const EdgeInsets.only(bottom: 12),
        child: AdaptiveContent(
          maxWidth: 640,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: ids.isEmpty
                        ? null
                        : () => unawaited(SharingSheet.show(context, ids)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.text,
                      side: BorderSide(color: colors.border),
                      minimumSize: const Size.fromHeight(48),
                      shape: shape,
                      textStyle: text,
                    ),
                    child: const Text('보이는 것'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: ids.isEmpty
                        ? null
                        : () async {
                            if (await GroupPickSheet.show(context, ids)) {
                              onDone();
                            }
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.main,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size.fromHeight(48),
                      shape: shape,
                      textStyle: text,
                    ),
                    child: const Text('그룹에 넣기'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
