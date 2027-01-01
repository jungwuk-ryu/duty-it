import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_invite_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_settings_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';

/// What the ward is called, how many of it are here, and the ways to bring in
/// the others and to change it.
class WardHead extends StatelessWidget {
  const WardHead(this.ward, {super.key});

  static const icon = Icons.local_hospital_outlined;

  final Ward ward;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, room) => _card(context, room.maxWidth));

  /// In one line where there is room.
  Widget _card(BuildContext context, double width) {
    final isStacked = stacksForText(context);
    final isWide = width >= 640 && !isStacked;
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final (title, note) = WardWords.whoIsIn(ward);
    final invite = DutyCardButton(
      icon: Icons.person_add_alt_1_rounded,
      label: '초대',
      onTap: () => unawaited(WardInviteSheet.show(context)),
    );
    final people = Row(
      mainAxisSize: isWide ? MainAxisSize.min : MainAxisSize.max,
      children: [
        _Faces(ward),
        const SizedBox(width: 12),
        Flexible(
          fit: isWide ? FlexFit.loose : FlexFit.tight,
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppUtils.keepWords(title),
                  semanticsLabel: title,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.4,
                  ),
                ),
                if (note case final note?)
                  Text(
                    AppUtils.keepWords(note),
                    semanticsLabel: note,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    return DutyCardFrame(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: isWide
          ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
          : const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              IconTile(icon, background: duty.okSurface, color: duty.ok),
              const SizedBox(width: 12),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ward.name,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.4,
                          height: 1.35,
                        ),
                      ),
                      Text(
                        ward.hospital,
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (isWide) ...[
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: people,
                  ),
                ),
                const SizedBox(width: 14),
                invite,
                const SizedBox(width: 4),
              ],
              IconButton(
                tooltip: '병동 설정',
                onPressed: () => unawaited(WardSettingsSheet.show(context)),
                icon: Icon(Icons.tune_rounded, size: 22, color: colors.icon),
              ),
            ],
          ),
          if (isStacked) ...[people, invite],
          if (!isWide && !isStacked)
            Row(
              spacing: 10,
              children: [
                Expanded(child: people),
                invite,
              ],
            ),
        ],
      ),
    );
  }
}

/// The first few who came in, each just over the edge of the one before.
class _Faces extends StatelessWidget {
  const _Faces(this.ward);

  final Ward ward;

  static const _most = 4;
  static const _size = 32.0;
  static const _step = 26.0;

  @override
  Widget build(BuildContext context) {
    final people = [
      ...ward.others,
      ?ward.member(ward.me.id),
    ].take(_most).toList();
    return ExcludeSemantics(
      child: SizedBox(
        width: _size + 4 + _step * (people.length - 1),
        height: _size + 4,
        child: Stack(
          children: [
            for (final (index, person) in people.indexed)
              PositionedDirectional(
                start: _step * index,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: context.colors.subtleSurface,
                    shape: BoxShape.circle,
                  ),
                  child: person.id == ward.me.id
                      ? const FriendFace.me(size: _size)
                      : FriendFace(name: person.name, size: _size),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
