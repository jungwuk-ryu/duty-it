import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/leave_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/person_months.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sharing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// A friend: how their day stands, their month beside mine, and what they are
/// shown of me.
class FriendSheet extends StatefulWidget {
  const FriendSheet({super.key, required this.id});

  static Future<void> show(BuildContext context, int id) =>
      ConditionSheet.show(context, (_) => FriendSheet(id: id));

  final int id;

  @override
  State<FriendSheet> createState() => _FriendSheetState();
}

class _FriendSheetState extends State<FriendSheet> {
  final _service = Get.find<FriendService>();
  final _store = Get.find<DutyStore>();

  Future<void> _toggleFavorite(Friend friend) async {
    HapticFeedback.selectionClick();
    final result = await _service.setFavorite(
      friend.id,
      isFavorite: !friend.isFavorite,
    );
    if (result is RequestFail) {
      AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
    }
  }

  Future<void> _leave(Friend friend) async {
    final isGone = await LeaveFriendSheet.show(context, friend);
    if (isGone && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final book = _service.book.value;
      final friend = book.friend(widget.id);
      if (friend == null) {
        return const ConditionSheet(
          title: '지금은 볼 수 없는 친구예요',
          note: '친구 목록이 바뀌었어요',
          children: [SizedBox(height: 12)],
        );
      }
      final shown = book.rosterOf(friend.id);
      final together = Together(
        now: now,
        roster: _store.roster.value,
        rosters: book.rosters,
      );
      final groups = [for (final group in book.groupsOf(friend.id)) group.name];
      return ConditionSheet(
        leading: FriendFace(name: friend.name, size: 48),
        title: friend.name,
        note: friend.role?.label,
        trailing: IconButton(
          tooltip: friend.isFavorite ? '즐겨찾기 풀기' : '즐겨찾기',
          isSelected: friend.isFavorite,
          onPressed: () => unawaited(_toggleFavorite(friend)),
          icon: Icon(Icons.star_border_rounded, color: context.colors.icon),
          selectedIcon: const Icon(
            Icons.star_rounded,
            color: Color(0xFFF5A50B),
          ),
        ),
        children: [
          _Now(PersonNow.at(now, shown, status: friend.status), friend),
          const SizedBox(height: 14),
          PersonMonths(
            id: friend.id,
            name: friend.name,
            together: together,
            emptyOf: (month) => TimeTogetherCard(
              title: friend.sharesWithMe.hidesRoster
                  ? '근무를 보여 주지 않는 친구예요'
                  : '${month.month}월 근무표가 아직 없어요',
              note: friend.sharesWithMe.hidesRoster
                  ? null
                  : '친구가 근무표를 넣으면 여기에 나와요',
              isFound: false,
            ),
            actionOn: (day) => (
              book.meetups.on(day) == null ? '약속 잡기' : '약속 보기',
              () => unawaited(MeetupSheet.show(context, day, chosen: [friend])),
            ),
          ),
          const SizedBox(height: 18),
          SettingsCard(
            child: Column(
              children: [
                if (!friend.sharesWithMe.hidesRoster) ...[
                  SettingsToggleTile(
                    icon: Icons.layers_outlined,
                    title: '내 달력에 겹쳐보기',
                    subtitle: '내 근무 아래에 나란히 보여요',
                    checked: _service.beside?.id == friend.id,
                    onToggle: () async => _service.layBeside(
                      _service.beside?.id == friend.id ? null : friend.id,
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: context.colors.border,
                  ),
                ],
                SettingsTile(
                  icon: Icons.group_outlined,
                  title: '그룹',
                  subtitle: groups.isEmpty ? '아직 넣지 않았어요' : groups.join(', '),
                  trailing: const SettingsChevron(),
                  onTap: () =>
                      unawaited(GroupPickSheet.show(context, [friend.id])),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: SettingsTile.textInset,
                  color: context.colors.border,
                ),
                SettingsTile(
                  icon: Icons.visibility_outlined,
                  title: '이 친구에게 보이는 것',
                  subtitle: FriendWords.sharing(friend.shares),
                  trailing: const SettingsChevron(),
                  onTap: () =>
                      unawaited(SharingSheet.show(context, [friend.id])),
                ),
              ],
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => unawaited(_leave(friend)),
              style: TextButton.styleFrom(
                foregroundColor: context.colors.muted,
                minimumSize: const Size(48, 48),
                textStyle: const TextStyle(
                  // A button's own style replaces the theme's font.
                  fontFamily: FontFamily.pretendard,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('친구 끊기 · 차단'),
            ),
          ),
        ],
      );
    }),
  );
}

/// How their day stands, in a line.
class _Now extends StatelessWidget {
  const _Now(this.now, this.friend);

  final PersonNow now;
  final Friend friend;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Why nothing is known is worth more than that nothing is.
    final (title, note) = now.state == PersonState.unknown
        ? friend.sharesWithMe.hidesRoster
              ? ('지금 상태를 몰라요', '근무를 보여 주지 않는 친구예요')
              : friend.sharesWithMe.shows(SharePart.duty)
              ? (now.title, now.note)
              : ('지금 상태를 몰라요', '쉬는 날만 보여 주는 친구예요')
        : (now.title, now.note);
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: now.state.colorIn(context),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                    ),
                  ),
                  if (note.isNotEmpty)
                    Text(
                      note,
                      style: TextStyle(
                        color: colors.secondaryText,
                        fontSize: 14,
                        height: 1.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
