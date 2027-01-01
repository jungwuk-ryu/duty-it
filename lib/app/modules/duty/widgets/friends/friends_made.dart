import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sharing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/two_of_us.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Tells that somebody is a friend now, and at once what that is good for: the
/// next day off together.
class FriendsMade extends StatelessWidget {
  const FriendsMade({
    super.key,
    required this.names,
    required this.friendIds,
    required this.onDone,
    this.group,
    this.onMore,
  });

  final List<String> names;

  /// Empty until their rosters are here.
  final List<int> friendIds;

  /// The group that came of it.
  final FriendGroup? group;
  final VoidCallback onDone;

  /// Adds the next one, where this came out of that.
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final service = Get.find<FriendService>();
    final store = Get.find<DutyStore>();
    final now = Get.find<DutySpaceController>().readNow();
    return Obx(() {
      final book = service.book.value;
      final friends = [
        for (final id in friendIds)
          if (book.friend(id) case final friend?) friend,
      ];
      final only = friends.length == 1 ? friends.single : null;
      // It may have been given another name here.
      final group = this.group == null
          ? null
          : book.group(this.group!.id) ?? this.group;
      final together = Together(
        now: now,
        roster: store.roster.value,
        rosters: book.rosters,
      );
      // Until they are a nurse there is no such page.
      final doneLabel = switch (store.settings.value.role) {
        DutyRole.waiting when group != null => '누가 언제 시작하는지 보기',
        DutyRole.waiting => '캘린더에서 보기',
        _ => '함께에서 보기',
      };
      final onMore = this.onMore;
      return ConditionSheet(
        title: names.length == 1
            ? '${names.single}님과 친구가 됐어요'
            : '${names.length}명과 친구가 됐어요',
        applyLabel: doneLabel,
        onApply: onMore == null ? onDone : null,
        footer: onMore == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TwoButtons(
                  quiet: '더 추가하기',
                  onQuiet: onMore,
                  main: doneLabel,
                  onMain: onDone,
                ),
              ),
        children: [
          if (only != null)
            ..._withOne(together, only)
          else if (friends.isNotEmpty)
            _withMany(together, friends),
          const SizedBox(height: 14),
          SettingsCard(
            child: Column(
              children: [
                if (group != null) ...[
                  SettingsTile(
                    icon: Icons.group_outlined,
                    title: '‘${group.name}’ 그룹',
                    trailing: _Change(label: '이름 바꾸기'),
                    onTap: () =>
                        unawaited(GroupSheet.show(context, group: group)),
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: context.colors.border,
                  ),
                ],
                SettingsTile(
                  icon: Icons.visibility_outlined,
                  title: only == null ? '이 친구들에게 보이는 것' : '이 친구에게 보이는 것',
                  subtitle: FriendWords.sharing(
                    friends.firstOrNull?.shares ?? Sharing.usual,
                  ),
                  trailing: friends.isEmpty ? null : _Change(label: '바꾸기'),
                  onTap: friends.isEmpty
                      ? null
                      : () => unawaited(
                          SharingSheet.show(
                            context,
                            [for (final friend in friends) friend.id],
                            title: only == null && group != null
                                ? '‘${group.name}’ 그룹'
                                : null,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }

  static MeetingDay? _best(Together together, List<Friend> friends) =>
      Together.best([
        for (final day in together.days) together.meetingOn(day, friends),
      ]);

  static List<Widget> _withOne(Together together, Friend friend) {
    final best = _best(together, [friend]);
    final free = best == null || best.whole.isNotEmpty
        ? null
        : FriendWords.free(best.part.single.time);
    final words = best != null
        ? free == null
              ? '${DutyWords.dateWithWeekday(best.day)}에 종일 같이 쉬어요'
              : '${DutyWords.dateWithWeekday(best.day)} $free에 볼 수 있어요'
        : together.knowsMine
        ? '근무표가 더 나오면 같이 쉬는 날을 찾아드려요'
        : '내 근무표를 넣으면 같이 쉬는 날을 찾아드려요';
    return [
      TwoOfUs(name: friend.name, day: best?.day),
      const SizedBox(height: 14),
      Builder(
        builder: (context) => Text(
          AppUtils.keepWords(words),
          semanticsLabel: words,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -.3,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.45,
          ),
        ),
      ),
      const SizedBox(height: 14),
      Builder(
        builder: (context) {
          final days = together.days.take(10).toList();
          final nameWidth = DutyStrip.nameWidthOf(context);
          return ExcludeSemantics(
            child: Column(
              children: [
                DutyStrip(
                  days: days,
                  nameWidth: nameWidth,
                  cell: (day) =>
                      StripDate(day, today: together.today, size: 13),
                ),
                for (final (name, typeOn) in [
                  ('나', together.mine.typeOn),
                  (friend.name, together.rosterOf(friend.id).typeOn),
                ])
                  DutyStrip(
                    days: days,
                    nameWidth: nameWidth,
                    name: StripName(name),
                    cell: (day) => StripDuty(typeOn(day)),
                  ),
              ],
            ),
          );
        },
      ),
    ];
  }

  /// The day most of them have time on.
  static Widget _withMany(Together together, List<Friend> friends) {
    final best = _best(together, friends);
    if (best == null) {
      return TimeTogetherCard(
        title: together.knowsMine
            ? '근무표가 더 나오면 같이 쉬는 날을 찾아드려요'
            : '내 근무표를 넣으면 같이 쉬는 날을 찾아드려요',
        isFound: false,
      );
    }
    final MeetingDay(:day, :whole, :part) = best;
    final date = DutyWords.dateWithWeekday(day);
    final isWhole = whole.isNotEmpty;
    final names = FriendWords.names([
      for (final friend in isWhole ? whole : part.map((it) => it.friend))
        friend.name,
    ]);
    return TimeTogetherCard(
      eyebrow: '가장 많이 모이는 날',
      title: '$date $names과 ${isWhole ? '종일 같이 쉬어요' : '몇 시간 볼 수 있어요'}',
    );
  }
}

class _Change extends StatelessWidget {
  const _Change({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: context.colors.accent,
      fontSize: 14,
      fontWeight: FontWeight.w700,
    ),
  );
}
