import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/bar_circle.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The friend whose days stand under mine in the calendar, while there is one
/// with days to show.
Friend? friendBesideMe() {
  final service = FriendService.current;
  if (service == null || !service.isOffered.value) return null;
  final friend = service.beside;
  return friend == null || friend.sharesWithMe.hidesRoster ? null : friend;
}

/// What the calendar draws of them in [month], beside my own [roster].
DutyBeside? besideMeIn(DateTime month, DutyRoster roster) {
  final friend = friendBesideMe();
  if (friend == null) return null;
  final service = Get.find<FriendService>();
  // Months further away than the next come when they are looked at.
  unawaited(service.loadMonth(friend.id, month));
  final theirs = service.book.value.rosterOf(friend.id);
  final first = DateTime.utc(month.year, month.month);
  final days = [
    for (var i = 0; i < DutyRoster.daysIn(month); i++)
      DutyRoster.dayAfter(first, i),
  ];
  final together = Together(
    now: Get.find<DutySpaceController>().readNow(),
    roster: roster,
    rosters: service.book.value.rosters,
  );
  return DutyBeside(
    name: friend.name,
    typeOn: theirs.typeOn,
    sharedOff: theirs.offWith(roster, days),
    freeOn: {
      for (final day in days)
        if (!day.isBefore(together.today))
          day: ?together.on(day, [friend.id]).time,
    },
  );
}

/// Whose days these are, in the calendar's legend. A tap takes them away.
class BesideMeChip extends StatelessWidget {
  const BesideMeChip(this.friend, {super.key});

  final Friend friend;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    void remove() => Get.find<FriendService>().layBeside(null);
    return Semantics(
      button: true,
      label: '${friend.name}님 근무 겹쳐보기 끄기',
      excludeSemantics: true,
      onTap: remove,
      child: InkWell(
        onTap: remove,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FriendFace(name: friend.name, size: 24),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${friend.name} 근무',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.close_rounded, size: 16, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Whose days stand under mine, beside the month's name, and the way to
/// another friend's.
class BesideMeButton extends StatelessWidget {
  const BesideMeButton({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final friend = friendBesideMe();
    return BarCircle(
      label: '친구 근무 겹쳐보기',
      value: friend == null ? null : '${friend.name}님',
      // The sheet is not written on the calendar's paper.
      onTap: () => unawaited(BesideMeSheet.show(Navigator.of(context).context)),
      color: friend == null ? colors.mutedSurface : null,
      rim: friend == null ? null : colors.text,
      child: friend == null
          ? Icon(Icons.people_outline_rounded, size: 19, color: colors.text)
          : FriendFace(name: friend.name, size: BarCircle.size - 8),
    );
  });
}

/// The friends themselves, where the bar has room for them: a tap on one lays
/// their days under mine, and takes them away again.
class BesideMeFaces extends StatelessWidget {
  const BesideMeFaces({super.key});

  static const _most = 5;

  /// All of [friends] or the first of them, and [picked] in any case.
  static List<Friend> _shown(List<Friend> friends, Friend? picked) {
    if (friends.length <= _most) return friends;
    final first = friends.take(_most - 1).toList();
    if (picked == null || first.any((friend) => friend.id == picked.id)) {
      return first;
    }
    return [...first.take(_most - 2), picked];
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final service = Get.find<FriendService>();
    final picked = friendBesideMe();
    final friends = service.withDays;
    final shown = _shown(friends, picked);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final friend in shown)
          BarCircle(
            key: ValueKey(friend.id),
            label: '${friend.name}님 근무 겹쳐보기',
            isOn: friend.id == picked?.id,
            onTap: () =>
                service.layBeside(friend.id == picked?.id ? null : friend.id),
            rim: friend.id == picked?.id ? colors.text : null,
            child: FriendFace(name: friend.name, size: BarCircle.size - 8),
          ),
        if (shown.length < friends.length)
          BarCircle(
            label: '다른 친구 ${friends.length - shown.length}명 중에서 고르기',
            // The sheet is not written on the calendar's paper.
            onTap: () =>
                unawaited(BesideMeSheet.show(Navigator.of(context).context)),
            color: colors.mutedSurface,
            child: Text(
              '+${friends.length - shown.length}',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colors.text,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: -.3,
              ),
            ),
          ),
      ],
    );
  });
}

/// Leads from the calendar's settings to whose days stand under mine. Only for
/// those who have a friend with days to show.
class BesideMeTile extends StatelessWidget {
  const BesideMeTile({super.key});

  static bool get isOffered {
    final service = FriendService.current;
    return service != null &&
        service.isOffered.value &&
        service.withDays.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final friend = friendBesideMe();
    return SettingsTile(
      icon: Icons.people_outline_rounded,
      title: '친구 근무 겹쳐보기',
      subtitle: friend == null ? '내 근무 아래에 나란히' : '${friend.name}님 근무 표시 중',
      trailing: const SettingsChevron(),
      onTap: () => unawaited(BesideMeSheet.show(context)),
    );
  });
}

/// Picks whose days stand under mine.
class BesideMeSheet extends StatefulWidget {
  const BesideMeSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const BesideMeSheet());

  @override
  State<BesideMeSheet> createState() => _BesideMeSheetState();
}

class _BesideMeSheetState extends State<BesideMeSheet> {
  final _search = TextEditingController();

  /// So many can be looked over without searching.
  static const _few = 12;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final service = Get.find<FriendService>();
    final book = service.book.value;
    final picked = friendBesideMe();
    final all = service.withDays;
    final query = _search.text.trim();
    // Whoever is there now is not to be looked for among many.
    final first = all.length > _few && query.isEmpty
        ? all.where((friend) => friend.id == picked?.id).firstOrNull
        : null;
    final friends = [
      ?first,
      for (final friend in all)
        if (friend.id != first?.id && book.finds(query, friend)) friend,
    ];
    void pick(int? id) {
      service.layBeside(id);
      Navigator.of(context).pop();
    }

    final sign = Icon(Icons.check_rounded, color: context.colors.accent);
    final hasNone = query.isEmpty;
    return ConditionSheet(
      title: '누구 근무를 겹쳐 볼까요?',
      note: '내 근무 아래에 나란히',
      rowCount: friends.length + (hasNone ? 1 : 0),
      rowBuilder: (context, index) {
        if (hasNone && index == 0) {
          return FriendRow(
            face: const FriendFace.icon(Icons.person_outline_rounded),
            name: '내 근무만 보기',
            trailing: picked == null ? sign : null,
            spoken: picked == null ? '고름' : null,
            onTap: () => pick(null),
          );
        }
        final friend = friends[index - (hasNone ? 1 : 0)];
        return FriendRow(
          face: FriendFace(name: friend.name),
          name: friend.name,
          note: friend.sharesWithMe.shows(SharePart.duty) ? null : '쉬는 날만 공개',
          trailing: friend.id == picked?.id ? sign : null,
          spoken: friend.id == picked?.id ? '고름' : null,
          onTap: () => pick(friend.id),
        );
      },
      children: [
        if (all.length > _few)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: HomeSearchBar(
              controller: _search,
              hintText: '이름, 초성, 그룹으로 찾기',
              filled: true,
            ),
          ),
        if (friends.isEmpty) RecordNote('‘$query’ 친구를 못 찾았어요', top: 12),
      ],
    );
  });
}
