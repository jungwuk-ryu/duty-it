import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/meetup_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_roster_first.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Where there are too many friends to lay their rosters over each other: how
/// many of them I could meet on each of the coming days, or all rosters one
/// under the other.
class MeetingDays extends StatelessWidget {
  const MeetingDays({
    super.key,
    required this.together,
    required this.friends,
    required this.look,
    required this.meetups,
  });

  final Together together;
  final List<Friend> friends;
  final FriendsLook look;
  final Meetups meetups;

  @override
  Widget build(BuildContext context) => Obx(() {
    final showsRosters = look.showsRosters.value;
    return RecordSection(
      title: '언제 볼까',
      trailing: IntrinsicWidth(
        child: AppSegmentedControl<bool>(
          isCompact: true,
          segments: const [
            AppSegment(value: false, label: '볼 수 있는 날'),
            AppSegment(value: true, label: '근무표'),
          ],
          selected: showsRosters,
          onSelected: (value) => look.showsRosters.value = value,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      children: [
        if (showsRosters)
          _Rosters(
            together: together,
            friends: friends,
            sortsByDuty: look.sortsByDuty.value,
            rows:
                look.rows.value -
                FriendsLook.firstRows +
                DutyStrip.linesIn(
                  context,
                  usual: FriendsLook.firstRows,
                  height: 30,
                ),
            look: look,
          )
        else if (!together.knowsMine)
          const MyRosterFirst()
        else
          _Days(
            together: together,
            friends: friends,
            picked: look.day.value,
            onPick: (day) => look.day.value = day,
            meetups: meetups,
          ),
      ],
    );
  });
}

class _Days extends StatelessWidget {
  const _Days({
    required this.together,
    required this.friends,
    required this.picked,
    required this.onPick,
    required this.meetups,
  });

  final Together together;
  final List<Friend> friends;
  final DateTime? picked;
  final ValueChanged<DateTime> onPick;
  final Meetups meetups;

  @override
  Widget build(BuildContext context) {
    final days = [
      for (final day in together.days) together.meetingOn(day, friends),
    ];
    final best = Together.best(days);
    final shown =
        days.where((day) => day.day == picked && day.isKnown).firstOrNull ??
        best ??
        days.firstWhere((day) => day.isKnown);
    final most = days.fold(0, (most, day) => math.max(most, day.whole.length));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < days.length; i += 7) ...[
          if (i > 0) const SizedBox(height: 6),
          Row(
            spacing: 5,
            children: [
              for (final day in days.sublist(i, i + 7))
                Expanded(
                  child: _DayCell(
                    day,
                    today: together.today,
                    share: most == 0 ? 0 : day.whole.length / most,
                    isBest: day == best,
                    isPicked: day == shown,
                    onTap: () => onPick(day.day),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        const _Legend(),
        const SizedBox(height: 12),
        _DayBox(shown, isBest: shown == best, meetup: meetups.on(shown.day)),
      ],
    );
  }
}

/// How deep the green of a day is, on which [share] of the most friends have
/// all of it off.
Color _tintOf(DutyColors duty, double share) =>
    duty.ok.withValues(alpha: .14 + .3 * share);

/// Hours rather than a day.
CustomPainter _hatchOf(BuildContext context) => HatchPainter(
  base: context.colors.surface,
  line: DutyColors.of(context).okSurface,
  width: 3.5,
  step: 9,
);

class _DayCell extends StatelessWidget {
  const _DayCell(
    this.meeting, {
    required this.today,
    required this.share,
    required this.isBest,
    required this.isPicked,
    required this.onTap,
  });

  final MeetingDay meeting;
  final DateTime today;
  final double share;
  final bool isBest;
  final bool isPicked;
  final VoidCallback onTap;

  static const _radius = 12.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    final MeetingDay(:day, :mine, :isKnown, :whole, :part) = meeting;
    final ink = StripDate.inkOf(context, day);
    final isToday = AppUtils.isSameDay(day, today);
    final count = !isKnown
        ? '?'
        : whole.isNotEmpty
        ? '${whole.length}'
        : part.isNotEmpty
        ? '${part.length}'
        : '–';

    void tap() {
      HapticFeedback.selectionClick();
      onTap();
    }

    final face = Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          Text(
            AppUtils.weekDay2Text(day.weekday),
            textScaler: scaler,
            style: TextStyle(
              color: ink == colors.text ? colors.secondaryText : ink,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          Container(
            constraints: BoxConstraints(minWidth: scaler.scale(13) * 1.7),
            decoration: isToday
                ? BoxDecoration(
                    color: AppColors.main,
                    borderRadius: BorderRadius.circular(10),
                  )
                : null,
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                '${day.day}',
                textScaler: scaler,
                style: TextStyle(
                  color: isToday
                      ? AppColors.white
                      : ink == colors.text
                      ? colors.secondaryText
                      : ink,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.35,
                ),
              ),
            ),
          ),
          Text(
            count,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.visible,
            textScaler: scaler,
            style: TextStyle(
              color: isKnown && meeting.hasAnybody ? colors.text : colors.muted,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.45,
            ),
          ),
          SizedBox(
            height: 20,
            width: 26,
            child: mine == null
                ? null
                : DutyFill(
                    kind: mine.kind,
                    radius: 8,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: DutyLetterText(mine, size: 11.5),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: isKnown,
      selected: isPicked,
      label: [
        if (isToday) '오늘',
        DutyWords.dateWithWeekday(day),
        if (mine == null) '내 근무를 아직 몰라요' else '나는 ${mine.name}',
        if (mine != null && !isKnown) '시간은 몰라요',
        if (whole.isNotEmpty) '종일 같이 쉬는 친구 ${whole.length}명',
        if (part.isNotEmpty) '몇 시간 볼 수 있는 친구 ${part.length}명',
        if (isKnown && !meeting.hasAnybody) '볼 수 있는 친구 없음',
        if (isBest) '가장 많이 모이는 날',
      ].join(', '),
      excludeSemantics: true,
      onTap: isKnown ? tap : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isKnown ? tap : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                border: Border.all(
                  color: isPicked ? colors.text : Colors.transparent,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(_radius + 4),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(_radius),
                child: whole.isEmpty && part.isNotEmpty
                    ? CustomPaint(painter: _hatchOf(context), child: face)
                    : ColoredBox(
                        color: whole.isNotEmpty
                            ? _tintOf(duty, share)
                            : isKnown
                            ? colors.mutedSurface
                            : Colors.transparent,
                        child: face,
                      ),
              ),
            ),
            if (isBest)
              PositionedDirectional(
                top: -5,
                end: -5,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: duty.ok,
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.subtleSurface, width: 2),
                  ),
                  child: Icon(
                    Icons.star_rounded,
                    size: 11,
                    color: colors.surface,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget entry(Widget swatch, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(width: 16, height: 11, child: swatch),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Wrap(
          spacing: 14,
          runSpacing: 2,
          children: [
            entry(
              ColoredBox(color: _tintOf(DutyColors.of(context), 1)),
              '종일 같이 쉬는 사람',
            ),
            entry(CustomPaint(painter: _hatchOf(context)), '몇 시간 볼 수 있는 사람'),
          ],
        ),
      ),
    );
  }
}

/// Who could come on one of the days.
class _DayBox extends StatelessWidget {
  const _DayBox(this.meeting, {required this.isBest, required this.meetup});

  final MeetingDay meeting;
  final bool isBest;
  final Meetup? meetup;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final MeetingDay(:day, :mine, :whole, :part) = meeting;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text.rich(
            TextSpan(
              text: DutyWords.dateWithWeekday(day),
              children: [
                TextSpan(
                  text: '  나는 ${mine!.name}${isBest ? ' · 가장 많이 모여요' : ''}',
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
            style: TextStyle(
              color: colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              height: 1.45,
            ),
          ),
          if (whole.isNotEmpty)
            _People(
              title: '종일',
              people: [for (final friend in whole) (friend, null)],
              most: 6,
            ),
          if (part.isNotEmpty)
            _People(
              title: '몇 시간',
              people: [
                for (final (:friend, :time) in part)
                  (friend, '${DutyWords.clock(time.from)}~'),
              ],
              most: whole.isEmpty ? 6 : 3,
            ),
          if (!meeting.hasAnybody)
            const RecordNote('이날은 볼 수 있는 친구가 없어요.', top: 0),
          if (meeting.hasAnybody || meetup != null)
            AppNormalButton(
              text: switch (meetup) {
                null => '이날 볼 사람 고르기',
                Meetup(isSettled: true) => '이날 약속 보기',
                Meetup(:final guests) => '${guests.length}명에게 물어봤어요',
              },
              color: colors.accent,
              onTap: () => unawaited(MeetupSheet.show(context, day)),
            ),
        ],
      ),
    );
  }
}

/// The first few of [people], each with a word on them, and how many more
/// there are.
class _People extends StatelessWidget {
  const _People({
    required this.title,
    required this.people,
    required this.most,
  });

  final String title;
  final List<(Friend, String?)> people;
  final int most;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shown = people.length > most + 1 ? people.take(most) : people;
    final rest = people.length - shown.length;
    Widget pill(List<Widget> children, {String? label, VoidCallback? onTap}) =>
        Semantics(
          button: onTap != null,
          label: label,
          excludeSemantics: label != null,
          onTap: onTap,
          child: Material(
            color: colors.surface,
            shape: StadiumBorder(side: BorderSide(color: colors.border)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: children,
                ),
              ),
            ),
          ),
        );
    TextStyle style(Color color) => TextStyle(
      color: color,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text.rich(
          TextSpan(
            text: title,
            children: [
              TextSpan(
                text: ' ${people.length}명',
                style: TextStyle(color: DutyColors.of(context).ok),
              ),
            ],
          ),
          style: TextStyle(
            color: colors.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w700,
            height: 1.4,
          ),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (friend, note) in shown)
              pill(
                [
                  FriendFace(name: friend.name, size: 20),
                  Flexible(
                    child: Text(
                      [friend.name, ?note].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style(colors.text),
                    ),
                  ),
                ],
                label: [friend.name, ?note].join(', '),
                onTap: () => unawaited(FriendSheet.show(context, friend.id)),
              ),
            if (rest > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Text('외 $rest명', style: style(colors.secondaryText)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Everybody's coming two weeks, one under the other.
class _Rosters extends StatelessWidget {
  const _Rosters({
    required this.together,
    required this.friends,
    required this.sortsByDuty,
    required this.rows,
    required this.look,
  });

  final Together together;
  final List<Friend> friends;
  final bool sortsByDuty;
  final int rows;
  final FriendsLook look;

  /// So many more come with each tap.
  static const _step = 30;

  List<Friend> get _sorted {
    if (!sortsByDuty) return friends;
    DutyType? typeOf(Friend friend) =>
        together.rosterOf(friend.id).typeOn(together.today);
    // The sort of a list does not keep those alike in their order.
    final order = {for (final (i, friend) in friends.indexed) friend.id: i};
    return friends.toList()..sort((a, b) {
      final (left, right) = (typeOf(a), typeOf(b));
      final byDuty = switch ((left, right)) {
        (null, null) => 0,
        (null, _) => 1,
        (_, null) => -1,
        (final left?, final right?) => switch (left.kind.index.compareTo(
          right.kind.index,
        )) {
          0 => left.letter.compareTo(right.letter),
          final byKind => byKind,
        },
      };
      return byDuty != 0 ? byDuty : order[a.id]!.compareTo(order[b.id]!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final nameWidth = DutyStrip.nameWidthOf(context) + 6;
    final sorted = _sorted;
    // Nobody has to ask for one or two more.
    final shown = friends.length <= rows + 2 ? friends.length : rows;
    final rest = friends.length - shown;
    Widget row(
      String name,
      DutyType? Function(DateTime) typeOn, {
      bool isFavorite = false,
      VoidCallback? onTap,
    }) {
      final strip = DutyStrip(
        days: together.days,
        nameWidth: nameWidth,
        name: Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Row(
            children: [
              Flexible(child: StripName(name, isStrong: onTap == null)),
              if (isFavorite)
                const Icon(
                  Icons.star_rounded,
                  size: 12,
                  color: Color(0xFFF5A50B),
                ),
            ],
          ),
        ),
        cell: (day) => StripDuty(typeOn(day), height: 26, gap: .75),
      );
      final today = typeOn(together.today);
      return Semantics(
        container: true,
        button: onTap != null,
        label: '$name, 오늘 ${today?.name ?? '모름'}',
        hint: onTap == null ? null : '한 달 근무 보기',
        excludeSemantics: true,
        onTap: onTap,
        child: onTap == null
            ? strip
            : InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: strip,
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${friends.length}명 · 이름을 누르면 한 달이 나와요',
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12.5,
                    height: 1.5,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => look.sortsByDuty.value = !sortsByDuty,
                icon: const Icon(Icons.swap_vert_rounded, size: 17),
                iconAlignment: IconAlignment.end,
                label: Text(
                  sortsByDuty ? '오늘 근무순' : '이름순',
                  semanticsLabel: sortsByDuty
                      ? '오늘 근무순, 이름순으로 바꾸기'
                      : '이름순, 오늘 근무순으로 바꾸기',
                ),
                style: TextButton.styleFrom(
                  foregroundColor: colors.secondaryText,
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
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
        ExcludeSemantics(
          child: DutyStrip(
            days: together.days,
            nameWidth: nameWidth,
            cell: (day) => StripDate(day, today: together.today, size: 11.5),
          ),
        ),
        const SizedBox(height: 2),
        row('나', together.mine.typeOn),
        for (final friend in sorted.take(shown))
          row(
            friend.name,
            together.rosterOf(friend.id).typeOn,
            isFavorite: friend.isFavorite,
            onTap: () => unawaited(FriendSheet.show(context, friend.id)),
          ),
        if (rest > 0) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: () => look.rows.value += _step,
            style: TextButton.styleFrom(
              backgroundColor: colors.mutedSurface,
              foregroundColor: colors.text,
              minimumSize: const Size.fromHeight(46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle: const TextStyle(
                // A button's own style replaces the theme's font.
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text('${math.min(rest, _step)}명 더 보기'),
          ),
        ],
      ],
    );
  }
}
