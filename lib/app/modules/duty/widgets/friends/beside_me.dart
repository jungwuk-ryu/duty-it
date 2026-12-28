import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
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
  // The night before the first is slept off on it.
  final mine = SharedRoster.of(
    roster,
    from: DutyRoster.dayAfter(first, -1),
    to: days.last,
  );
  bool isOff(SharedRoster roster, DateTime day) =>
      roster.freedomOn(day).time?.isWholeDay ?? false;
  return DutyBeside(
    name: friend.name,
    typeOn: theirs.typeOn,
    sharedOff: {
      for (final day in days)
        if (isOff(mine, day) && isOff(theirs, day)) day,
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

  static const _size = 34.0;

  @override
  Widget build(BuildContext context) => Obx(() {
    final colors = context.colors;
    final friend = friendBesideMe();
    // The sheet is not written on the calendar's paper.
    void open() => unawaited(BesideMeSheet.show(Navigator.of(context).context));
    return Semantics(
      button: true,
      label: '친구 근무 겹쳐보기',
      value: friend == null ? null : '${friend.name}님',
      excludeSemantics: true,
      onTap: open,
      child: InkResponse(
        onTap: open,
        radius: 24,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: _size,
              height: _size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: friend == null ? colors.mutedSurface : null,
                border: friend == null
                    ? null
                    : Border.all(color: colors.text, width: 2),
              ),
              child: friend == null
                  ? Icon(
                      Icons.people_outline_rounded,
                      size: 19,
                      color: colors.text,
                    )
                  : FriendFace(name: friend.name, size: _size - 8),
            ),
          ),
        ),
      ),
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
        _choices(service).isNotEmpty;
  }

  static List<Friend> _choices(FriendService service) => [
    for (final friend in service.book.value.friends)
      if (!friend.sharesWithMe.hidesRoster) friend,
  ];

  @override
  Widget build(BuildContext context) => Obx(() {
    final friend = friendBesideMe();
    return SettingsTile(
      icon: Icons.people_outline_rounded,
      title: '친구 근무 겹쳐보기',
      subtitle: friend == null ? '내 근무 아래에 나란히 보여요' : '${friend.name}님 근무가 보여요',
      trailing: const SettingsChevron(),
      onTap: () => unawaited(BesideMeSheet.show(context)),
    );
  });
}

/// Picks whose days stand under mine.
class BesideMeSheet extends StatelessWidget {
  const BesideMeSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const BesideMeSheet());

  @override
  Widget build(BuildContext context) => Obx(() {
    final service = Get.find<FriendService>();
    final picked = friendBesideMe();
    final friends = BesideMeTile._choices(service);
    void pick(int? id) {
      service.layBeside(id);
      Navigator.of(context).pop();
    }

    final sign = Icon(Icons.check_rounded, color: context.colors.accent);
    final rows = [
      FriendRow(
        face: const FriendFace.icon(Icons.person_outline_rounded),
        name: '내 근무만 보기',
        trailing: picked == null ? sign : null,
        spoken: picked == null ? '고름' : null,
        onTap: () => pick(null),
      ),
      for (final friend in friends)
        FriendRow(
          face: FriendFace(name: friend.name),
          name: friend.name,
          note: friend.sharesWithMe.shows(SharePart.duty) ? null : '쉬는 날만 보여요',
          trailing: friend.id == picked?.id ? sign : null,
          spoken: friend.id == picked?.id ? '고름' : null,
          onTap: () => pick(friend.id),
        ),
    ];
    return ConditionSheet(
      title: '누구 근무를 겹쳐 볼까요?',
      note: '내 근무 아래에 나란히 보여요',
      rowCount: rows.length,
      rowBuilder: (context, index) => rows[index],
      children: const [],
    );
  });
}

/// What the friend beside me does on [day], and when we both have time.
class BesideMeRow extends StatelessWidget {
  const BesideMeRow(
    this.friend, {
    super.key,
    required this.day,
    required this.now,
    required this.roster,
  });

  final Friend friend;
  final DateTime day;
  final DateTime now;
  final DutyRoster roster;

  @override
  Widget build(BuildContext context) => Obx(() {
    final together = Together(
      now: now,
      roster: roster,
      rosters: Get.find<FriendService>().book.value.rosters,
    );
    final type = together.rosterOf(friend.id).typeOn(day);
    final time = day.isBefore(together.today)
        ? null
        : together.on(day, [friend.id]).time;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: FriendRow(
        face: FriendFace(name: friend.name, size: 36),
        name: [
          friend.name,
          if (type == null) '아직 몰라요' else type.name,
          if (type != null && !type.isOff) ?DutyWords.hours(type),
        ].join(' · '),
        note: switch (time) {
          null => null,
          final time when time.isWholeDay => '종일 같이 쉬어요',
          final time => '${FriendWords.free(time)} 같이 비어요',
        },
        trailing: const SettingsChevron(),
        hint: '친구 보기',
        onTap: () => unawaited(FriendSheet.show(context, friend.id)),
      ),
    );
  });
}
