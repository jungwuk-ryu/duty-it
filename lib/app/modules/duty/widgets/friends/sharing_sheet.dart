import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What friends are shown of me, each part by itself. A change holds at once.
class SharingSheet extends StatelessWidget {
  const SharingSheet({super.key, required this.ids, this.title});

  /// For the friends [ids], together called [title] when they are a group.
  static Future<void> show(
    BuildContext context,
    List<int> ids, {
    String? title,
  }) =>
      ConditionSheet.show(context, (_) => SharingSheet(ids: ids, title: title));

  final List<int> ids;
  final String? title;

  static const _notes = {
    SharePart.duty: '데이, 이브닝, 나이트와 시각',
    SharePart.daysOff: '오프와 휴가. 종류는 안 보여요',
    SharePart.sleep: '나이트 뒤 자는 때',
    SharePart.status: '근무 중, 쉬는 중만',
  };

  static const _icons = {
    SharePart.duty: Icons.badge_outlined,
    SharePart.daysOff: Icons.weekend_outlined,
    SharePart.sleep: Icons.bedtime_outlined,
    SharePart.status: Icons.schedule_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final service = Get.find<FriendService>();
    return Obx(() {
      final book = service.book.value;
      final friends = [
        for (final id in ids)
          if (book.friend(id) case final friend?) friend,
      ];
      final only = friends.length == 1 ? friends.single : null;
      return ConditionSheet(
        title: switch (title) {
          final title? => '$title에게 보이는 것',
          _ when only != null => '${only.name}님에게 보이는 것',
          _ => '${friends.length}명에게 보이는 것',
        },
        note: '바꾸면 바로 적용돼요. 알림은 가지 않아요',
        children: [
          SettingsCard(
            child: Column(
              children: [
                for (final part in SharePart.values) ...[
                  _PartTile(
                    icon: _icons[part]!,
                    title: part.label,
                    note: _notes[part]!,
                    friends: friends,
                    part: part,
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: context.colors.border,
                  ),
                ],
                SettingsTile(
                  icon: Icons.lock_outline_rounded,
                  title: '개인 일정',
                  subtitle: '약속, 메모, 기기 캘린더',
                  trailing: Text(
                    '항상 숨김',
                    style: TextStyle(
                      color: context.colors.muted,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (only != null)
            Semantics(
              liveRegion: true,
              child: RecordNote(_howItLooks(only), top: 14),
            ),
          const SizedBox(height: 8),
        ],
      );
    });
  }

  /// What the friend finds on their screen now, by the example of tomorrow.
  static String _howItLooks(Friend friend) {
    final shares = friend.shares;
    final name = '${friend.name}님';
    if (shares.parts.isEmpty) return '$name은 내 근무를 볼 수 없어요.';
    final today = AppUtils.calendarDay(
      Get.find<DutySpaceController>().readNow(),
    );
    final day = DutyRoster.dayAfter(today);
    final type = Get.find<DutyStore>().roster.value.typeOn(day);
    return [
      shares.hidesRoster
          ? '$name은 근무표를 볼 수 없어요.'
          : '$name 화면에서 내일(${day.day}일)은 ${_seenAs(type, shares)} 보여요.',
      if (shares.shows(SharePart.status)) '지금 근무 중인지, 쉬는 중인지도 알 수 있어요.',
      if (shares.shows(SharePart.sleep)) '나이트 뒤 자는 시간도 알 수 있어요.',
    ].join(' ');
  }

  static String _seenAs(DutyType? type, Sharing shares) {
    final seen = switch (type) {
      null => '빈칸',
      _ when !shares.shows(type.isOff ? SharePart.daysOff : SharePart.duty) =>
        '빈칸',
      _ when type.isOff => type.kind == DutyKind.leave ? '휴가' : '쉬는 날',
      _ => [
        type.name,
        if (type.hasTimes) '${DutyWords.clock(type.startMinute!)} 시작',
      ].join(' '),
    };
    return '$seen${KoreanParticle.by(seen)}';
  }
}

/// Shows one part to all of [friends], or to none of them.
class _PartTile extends StatelessWidget {
  const _PartTile({
    required this.icon,
    required this.title,
    required this.note,
    required this.friends,
    required this.part,
  });

  final IconData icon;
  final String title;
  final String note;
  final List<Friend> friends;
  final SharePart part;

  @override
  Widget build(BuildContext context) {
    final seeing = friends.where((friend) => friend.shares.shows(part)).length;
    final isMixed = seeing > 0 && seeing < friends.length;
    return SettingsToggleTile(
      icon: icon,
      title: title,
      subtitle: isMixed ? '지금은 $seeing명만 볼 수 있어요' : note,
      checked: seeing == friends.length && seeing > 0,
      onToggle: () async {
        final result = await Get.find<FriendService>().setSharing(
          [for (final friend in friends) friend.id],
          part,
          isShown: seeing < friends.length,
        );
        if (result is RequestFail) {
          AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
        }
      },
    );
  }
}
