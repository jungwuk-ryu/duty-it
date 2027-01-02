import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_invite_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_leave_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_member_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_pill.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_visibility_field.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the ward sees of me and tells me, and, for whoever looks after it, who
/// may come in and upload rosters. A change holds at once.
class WardSettingsSheet extends StatelessWidget {
  const WardSettingsSheet(this.keeper, {super.key});

  /// For the ward that is looked at.
  static Future<void> show(BuildContext context) {
    final keeper = Get.find<FriendService>().ward;
    return ConditionSheet.show(context, (_) => WardSettingsSheet(keeper));
  }

  final WardKeeper keeper;

  static Future<void> _save(Future<RequestResult<MyWard>> saving) async {
    if (await saving is RequestFail) {
      AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
    }
  }

  Future<void> _leave(BuildContext context) async {
    final isOut = await WardLeaveSheet.show(context, of: keeper);
    if (isOut && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final ward = keeper.ward;
    if (ward == null) {
      return const ConditionSheet(
        title: '들어가 있는 병동 없음',
        children: [SizedBox(height: 12)],
      );
    }
    final me = ward.me;
    final owner = ward.owner;
    final divider = Divider(
      height: 1,
      thickness: 1,
      indent: SettingsTile.textInset,
      color: context.colors.border,
    );
    return ConditionSheet(
      title: '${ward.name} 설정',
      note: [
        ward.hospital,
        if (me.isOwner) '내가 담당' else if (owner != null) '담당 ${owner.name}님',
      ].join(' · '),
      footer: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 8,
          children: [
            DutyCardButton(
              icon: Icons.logout_rounded,
              label: '병동 나가기',
              onTap: () => unawaited(_leave(context)),
            ),
            DutyCardButton(
              icon: Icons.person_add_alt_1_rounded,
              label: '초대하기',
              onTap: () => unawaited(WardInviteSheet.show(context, of: keeper)),
            ),
          ],
        ),
      ),
      children: [
        WardVisibilityField(
          selected: me.visibility,
          onSelected: (visibility) =>
              unawaited(_save(keeper.saveMembership(visibility: visibility))),
        ),
        const SizedBox(height: 16),
        SettingsCard(
          child: Column(
            children: [
              SettingsToggleTile(
                icon: Icons.notifications_none_rounded,
                title: '새 근무표 알림',
                checked: me.hearsOfRosters,
                onToggle: () => _save(
                  keeper.saveMembership(hearsOfRosters: !me.hearsOfRosters),
                ),
              ),
              divider,
              SettingsTile(
                icon: Icons.badge_outlined,
                title: '내 이름',
                subtitle: ward.months.isEmpty || me.isInRoster
                    ? me.name
                    : '${me.name} · 근무표에 없음',
                trailing: const SettingsChevron(),
                onTap: () => unawaited(WardNameSheet.show(context, of: keeper)),
              ),
              if (me.isOwner) ...[
                divider,
                SettingsToggleTile(
                  icon: Icons.how_to_reg_outlined,
                  title: '들어올 때 내가 확인하기',
                  checked: ward.asksFirst,
                  onToggle: () =>
                      _save(keeper.saveRules(asksFirst: !ward.asksFirst)),
                ),
                divider,
                SettingsToggleTile(
                  icon: Icons.photo_camera_outlined,
                  title: '누구나 근무표 올리기',
                  subtitle: ward.isOpenToUploads ? null : '나와 맡긴 사람만',
                  checked: ward.isOpenToUploads,
                  onToggle: () => _save(
                    keeper.saveRules(isOpenToUploads: !ward.isOpenToUploads),
                  ),
                ),
                divider,
                SettingsTile(
                  icon: Icons.swap_horiz_rounded,
                  title: '병동 담당 넘기기',
                  subtitle: ward.members.length > 1 ? null : '함께 보는 사람이 생긴 뒤에',
                  enabled: ward.members.length > 1,
                  trailing: const SettingsChevron(),
                  onTap: () =>
                      unawaited(WardLeaveSheet.handOver(context, of: keeper)),
                ),
              ],
            ],
          ),
        ),
        RowsHeading('함께 보는 사람', count: ward.members.length),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            WardPill(
              me.name,
              isMe: true,
              hint: '이름 고치기',
              onTap: () => unawaited(WardNameSheet.show(context, of: keeper)),
            ),
            for (final member in ward.others)
              WardPill(
                member.name,
                onTap: () => unawaited(
                  WardMemberSheet.show(context, member.id, of: keeper),
                ),
              ),
          ],
        ),
        if (me.isOwner && ward.members.length > 1)
          const RecordNote('내보내려면 이름 누르기'),
        const SizedBox(height: 4),
      ],
    );
  });
}
