import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/gathering.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Has me say when I start, for those of [group] to see.
Future<void> pickFirstDay(BuildContext context, FriendGroup group) {
  final service = Get.find<FriendService>();
  final book = service.book.value;
  final today = AppUtils.calendarDay(Get.find<DutySpaceController>().readNow());
  final others = [
    for (final each in group.firstDaysOf(book.friends))
      if (each.day case final day? when each.friends.isNotEmpty)
        (day: day, names: [for (final friend in each.friends) friend.name]),
  ];
  Future<void> save(DateTime? day) async {
    final result = await service.saveStartDate(group.id, day);
    final names = [
      for (final other in others)
        if (other.day == day) ...other.names,
    ];
    AppUtils.showSnackBar(switch (result) {
      RequestFail() => '저장하지 못했어요. 잠시 뒤 다시 해 주세요',
      _ when day == null => '시작일을 비웠어요',
      _ => [
        '${DutyWords.date(day)}에 시작해요',
        ?Gathering.alongside(names),
      ].join('. '),
    });
  }

  return DayPickSheet.show(
    context,
    DayPickSheet(
      title: '내 시작일',
      note: '‘${group.name}’ 사람들에게만 보여요',
      today: today,
      // As far as the server takes it.
      first: DutyRoster.dayAfter(
        DateTime.utc(today.year - 1, today.month, today.day),
      ),
      last: DutyRoster.dayAfter(
        DateTime.utc(today.year + 3, today.month, today.day),
        -1,
      ),
      selected: group.startOn,
      // What I told others already, or the day most of these share.
      shown:
          Gathering.among(book.groups)
              .map((other) => other.startOn)
              .nonNulls
              .firstOrNull ??
          others
              .where((other) => !other.day.isBefore(today))
              .fold<({DateTime day, List<String> names})?>(
                null,
                (most, other) =>
                    most == null || other.names.length > most.names.length
                    ? other
                    : most,
              )
              ?.day,
      marks: {
        for (final other in others)
          other.day: (
            color: FriendFace.toneOf(other.names.first).$2,
            label: '${other.names.join(', ')} 시작',
          ),
      },
      marksNote: '점은 다른 사람이 시작하는 날이에요',
      choices: [
        if (group.startOn != null)
          (
            icon: Icons.event_busy_rounded,
            label: '아직 몰라요',
            onTap: () => unawaited(save(null)),
          ),
      ],
      onPick: (day) => unawaited(save(day)),
    ),
  );
}

/// Who of [group] starts when.
class FirstDays extends StatelessWidget {
  const FirstDays(
    this.group, {
    super.key,
    required this.friends,
    required this.today,
  });

  final FriendGroup group;

  /// All I have, of whom some are in it.
  final List<Friend> friends;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, first) in group.firstDaysOf(friends).indexed) ...[
        if (index > 0)
          Divider(
            height: 21,
            thickness: 1,
            color: context.colors.border.withValues(alpha: .7),
          ),
        _Day(
          first,
          key: ValueKey(first.day),
          today: today,
          onMe: () => unawaited(pickFirstDay(context, group)),
        ),
      ],
    ],
  );
}

class _Day extends StatefulWidget {
  const _Day(this.first, {super.key, required this.today, required this.onMe});

  final FirstDay first;
  final DateTime today;
  final VoidCallback onMe;

  @override
  State<_Day> createState() => _DayState();
}

class _DayState extends State<_Day> {
  bool _isWhole = false;

  /// So many faces before the rest is counted.
  static const _most = 7;

  String get _when => switch (widget.first.day) {
    null => '날짜를 기다려요',
    final day => switch (day.difference(widget.today).inDays) {
      0 => '오늘 시작',
      1 => '내일 시작',
      < 0 => '시작했어요',
      final days => '$days일 뒤 시작',
    },
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (:day, :friends, :hasMe) = widget.first;
    // One left over is shown as well: counting it takes as much room.
    final shown = _isWhole || friends.length <= _most + 1
        ? friends
        : friends.take(_most).toList();
    final when = MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            day == null ? '아직' : DutyWords.date(day),
            style: TextStyle(
              color: day == null ? colors.secondaryText : colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              height: 1.35,
            ),
          ),
          Text(
            _when,
            style: TextStyle(color: colors.muted, fontSize: 13, height: 1.4),
          ),
        ],
      ),
    );
    final faces = Wrap(
      children: [
        if (hasMe)
          _Face(
            const FriendFace.me(),
            label: day == null ? '나, 내 시작일 넣기' : '나, 내 시작일 바꾸기',
            onTap: widget.onMe,
          ),
        for (final friend in shown)
          _Face(
            FriendFace(name: friend.name),
            key: ValueKey(friend.id),
            label: friend.name,
            onTap: () => unawaited(FriendSheet.show(context, friend.id)),
          ),
        if (shown.length < friends.length)
          _More(
            friends.length - shown.length,
            onTap: () => setState(() => _isWhole = true),
          ),
      ],
    );
    if (stacksForText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [when, faces],
      );
    }
    return Row(
      children: [
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(100),
          child: when,
        ),
        Expanded(child: faces),
        if (friends.length + (hasMe ? 1 : 0) case final count when count > 1)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text(
              '$count명',
              style: TextStyle(
                color: colors.muted,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
      ],
    );
  }
}

/// A face that leads to whose it is, with some room around it for the finger.
class _Face extends StatelessWidget {
  const _Face(this.face, {super.key, required this.label, required this.onTap});

  final Widget face;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: true,
    label: label,
    child: InkResponse(
      onTap: onTap,
      radius: 26,
      child: SizedBox.square(dimension: 46, child: Center(child: face)),
    ),
  );
}

class _More extends StatelessWidget {
  const _More(this.count, {required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Face(
    Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.colors.mutedSurface,
      ),
      child: Center(
        child: ExcludeSemantics(
          child: Text(
            '+$count',
            // The circle does not grow, so neither does it.
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: context.colors.secondaryText,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
    label: '$count명 더 보기',
    onTap: onTap,
  );
}
