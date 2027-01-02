import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_upload.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What can be done with a roster that was uploaded: put in another, or take
/// it away.
class WardRosterSheet extends StatelessWidget {
  const WardRosterSheet(
    this.keeper, {
    super.key,
    required this.month,
    required this.canUpload,
    required this.canDelete,
  });

  /// Of the ward that is looked at.
  static Future<void> show(
    BuildContext context,
    DateTime month, {
    required bool canUpload,
    required bool canDelete,
  }) {
    final keeper = Get.find<FriendService>().ward;
    return ConditionSheet.show(
      context,
      (_) => WardRosterSheet(
        keeper,
        month: month,
        canUpload: canUpload,
        canDelete: canDelete,
      ),
    );
  }

  final WardKeeper keeper;
  final DateTime month;
  final bool canUpload;
  final bool canDelete;

  Future<void> _delete(BuildContext context) => showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .32),
    builder: (dialog) => AccountDialog(
      title: '${month.month}월 근무표를 지울까요?',
      content: '모두의 달력에서 이 근무표로 채운 근무가 사라져요. 직접 고친 날은 그대로예요.',
      actionText: '지우기',
      action: () async {
        final result = await keeper.deleteRoster(month);
        if (result is RequestFail) {
          AppUtils.showSnackBar(
            WardWords.problem(result, '지우지 못했어요. 잠시 뒤 다시 해 주세요'),
          );
          return false;
        }
        if (dialog.mounted) Navigator.of(dialog).pop();
        if (context.mounted) Navigator.of(context).pop();
        AppUtils.showSnackBar('${month.month}월 근무표를 지웠어요');
        return true;
      },
    ),
  );

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '${month.month}월 근무표',
    children: [
      SettingsCard(
        child: Column(
          children: [
            if (canUpload)
              SettingsTile(
                icon: Icons.photo_camera_outlined,
                title: '다시 올리기',
                subtitle: '모두의 달력에 반영',
                trailing: const SettingsChevron(),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(uploadWardRoster(month, of: keeper));
                },
              ),
            if (canUpload && canDelete)
              Divider(
                height: 1,
                thickness: 1,
                indent: SettingsTile.textInset,
                color: context.colors.border,
              ),
            if (canDelete)
              SettingsTile(
                icon: Icons.delete_outline_rounded,
                title: '지우기',
                subtitle: '모두의 달력에서 제거',
                onTap: () => unawaited(_delete(context)),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
    ],
  );
}
