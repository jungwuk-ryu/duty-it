import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/even_rows.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';

/// How everybody's day stands: whether it is a good time to write to them.
class FriendsNow extends StatefulWidget {
  const FriendsNow({
    super.key,
    required this.now,
    required this.me,
    required this.friends,
  });

  final DateTime now;
  final PersonNow me;
  final List<(Friend, PersonNow)> friends;

  /// So many have a card each. More are told by their number.
  static const _cards = 5;

  @override
  State<FriendsNow> createState() => _FriendsNowState();
}

class _FriendsNowState extends State<FriendsNow> {
  /// Which of them are shown by name, when they are many.
  PersonState? _shown;

  @override
  Widget build(BuildContext context) {
    final friends = widget.friends;
    final isFew = friends.length <= FriendsNow._cards;
    final when =
        '${DutyWords.dateWithWeekday(widget.now)} '
        '${DutyWords.clockOf(widget.now)}';
    if (isFew) {
      return FriendsSection(
        title: '지금 다들',
        aside: when,
        child: _Cards(me: widget.me, friends: friends),
      );
    }

    final byState = <PersonState, List<(Friend, PersonNow)>>{
      for (final state in PersonState.values)
        state: [
          for (final person in friends)
            if (person.$2.state == state) person,
        ],
    }..removeWhere((_, people) => people.isEmpty);
    final shown = byState.containsKey(_shown) ? _shown! : byState.keys.first;
    return RecordSection(
      title: '지금 다들',
      aside: when,
      children: [
        _StateBar(
          counts: {
            for (final MapEntry(key: state, value: people) in byState.entries)
              state: people.length,
          },
          shown: shown,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final MapEntry(key: state, value: people) in byState.entries)
              IntrinsicWidth(
                child: CategoryTag(
                  compact: true,
                  name: '${state.label} ${people.length}',
                  isSelected: state == shown,
                  leading: _Dot(state),
                  textColor: context.colors.text,
                  backgroundColor: state == shown
                      ? context.colors.mutedSurface
                      : context.colors.subtleSurface,
                  borderColor: state == shown
                      ? context.colors.text
                      : context.colors.border,
                  onTap: () => setState(() => _shown = state),
                ),
              ),
          ],
        ),
        RecordNote(shown.advice(widget.now), top: 4),
        const SizedBox(height: 12),
        _Faces(state: shown, people: byState[shown]!),
      ],
    );
  }
}

extension on PersonState {
  /// What the state means for writing to them at [now].
  String advice(DateTime now) => switch (this) {
    PersonState.free when now.hour >= 23 || now.hour < 5 =>
      '지금은 늦은 시간이에요. 급하지 않으면 아침에 보내요.',
    PersonState.free when now.hour < 8 => '아직 이른 시간이에요. 급하지 않으면 조금 뒤에 보내요.',
    PersonState.free => '지금 연락해도 괜찮아요.',
    PersonState.beforeWork => '오늘 출근하는 친구예요. 이름 아래에 출근 시각이 있어요.',
    PersonState.working => '근무 중이라 답이 늦을 수 있어요. 이름 아래에 퇴근 시각이 있어요.',
    PersonState.sleeping => '나이트를 마치고 쉬고 있어요. 연락은 오후에 하는 게 좋아요.',
    PersonState.unknown => '근무표가 아직 없거나, 근무를 보여 주지 않는 친구예요.',
  };
}

/// A heading over cards that stand by themselves.
class FriendsSection extends StatelessWidget {
  const FriendsSection({
    super.key,
    required this.title,
    required this.child,
    this.aside,
  });

  final String title;
  final String? aside;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RecordHeading(title: title, aside: aside),
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: child),
    ],
  );
}

class _Cards extends StatelessWidget {
  const _Cards({required this.me, required this.friends});

  final PersonNow me;
  final List<(Friend, PersonNow)> friends;

  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final cards = [
        _PersonCard(name: '나', face: const FriendFace.me(size: 34), now: me),
        for (final (friend, now) in friends)
          _PersonCard(
            name: friend.name,
            face: FriendFace(name: friend.name, size: 34),
            now: now,
            onTap: () => unawaited(FriendSheet.show(context, friend.id)),
          ),
      ];
      final across = perRow(
        cards.length,
        most: stacksForText(context)
            ? 1
            : room.maxWidth < 520
            ? 2
            : room.maxWidth < 680
            ? 3
            : 4,
      );
      return Column(
        spacing: _gap,
        children: [
          for (var i = 0; i < cards.length; i += across)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  for (var j = i; j < i + across; j++)
                    Expanded(
                      child: j < cards.length ? cards[j] : const SizedBox(),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _PersonCard extends StatelessWidget {
  const _PersonCard({
    required this.name,
    required this.face,
    required this.now,
    this.onTap,
  });

  final String name;
  final FriendFace face;
  final PersonNow now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final card = DutyCardFrame(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(13, 12, 12, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 6,
            children: [
              FaceWithState(face: face, now: now),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.2,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            AppUtils.keepWords(now.title),
            style: TextStyle(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -.2,
              height: 1.35,
            ),
          ),
          if (now.note.isNotEmpty)
            Text(
              AppUtils.keepWords(now.note),
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.4),
            ),
        ],
      ),
    );
    return Semantics(
      container: true,
      button: onTap != null,
      label: [name, now.title, if (now.note.isNotEmpty) now.note].join(', '),
      hint: onTap == null ? null : '한 달 근무 보기',
      excludeSemantics: true,
      onTap: onTap,
      child: onTap == null ? card : Pressable(onTap: onTap, child: card),
    );
  }
}

/// How many there are of each state, as parts of one bar.
class _StateBar extends StatelessWidget {
  const _StateBar({required this.counts, required this.shown});

  final Map<PersonState, int> counts;
  final PersonState shown;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(7),
      child: SizedBox(
        height: 14,
        child: LayoutBuilder(
          builder: (context, room) {
            // One of many still shows, at the cost of the longer ones.
            const least = 8.0;
            const gap = 2.0;
            final total = counts.values.fold(0, (sum, count) => sum + count);
            final spare =
                room.maxWidth -
                gap * (counts.length - 1) -
                least * counts.length;
            return Row(
              spacing: gap,
              children: [
                for (final MapEntry(key: state, value: count) in counts.entries)
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: state == shown ? 1 : .45,
                    child: Container(
                      width: least + spare * count / total,
                      height: 14,
                      decoration: BoxDecoration(
                        color: state.colorIn(context),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Dot extends StatelessWidget {
  const _Dot(this.state);

  final PersonState state;

  @override
  Widget build(BuildContext context) => Container(
    width: 8,
    height: 8,
    margin: const EdgeInsets.only(right: 2),
    decoration: BoxDecoration(
      color: state.colorIn(context),
      shape: BoxShape.circle,
    ),
  );
}

/// The people of one state by name, five to a row.
class _Faces extends StatelessWidget {
  const _Faces({required this.state, required this.people});

  final PersonState state;
  final List<(Friend, PersonNow)> people;

  /// As many as two rows hold.
  static const _most = 10;

  @override
  Widget build(BuildContext context) {
    final isCut = people.length > _most;
    final faces = [
      for (final (friend, now) in isCut ? people.take(_most - 1) : people)
        _FaceButton(
          name: friend.name,
          note: _noteOf(now),
          spoken: [
            friend.name,
            now.title,
            if (now.note.isNotEmpty) now.note,
          ].join(', '),
          face: FriendFace(name: friend.name, size: 46),
          onTap: () => unawaited(FriendSheet.show(context, friend.id)),
        ),
      if (isCut)
        _FaceButton(
          name: '모두 보기',
          note: '${people.length}명',
          spoken: '${state.label} ${people.length}명 모두 보기',
          face: const FriendFace.icon(Icons.more_horiz_rounded, size: 46),
          onTap: () => unawaited(FriendListView.open(byState: true)),
        ),
    ];
    return LayoutBuilder(
      builder: (context, room) {
        final across = stacksForText(context)
            ? 3
            : room.maxWidth < 480
            ? 5
            : 10;
        final width = room.maxWidth / across;
        return Wrap(
          runSpacing: 12,
          children: [
            for (final face in faces) SizedBox(width: width, child: face),
          ],
        );
      },
    );
  }

  /// Under a name there is room for a word only.
  String _noteOf(PersonNow now) {
    if (now.note.isEmpty) return now.title;
    return switch (now.state) {
      PersonState.free => switch (now.note) {
        '오늘 종일' => '종일',
        '나이트 회복일' => '회복일',
        '하루 중 일부만' => '일부',
        _ => '퇴근함',
      },
      PersonState.unknown => now.type?.name ?? '모름',
      // Of 나이트 · 07:00 퇴근 the time is enough: which one it is stands over
      // the faces.
      _ => now.note.split(' · ').last.split(' ').first,
    };
  }
}

class _FaceButton extends StatelessWidget {
  const _FaceButton({
    required this.name,
    required this.note,
    required this.spoken,
    required this.face,
    required this.onTap,
  });

  final String name;
  final String note;
  final String spoken;
  final FriendFace face;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: spoken,
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      scale: .94,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          children: [
            face,
            const SizedBox(height: 5),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.colors.text,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: -.2,
                height: 1.35,
              ),
            ),
            Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
