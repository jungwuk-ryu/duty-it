import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Those I blocked, each with a way to let them in again.
class BlockedPeopleSheet extends StatefulWidget {
  const BlockedPeopleSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const BlockedPeopleSheet());

  @override
  State<BlockedPeopleSheet> createState() => _BlockedPeopleSheetState();
}

class _BlockedPeopleSheetState extends State<BlockedPeopleSheet> {
  final _service = Get.find<FriendService>();

  /// Null until the server answers.
  List<BlockedPerson>? _people;
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    // Somebody blocked just now is one of them.
    await _service.undo.close();
    final result = await _service.api.getBlocked();
    if (!mounted) return;
    setState(() {
      _hasFailed = result is RequestFail;
      if (result is RequestSuccess<List<BlockedPerson>>) _people = result.data;
    });
  }

  void _retry() {
    setState(() => _hasFailed = false);
    unawaited(_load());
  }

  Future<void> _unblock(BlockedPerson person) async {
    final result = await _service.api.unblock(person.id);
    if (!mounted) return;
    if (result is RequestFail) {
      AppUtils.showSnackBar('풀지 못했어요. 잠시 뒤 다시 해 주세요');
      return;
    }
    setState(
      () => _people = [
        for (final other in _people!)
          if (other.id != person.id) other,
      ],
    );
    AppUtils.showSnackBar('${person.name}님을 차단에서 풀었어요');
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    return ConditionSheet(
      title: '차단한 사람',
      note: '풀어도 저절로 친구가 되지는 않아요',
      children: [
        if (_hasFailed && people == null)
          FriendRow(
            face: const FriendFace.icon(Icons.refresh_rounded),
            name: '불러오지 못했어요',
            note: '눌러서 다시 불러오기',
            onTap: _retry,
          )
        else if (people == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator.adaptive()),
          )
        else if (people.isEmpty)
          const RecordNote('차단한 사람이 없어요', top: 6),
        for (final person in people ?? const <BlockedPerson>[])
          Row(
            children: [
              Expanded(
                child: FriendRow(
                  face: FriendFace(name: person.name, id: person.id),
                  name: person.name,
                  note: '${DutyWords.date(person.blockedAt)}에 차단했어요',
                ),
              ),
              TextButton(
                onPressed: () => unawaited(_unblock(person)),
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.accent,
                  minimumSize: const Size(56, 44),
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text('풀기', semanticsLabel: '${person.name} 차단 풀기'),
              ),
            ],
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}
