import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';

enum NewGroup { friends, ward, code }

/// Whom to look at together: some of my friends, as many groups of them as I
/// like, or those of my one ward.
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
              (
                NewGroup.friends,
                Icons.group_outlined,
                '친구',
                '각자 쓴 근무표를 모아서 봐요',
              ),
              (NewGroup.ward, WardHead.icon, '병동', '근무표 한 장을 다 같이 써요'),
              (NewGroup.code, Icons.vpn_key_outlined, '병동 초대 코드 넣기', null),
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
