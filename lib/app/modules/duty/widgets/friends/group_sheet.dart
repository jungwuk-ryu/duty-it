import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Puts friends together under a name, or changes a group there is.
class GroupSheet extends StatefulWidget {
  const GroupSheet({super.key, this.group, this.ids = const []});

  /// The number of the group that was saved, null when none was.
  static Future<int?> show(
    BuildContext context, {
    FriendGroup? group,
    Iterable<int> ids = const [],
  }) => ConditionSheet.show<int>(
    context,
    (_) => GroupSheet(group: group, ids: ids),
  );

  final FriendGroup? group;

  /// Those already picked for a new one.
  final Iterable<int> ids;

  @override
  State<GroupSheet> createState() => _GroupSheetState();
}

class _GroupSheetState extends State<GroupSheet> {
  final _service = Get.find<FriendService>();
  late final _name = TextEditingController(text: widget.group?.name);
  final _search = TextEditingController();
  late final _picked = {...?widget.group?.friendIds, ...widget.ids};

  /// Those picked from the start stand first, and do not move while one goes
  /// through the list.
  late final _first = {..._picked};
  bool _isBusy = false;

  /// So many can be looked over without searching.
  static const _few = 12;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _search.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isBusy = true);
    final result = await _service.saveGroup(
      id: widget.group?.id,
      name: _name.text.trim(),
      friendIds: _picked,
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (result is RequestSuccess<FriendGroup>) {
      Navigator.of(context).pop(result.data.id);
      return;
    }
    AppUtils.showSnackBar(
      (result as RequestFail).serverFail?.message ?? '저장하지 못했어요. 잠시 뒤 다시 해 주세요',
    );
  }

  Future<void> _delete(FriendGroup group) => showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .32),
    builder: (dialog) => AccountDialog(
      title: '‘${group.name}’ 그룹을 지울까요?',
      content: '친구는 그대로 남아요.',
      actionText: '지우기',
      action: () async {
        final result = await _service.deleteGroup(group.id);
        if (result is RequestFail) {
          AppUtils.showSnackBar('지우지 못했어요. 잠시 뒤 다시 해 주세요');
          return false;
        }
        if (dialog.mounted) Navigator.of(dialog).pop();
        if (mounted) Navigator.of(context).pop();
        AppUtils.showSnackBar('그룹을 지웠어요');
        return true;
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Obx(() {
    final book = _service.book.value;
    final isMany = book.friends.length > _few;
    final query = _search.text;
    final friends = [
      for (final isFirst in [true, false])
        for (final friend in book.friends)
          if (_first.contains(friend.id) == isFirst &&
              HangulSearch.finds(query, friend.name))
            friend,
    ];
    final group = widget.group;
    final isNamed = _name.text.trim().isNotEmpty;
    final count = _picked.length;
    return ConditionSheet(
      title: group == null ? '친구 그룹 만들기' : '그룹 고치기',
      note: '이름은 나만 봐요. 한 친구를 여러 그룹에 넣을 수 있어요',
      isBusy: _isBusy,
      canApply: isNamed && count > 0,
      applyLabel: !isNamed
          ? '이름을 적어 주세요'
          : count == 0
          ? '친구를 골라 주세요'
          : group == null
          ? '그룹 만들기 · $count명'
          : '저장 · $count명',
      onApply: () => unawaited(_save()),
      footer: group == null
          ? null
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: DutyCardButton(
                icon: Icons.delete_outline_rounded,
                label: '그룹 지우기',
                onTap: () => unawaited(_delete(group)),
              ),
            ),
      rowCount: friends.length,
      rowBuilder: (context, index) {
        final friend = friends[index];
        return FriendRow(
          face: FriendFace(name: friend.name, id: friend.id),
          name: friend.name,
          isChecked: _picked.contains(friend.id),
          onTap: () => setState(
            () => _picked.contains(friend.id)
                ? _picked.remove(friend.id)
                : _picked.add(friend.id),
          ),
        );
      },
      children: [
        LabeledField(
          label: '이름',
          child: DutyTextField(
            label: '그룹 이름',
            controller: _name,
            maxLength: FriendGroup.maxNameLength,
            hint: '예: 스터디, 여행',
          ),
        ),
        if (isMany) ...[
          const SizedBox(height: 14),
          HomeSearchBar(
            controller: _search,
            hintText: '이름이나 초성으로 찾기',
            filled: true,
          ),
        ],
        if (friends.isNotEmpty)
          RowsHeading('누구를 넣을까요', count: isMany ? friends.length : null)
        else
          RecordNote('‘$query’ 친구를 못 찾았어요', top: 18),
      ],
    );
  });
}
