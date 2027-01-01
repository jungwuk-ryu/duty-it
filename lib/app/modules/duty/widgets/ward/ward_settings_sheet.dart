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
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What the ward sees of me and tells me, and, for whoever looks after it, who
/// may come in and upload rosters. A change holds at once.
class WardSettingsSheet extends StatelessWidget {
  const WardSettingsSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const WardSettingsSheet());

  static Future<void> _save(Future<RequestResult<MyWard>> saving) async {
    if (await saving is RequestFail) {
      AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
    }
  }

  Future<void> _leave(BuildContext context) async {
    final isOut = await WardLeaveSheet.show(context);
    if (isOut && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final keeper = Get.find<FriendService>().ward;
    final ward = keeper.ward;
    if (ward == null) {
      return const ConditionSheet(
        title: '지금은 병동에 들어가 있지 않아요',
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
        if (me.isOwner)
          '내가 맡고 있어요'
        else if (owner != null)
          '${owner.name}님이 맡고 있어요',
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
              onTap: () => unawaited(WardInviteSheet.show(context)),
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
                subtitle: '근무표가 올라오면 바로 알려줘요',
                checked: me.hearsOfRosters,
                onToggle: () => _save(
                  keeper.saveMembership(hearsOfRosters: !me.hearsOfRosters),
                ),
              ),
              divider,
              SettingsTile(
                icon: Icons.badge_outlined,
                title: '근무표에 적힌 내 이름',
                subtitle: ward.months.isEmpty
                    ? '${me.name} · 근무표가 올라오면 찾아요'
                    : me.isInRoster
                    ? me.name
                    : '${me.name} · 근무표에 없어요',
                // There is nothing yet to look another name up in.
                trailing: ward.months.isEmpty ? null : const SettingsChevron(),
                onTap: ward.months.isEmpty
                    ? null
                    : () => unawaited(WardNameSheet.show(context)),
              ),
              if (me.isOwner) ...[
                divider,
                SettingsToggleTile(
                  icon: Icons.how_to_reg_outlined,
                  title: '들어올 때 내가 확인하기',
                  subtitle: '모르는 사람은 들어오지 못해요',
                  checked: ward.asksFirst,
                  onToggle: () =>
                      _save(keeper.saveRules(asksFirst: !ward.asksFirst)),
                ),
                divider,
                SettingsToggleTile(
                  icon: Icons.photo_camera_outlined,
                  title: '누구나 근무표 올리기',
                  subtitle: ward.isOpenToUploads
                      ? '끄면 나와 맡긴 사람만 올려요'
                      : '지금은 나와 맡긴 사람만 올려요',
                  checked: ward.isOpenToUploads,
                  onToggle: () => _save(
                    keeper.saveRules(isOpenToUploads: !ward.isOpenToUploads),
                  ),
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
            WardPill(me.name, isMe: true),
            for (final member in ward.others)
              WardPill(
                member.name,
                onTap: () =>
                    unawaited(WardMemberSheet.show(context, member.id)),
              ),
          ],
        ),
        if (me.isOwner && ward.members.length > 1)
          const RecordNote('퇴사하거나 부서를 옮긴 사람은 이름을 눌러 내보내요.'),
        const SizedBox(height: 4),
      ],
    );
  });
}
