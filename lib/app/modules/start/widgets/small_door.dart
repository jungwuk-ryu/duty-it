import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/start/first_look.dart';
import 'package:flutter/material.dart';

/// A way in beside another one: whom it is for, what is behind it, and what
/// closes next in there.
class SmallDoor extends StatelessWidget {
  const SmallDoor({
    super.key,
    required this.who,
    required this.title,
    required this.item,
    required this.kinds,
    required this.glimpses,
    required this.onTap,
  });

  final String who;
  final String title;
  final PackItem item;

  /// What there is in general, as long as nothing in particular is known.
  final String kinds;
  final List<Glimpse> glimpses;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DoorFrame(
      label: '$who, $title',
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Stuck over the edge, and so out of the way of the words.
          Positioned(
            top: -8,
            right: 14,
            child: ItemPicture(item, pose: ItemPose.day, unit: 23),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DoorWords(who: who, title: title, keepsClear: 38),
                const Spacer(),
                const SizedBox(height: 14),
                Stack(
                  children: [
                    // Holds the place of both lines, so that nothing moves
                    // once they are known.
                    Visibility.maintain(
                      visible: false,
                      child: SizedBox(
                        width: double.infinity,
                        child: Text('가\n가', style: _style(colors.muted)),
                      ),
                    ),
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 260),
                        child: glimpses.isEmpty
                            ? Align(
                                key: const ValueKey('kinds'),
                                alignment: Alignment.topLeft,
                                child: Text(
                                  AppUtils.keepWords(kinds),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _style(colors.secondaryText),
                                ),
                              )
                            : Column(
                                key: const ValueKey('glimpses'),
                                children: [
                                  for (final glimpse in glimpses)
                                    _line(context, glimpse),
                                ],
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static TextStyle _style(Color color) => TextStyle(
    color: color,
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    height: 1.55,
  );

  Widget _line(BuildContext context, Glimpse glimpse) {
    final colors = context.colors;
    return Row(
      children: [
        Flexible(
          child: Text(
            glimpse.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _style(colors.secondaryText),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          'D-${glimpse.daysLeft}',
          style: _style(colors.accent).copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// The way in for somebody who has a job but no roster yet.
class WideDoor extends StatelessWidget {
  const WideDoor({
    super.key,
    required this.who,
    required this.title,
    required this.item,
    required this.onTap,
  });

  final String who;
  final String title;
  final PackItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DoorFrame(
    label: '$who, $title',
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: DoorWords(who: who, title: title),
          ),
          ItemPicture(item, pose: ItemPose.day, unit: 22),
          const SizedBox(width: 6),
          Icon(
            Icons.chevron_right_rounded,
            size: 24,
            color: context.colors.disabled,
          ),
        ],
      ),
    ),
  );
}

class DoorFrame extends StatelessWidget {
  const DoorFrame({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.subtleSurface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: child,
      ),
    ),
  );
}

/// Whom a door is for, over what is behind it.
class DoorWords extends StatelessWidget {
  const DoorWords({
    super.key,
    required this.who,
    required this.title,
    this.keepsClear = 0,
  });

  final String who;
  final String title;

  /// How much of the first line belongs to something beside it.
  final double keepsClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(right: keepsClear),
          child: Text(
            AppUtils.keepWords(who),
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 1),
        Text(
          AppUtils.keepWords(title),
          style: TextStyle(
            color: colors.text,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            letterSpacing: -.5,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
