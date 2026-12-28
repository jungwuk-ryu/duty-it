import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The ways to become friends.
class AddFriendSheet extends StatefulWidget {
  const AddFriendSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const AddFriendSheet());

  @override
  State<AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<AddFriendSheet> {
  final _service = Get.find<FriendService>();

  @override
  void initState() {
    super.initState();
    unawaited(_service.loadProfile());
    unawaited(_service.room.look());
  }

  /// The next sheet takes this one's place.
  void _go(Future<void> Function(BuildContext context) open) {
    final navigator = Navigator.of(context)..pop();
    unawaited(open(navigator.context));
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final room = _service.room.room.value;
    final isInRoom = room?.status == FriendRoomStatus.open;
    final tiles = [
      if (isInRoom)
        SettingsTile(
          icon: Icons.meeting_room_outlined,
          title: '‘${room!.name}’ 방이 열려 있어요',
          subtitle: '${room.members.length}명이 들어와 있어요',
          trailing: const SettingsChevron(),
          onTap: () => _go(FriendRoomSheet.show),
        )
      else ...[
        SettingsTile(
          icon: Icons.campaign_outlined,
          title: '번호 불러주기',
          subtitle: '네 자리만 불러주면 모두 친구가 돼요',
          trailing: const SettingsChevron(),
          onTap: () => _go(FriendRoomSheet.show),
        ),
        SettingsTile(
          icon: Icons.dialpad_rounded,
          title: '불러준 번호 넣기',
          subtitle: '옆 사람이 연 방에 들어가요',
          trailing: const SettingsChevron(),
          onTap: () =>
              _go((context) => FriendRoomSheet.show(context, joins: true)),
        ),
      ],
      SettingsTile(
        icon: Icons.badge_outlined,
        title: '친구에게 보이는 이름',
        subtitle: _service.profile.value?.name ?? '닉네임과 다르게 정할 수 있어요',
        trailing: const SettingsChevron(),
        onTap: () => unawaited(MyNameSheet.show(context)),
      ),
    ];
    return ConditionSheet(
      title: '친구 추가',
      note: '처음엔 근무와 쉬는 날만 서로 보여요',
      children: [
        SettingsCard(
          child: Column(
            children: [
              for (final (index, tile) in tiles.indexed) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: context.colors.border,
                  ),
                tile,
              ],
            ],
          ),
        ),
        const RecordNote(
          '개인 일정은 누구에게도 보이지 않아요. 보이는 것은 친구마다 바꿀 수 있어요.',
          top: 14,
        ),
        const SizedBox(height: 8),
      ],
    );
  });
}
