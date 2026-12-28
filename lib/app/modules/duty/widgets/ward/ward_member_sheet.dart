import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/person_months.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Somebody of the ward: their month beside mine, becoming friends, and what
/// they may do in the ward.
class WardMemberSheet extends StatefulWidget {
  const WardMemberSheet({super.key, required this.id});

  static Future<void> show(BuildContext context, int id) =>
      ConditionSheet.show(context, (_) => WardMemberSheet(id: id));

  /// Their number as a member.
  final int id;

  @override
  State<WardMemberSheet> createState() => _WardMemberSheetState();
}

class _WardMemberSheetState extends State<WardMemberSheet> {
  final _service = Get.find<FriendService>();
  final _store = Get.find<DutyStore>();
  late final _keeper = _service.ward;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_service.loadProfile());
    // What they wrote in their calendar is there before the roster is.
    final now = Get.find<DutySpaceController>().readNow();
    unawaited(_keeper.loadMonth(DateTime.utc(now.year, now.month + 1)));
  }

  Future<void> _befriend(WardMember member) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    // They know me by my name in the roster, not by my nickname.
    if (_service.profile.value case final profile? when !profile.isChosen) {
      await _service.saveMyName(_keeper.ward!.me.name);
    }
    final result = await _keeper.befriend(member);
    if (!mounted) return;
    setState(() => _isBusy = false);
    // That it was sent, or that we are friends by now, shows by itself.
    if (result case RequestFail(:final serverFail)) {
      AppUtils.showSnackBar(
        serverFail?.message ?? '친구 요청을 보내지 못했어요. 잠시 뒤 다시 해 주세요',
      );
    }
  }

  Future<void> _takeBack(WardMember member) async {
    final request = _service.book.value.requests.sent
        .where((request) => request.id == member.friendRequestId)
        .firstOrNull;
    if (request == null) return unawaited(_service.refresh());
    final result = await _service.dropRequest(request);
    if (result is RequestFail) {
      AppUtils.showSnackBar('요청을 거두지 못했어요. 잠시 뒤 다시 해 주세요');
    }
    await _keeper.refresh();
  }

  void _remove(WardMember member) {
    Navigator.of(context).pop();
    _keeper.remove(member);
    AppUtils.showSnackBar(
      '${member.name}님을 내보냈어요',
      duration: UndoWindow.time,
      mainButton: SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          _service.undo.undo();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      final ward = _keeper.ward;
      final member = ward?.member(widget.id);
      if (ward == null || member == null) {
        return const ConditionSheet(
          title: '지금은 볼 수 없는 사람이에요',
          note: '병동에 있는 사람이 바뀌었어요',
          children: [SizedBox(height: 12)],
        );
      }
      final together = Together(
        now: now,
        roster: _store.roster.value,
        rosters: {member.id: _keeper.rosterOf(member.id)},
      );
      return ConditionSheet(
        leading: FriendFace(name: member.name, size: 48),
        title: member.name,
        note: member.isOwner
            ? '병동을 맡고 있어요'
            : member.isUploader && !ward.isOpenToUploads
            ? '근무표를 올려 주는 사람이에요'
            : null,
        children: [
          PersonMonths(
            id: member.id,
            name: member.name,
            together: together,
            emptyOf: (month) => TimeTogetherCard(
              title: '${month.month}월 근무를 아직 몰라요',
              note: '근무표가 올라오면 여기에 나와요',
              isFound: false,
            ),
          ),
          const SizedBox(height: 18),
          SettingsCard(
            child: Column(
              children: [
                _friendship(member),
                if (ward.me.isOwner && !ward.isOpenToUploads) ...[
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: SettingsTile.textInset,
                    color: context.colors.border,
                  ),
                  SettingsToggleTile(
                    icon: Icons.photo_camera_outlined,
                    title: '근무표 올리기 맡기기',
                    subtitle: '나 대신 올릴 수 있어요',
                    checked: member.isUploader,
                    onToggle: () async {
                      final result = await _keeper.setUploader(
                        member,
                        isUploader: !member.isUploader,
                      );
                      if (result is RequestFail) {
                        AppUtils.showSnackBar('바꾸지 못했어요. 잠시 뒤 다시 해 주세요');
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
          if (ward.me.isOwner)
            Center(
              child: TextButton(
                onPressed: () => _remove(member),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.muted,
                  minimumSize: const Size(48, 48),
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Text('병동에서 내보내기'),
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      );
    }),
  );

  Widget _friendship(WardMember member) {
    if (member.friendId case final friendId?) {
      return SettingsTile(
        icon: Icons.how_to_reg_outlined,
        title: '내 친구예요',
        subtitle: '약속을 잡고 달력에 겹쳐 볼 수 있어요',
        trailing: const SettingsChevron(),
        onTap: () => unawaited(FriendSheet.show(context, friendId)),
      );
    }
    if (member.friendRequestId != null) {
      return SettingsTile(
        icon: Icons.schedule_send_outlined,
        title: '친구 요청을 보냈어요',
        subtitle: '누르면 요청을 거둬요',
        onTap: () => unawaited(_takeBack(member)),
      );
    }
    final profile = _service.profile.value;
    return SettingsTile(
      icon: Icons.person_add_alt_outlined,
      title: '친구 되기',
      subtitle: profile == null || profile.isChosen
          ? '약속을 잡고 달력에 겹쳐 볼 수 있어요'
          : '‘${_keeper.ward!.me.name}’ 이름으로 요청해요',
      enabled: !_isBusy,
      onTap: () => unawaited(_befriend(member)),
    );
  }
}
