import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/views/friend_list_view.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sharing_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Who sees what of me: friend by friend while they are few, and group by
/// group after that.
class RosterViewers extends StatefulWidget {
  const RosterViewers({super.key, required this.book, required this.scope});

  final FriendBook book;
  final FriendScope scope;

  @override
  State<RosterViewers> createState() => _RosterViewersState();
}

class _RosterViewersState extends State<RosterViewers> {
  final _service = Get.find<FriendService>();

  /// So many have a row each.
  static const _few = 6;

  /// So many groups, too.
  static const _groups = 4;
  bool _showsAll = false;

  @override
  void initState() {
    super.initState();
    unawaited(_service.loadProfile());
    unawaited(_service.links.loadDuty());
  }

  static String _seen(List<Friend> friends) {
    final all = {for (final friend in friends) friend.shares};
    return all.length == 1 ? FriendWords.sharing(all.single) : '사람마다 다름';
  }

  @override
  Widget build(BuildContext context) => Obx(() => _section(context));

  Widget _section(BuildContext context) {
    final book = widget.book;
    final scope = widget.scope;
    final friends = scope.friendsIn(book);
    final group = scope.groupId == null ? null : book.group(scope.groupId!);

    Widget several(String name, List<Friend> friends, {String? title}) => _row(
      face: const FriendFace.icon(Icons.group_rounded, size: 36),
      name: '$name · ${friends.length}명',
      note: _seen(friends),
      onTap: () => unawaited(
        SharingSheet.show(context, [
          for (final friend in friends) friend.id,
        ], title: title),
      ),
    );

    final groups = [
      for (final group in book.groups)
        if (FriendScope.group(group.id).friendsIn(book) case final members
            when members.isNotEmpty)
          (group, members),
    ];
    // One more fits in the place of the row that would show it.
    final hasMore = !_showsAll && groups.length > _groups + 1;

    final rows = <Widget>[
      if (friends.length <= _few)
        for (final friend in friends)
          _row(
            face: FriendFace(name: friend.name, size: 36),
            name: friend.name,
            note: FriendWords.sharing(friend.shares),
            onTap: () => unawaited(SharingSheet.show(context, [friend.id])),
          )
      else if (!scope.isEveryone)
        several(
          group?.name ?? '즐겨찾기',
          friends,
          title: group == null ? null : '‘${group.name}’ 그룹',
        )
      else ...[
        several('모든 친구', friends),
        for (final (group, members) in groups.take(
          hasMore ? _groups : groups.length,
        ))
          several(group.name, members, title: '‘${group.name}’ 그룹'),
        if (hasMore)
          _row(
            face: const FriendFace.icon(Icons.more_horiz_rounded, size: 36),
            name: '그룹 ${groups.length - _groups}개 더 보기',
            onTap: () => setState(() => _showsAll = true),
          ),
      ],
      if (friends.length > _few)
        _row(
          face: const FriendFace.icon(Icons.checklist_rounded, size: 36),
          name: '골라서 바꾸기',
          note: '여러 명을 한 번에',
          onTap: () => unawaited(FriendListView.open(picks: true)),
        ),
      if (_service.links.isOpen.value && scope.isEveryone)
        _row(
          face: const FriendFace.icon(Icons.link_rounded, size: 36),
          name: '링크로 보는 사람',
          note: _service.links.duty.value?.url == null
              ? '앱이 없는 사람에게도'
              : '주소를 아는 사람 누구나',
          onTap: () => unawaited(DutyLinkSheet.show(context)),
        ),
      if (scope.isEveryone)
        _row(
          face: const FriendFace.icon(Icons.badge_outlined, size: 36),
          name: '친구에게 보이는 내 이름',
          note: _service.profile.value?.name ?? '닉네임과 다른 이름 가능',
          onTap: () => unawaited(MyNameSheet.show(context)),
        ),
    ];
    return RecordSection(
      title: '내 근무를 보는 사람',
      padding: const EdgeInsets.fromLTRB(14, 6, 10, 14),
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Divider(
              height: 1,
              thickness: 1,
              indent: 48,
              color: context.colors.border,
            ),
          row,
        ],
        const RecordNote('개인 일정은 누구에게도 비공개'),
      ],
    );
  }

  Widget _row({
    required FriendFace face,
    required String name,
    String? note,
    required VoidCallback onTap,
  }) => FriendRow(
    face: face,
    name: name,
    note: note,
    trailing: note == null ? null : const SettingsChevron(),
    hint: note == null ? null : '보이는 것 바꾸기',
    onTap: onTap,
  );
}
