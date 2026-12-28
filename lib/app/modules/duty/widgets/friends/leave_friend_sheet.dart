import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Ends a friendship, blocks somebody, or reports them.
class LeaveFriendSheet extends StatefulWidget {
  const LeaveFriendSheet.of(Friend this.friend, {super.key}) : request = null;
  const LeaveFriendSheet.from(FriendRequest this.request, {super.key})
    : friend = null;

  /// Whether they are no friend any more.
  static Future<bool> show(BuildContext context, Friend friend) async =>
      await ConditionSheet.show<bool>(
        context,
        (_) => LeaveFriendSheet.of(friend),
      ) ??
      false;

  /// For somebody who asked to be a friend, and is not wanted near.
  static Future<void> showFor(BuildContext context, FriendRequest request) =>
      ConditionSheet.show<bool>(context, (_) => LeaveFriendSheet.from(request));

  final Friend? friend;
  final FriendRequest? request;

  String get _name => friend?.name ?? request!.name;

  @override
  State<LeaveFriendSheet> createState() => _LeaveFriendSheetState();
}

class _LeaveFriendSheetState extends State<LeaveFriendSheet> {
  final _service = Get.find<FriendService>();
  bool _isReporting = false;
  ReportReason? _reason;
  bool _isBusy = false;

  void _go(VoidCallback leave, String done) {
    Navigator.of(context).pop(true);
    leave();
    AppUtils.showSnackBar(
      done,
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

  Future<void> _report() async {
    setState(() => _isBusy = true);
    final result = await switch (widget.friend) {
      final friend? => _service.report(friend, _reason!),
      null => _service.reportRequest(widget.request!, _reason!),
    };
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (result is RequestFail) {
      AppUtils.showSnackBar('신고를 보내지 못했어요. 잠시 뒤 다시 해 주세요');
      return;
    }
    Navigator.of(context).pop(true);
    AppUtils.showSnackBar('신고하고 차단했어요. 24시간 안에 결과를 알려드려요');
  }

  /// Nothing is there yet that could be put back, so it goes at once.
  Future<void> _blockRequest(FriendRequest request) async {
    Navigator.of(context).pop(true);
    final result = await _service.blockRequest(request);
    AppUtils.showSnackBar(
      result is RequestFail
          ? '차단하지 못했어요. 잠시 뒤 다시 해 주세요'
          : '${request.name}님을 차단했어요',
    );
  }

  @override
  Widget build(BuildContext context) =>
      _isReporting ? _reasons() : _ways(context);

  Widget _ways(BuildContext context) => ConditionSheet(
    title: widget.friend == null ? '차단과 신고' : '친구 끊기와 차단',
    note: '어떤 걸 골라도 ${widget._name}님에게 알림은 가지 않아요',
    children: [
      SettingsCard(
        child: Column(
          children: [
            for (final (index, (icon, title, note, onTap)) in [
              if (widget.friend case final friend?)
                (
                  Icons.person_remove_outlined,
                  '친구 끊기',
                  '서로 근무가 안 보여요. 다시 친구할 수 있어요',
                  () => _go(
                    () => _service.endFriendship(friend),
                    '${friend.name}님과 친구를 끊었어요',
                  ),
                ),
              (
                Icons.block_rounded,
                '차단하기',
                '친구 요청도 약속도 보낼 수 없어요',
                () => switch (widget.friend) {
                  final friend? => _go(
                    () => _service.block(friend),
                    '${friend.name}님을 차단했어요',
                  ),
                  null => unawaited(_blockRequest(widget.request!)),
                },
              ),
              (
                Icons.flag_outlined,
                '신고하기',
                '불쾌한 이름이나 말을 듀잇이 확인해요',
                () => setState(() => _isReporting = true),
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
                trailing: icon == Icons.flag_outlined
                    ? const SettingsChevron()
                    : null,
                onTap: onTap,
              ),
            ],
          ],
        ),
      ),
      if (widget.friend != null)
        const RecordNote('내 캘린더에 저장한 약속은 그대로 남아요.', top: 14),
      const SizedBox(height: 8),
    ],
  );

  Widget _reasons() => ConditionSheet(
    title: '무엇이 불편했나요?',
    note: '듀잇이 확인하고 24시간 안에 알려드려요',
    applyLabel: '신고하고 차단하기',
    canApply: _reason != null,
    isBusy: _isBusy,
    onApply: () => unawaited(_report()),
    children: [
      for (final reason in ReportReason.values)
        ConditionOption(
          title: reason.label,
          isSelected: reason == _reason,
          onTap: () => setState(() => _reason = reason),
        ),
    ],
  );
}
