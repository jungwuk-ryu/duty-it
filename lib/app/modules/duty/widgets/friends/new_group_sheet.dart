import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';

enum NewGroup { ward, friends, code }

/// Whom to look at together: those of one ward, or some of my friends.
class NewGroupSheet extends StatelessWidget {
  const NewGroupSheet({super.key});

  static Future<NewGroup?> show(BuildContext context) =>
      ConditionSheet.show<NewGroup>(context, (_) => const NewGroupSheet());

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '새 그룹',
    note: '누구와 함께 볼까요?',
    children: [
      SettingsCard(
        child: Column(
          children: [
            for (final (index, (choice, icon, title, note)) in const [
              (NewGroup.ward, WardHead.icon, '병동', '근무표 한 장으로 모두의 달력이 채워져요'),
              (
                NewGroup.friends,
                Icons.group_outlined,
                '친구',
                '자주 보는 친구끼리 묶어서 봐요',
              ),
              (
                NewGroup.code,
                Icons.vpn_key_outlined,
                '초대 코드로 들어가기',
                '이미 만든 병동이 있으면 코드만 넣어요',
              ),
            ].indexed) ...[
              if (index > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: SettingsTile.textInset,
                  color: context.colors.border,
                ),
              SettingsTile(
                icon: icon,
                title: title,
                subtitle: note,
                trailing: const SettingsChevron(),
                onTap: () => Navigator.of(context).pop(choice),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
    ],
  );
}
