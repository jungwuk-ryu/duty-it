import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/send_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The ways to become friends, with my code in front for somebody who stands
/// beside me.
class AddFriendSheet extends StatefulWidget {
  const AddFriendSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const AddFriendSheet());

  @override
  State<AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<AddFriendSheet> {
  final _service = Get.find<FriendService>();
  late final WhileShown _looking;

  /// Whoever is a friend and not among them scanned my code just now.
  late final Set<int> _before;

  /// Soon enough for two who wait for it together.
  static const _lookEvery = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    _before = {for (final friend in _service.book.value.friends) friend.id};
    unawaited(_service.loadProfile());
    unawaited(_service.room.look());
    unawaited(_service.links.renewCode());
    _looking = WhileShown(_lookEvery, _look);
  }

  bool _isLooking = false;

  /// Keeps the code fresh, and sees who scanned it.
  Future<void> _look() async {
    if (_isLooking || !_service.links.isOpen.value) return;
    _isLooking = true;
    await _service.links.renewCode();
    final count = _service.book.value.friends.length;
    await _service.lookForNew();
    if (_service.book.value.friends.length > count) {
      unawaited(HapticFeedback.mediumImpact());
    }
    _isLooking = false;
  }

  @override
  void dispose() {
    _looking.dispose();
    super.dispose();
  }

  /// The next sheet takes this one's place.
  void _go(Future<void> Function(BuildContext context) open) {
    final navigator = Navigator.of(context)..pop();
    unawaited(open(navigator.context));
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final came = [
      for (final friend in _service.book.value.friends)
        if (!_before.contains(friend.id)) friend,
    ];
    if (came.isNotEmpty) {
      return FriendsMade(
        names: [for (final friend in came) friend.name],
        friendIds: [for (final friend in came) friend.id],
        onDone: Navigator.of(context).pop,
      );
    }
    final room = _service.room.room.value;
    final isInRoom = room?.status == FriendRoomStatus.open;
    final hasLinks = _service.links.isOpen.value;
    final myName = _service.profile.value?.name;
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
      if (hasLinks)
        SettingsTile(
          icon: Icons.link_rounded,
          title: '링크 보내기',
          subtitle: '멀리 있는 친구와 이어져요',
          trailing: const SettingsChevron(),
          onTap: () => _go(SendLinkSheet.show),
        ),
      SettingsTile(
        icon: Icons.badge_outlined,
        title: '친구에게 보이는 이름',
        subtitle: myName ?? '닉네임과 다르게 정할 수 있어요',
        trailing: const SettingsChevron(),
        onTap: () => unawaited(MyNameSheet.show(context)),
      ),
    ];
    return ConditionSheet(
      title: '친구 추가',
      note: '처음엔 근무와 쉬는 날만 서로 보여요',
      children: [
        if (hasLinks) ...[
          _MyCode(url: _service.links.code.value?.url, name: myName),
          const SizedBox(height: 14),
        ],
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

/// What the camera of a friend beside me reads.
class _MyCode extends StatelessWidget {
  const _MyCode({required this.url, required this.name});

  /// Null while there is none to scan.
  final String? url;
  final String? name;

  static const _size = 188.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          if (url case final url?)
            QrView(url, label: '내 친구 추가 QR', size: _size)
          else
            SizedBox.square(
              dimension: _size,
              child: Icon(
                Icons.qr_code_2_rounded,
                size: 72,
                color: colors.disabled,
              ),
            ),
          if (name case final name?) ...[
            const SizedBox(height: 12),
            Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 2),
          Text(
            url == null ? 'QR을 준비하고 있어요' : '친구 휴대폰의 카메라로 비추면 바로 친구가 돼요',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
