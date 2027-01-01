import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/group_sheet.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Which groups one or more friends are in.
class GroupPickSheet extends StatefulWidget {
  const GroupPickSheet({super.key, required this.ids});

  /// Whether anything was saved.
  static Future<bool> show(BuildContext context, List<int> ids) async {
    // Without any there is nothing to pick from.
    if (Get.find<FriendService>().book.value.groups.isEmpty) {
      return await GroupSheet.show(context, ids: ids) != null;
    }
    return await ConditionSheet.show<bool>(
          context,
          (_) => GroupPickSheet(ids: ids),
        ) ??
        false;
  }

  final List<int> ids;

  @override
  State<GroupPickSheet> createState() => _GroupPickSheetState();
}

class _GroupPickSheetState extends State<GroupPickSheet> {
  final _service = Get.find<FriendService>();

  /// The groups about to take all of them in, or to let all of them go.
  final _changes = <int, bool>{};
  bool _isBusy = false;

  bool _holdsAll(FriendGroup group) =>
      widget.ids.every(group.friendIds.contains);

  bool _isIn(FriendGroup group) => _changes[group.id] ?? _holdsAll(group);

  void _toggle(FriendGroup group) => setState(() {
    final next = !_isIn(group);
    next == _holdsAll(group)
        ? _changes.remove(group.id)
        : _changes[group.id] = next;
  });

  Future<void> _save() async {
    setState(() => _isBusy = true);
    var isRefused = false;
    for (final MapEntry(key: id, value: isIn) in {..._changes}.entries) {
      final group = _service.book.value.group(id);
      if (group == null) continue;
      final result = await _service.saveGroup(
        id: id,
        name: group.name,
        friendIds: isIn
            ? {...group.friendIds, ...widget.ids}
            : group.friendIds.toSet().difference(widget.ids.toSet()),
      );
      if (!mounted) return;
      result is RequestFail ? isRefused = true : _changes.remove(id);
    }
    if (isRefused) {
      setState(() => _isBusy = false);
      AppUtils.showSnackBar('저장하지 못했어요. 잠시 뒤 다시 해 주세요');
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<void> _make() async {
    final id = await GroupSheet.show(context, ids: widget.ids);
    if (id != null && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final book = _service.book.value;
    final only = widget.ids.length == 1 ? book.friend(widget.ids.single) : null;
    return ConditionSheet(
      title: only == null
          ? '${widget.ids.length}명을 어디에 넣을까요?'
          : '${only.name}님의 그룹',
      note: '여러 그룹에 넣을 수 있어요',
      applyLabel: '저장',
      canApply: _changes.isNotEmpty,
      isBusy: _isBusy,
      onApply: () => unawaited(_save()),
      children: [
        for (final group in book.groups)
          FriendRow(
            face: const FriendFace.icon(Icons.group_rounded),
            name: group.name,
            note: [
              '${group.friendIds.length}명',
              if (_partOf(group) case final count when count > 0)
                '$count명은 이미 있어요',
            ].join(' · '),
            isChecked: _isIn(group),
            onTap: () => _toggle(group),
          ),
        FriendRow(
          face: const FriendFace.icon(Icons.add_rounded),
          name: '새 그룹 만들기',
          onTap: () => unawaited(_make()),
        ),
      ],
    );
  });

  /// How many of them are in [group] while others are not.
  int _partOf(FriendGroup group) =>
      _holdsAll(group) ? 0 : widget.ids.where(group.friendIds.contains).length;
}
