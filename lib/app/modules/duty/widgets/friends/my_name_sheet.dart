import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Changes the name friends see, which is not the account's nickname.
class MyNameSheet extends StatefulWidget {
  const MyNameSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const MyNameSheet());

  @override
  State<MyNameSheet> createState() => _MyNameSheetState();
}

class _MyNameSheetState extends State<MyNameSheet> {
  final _name = MyNameEditor();
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    unawaited(_name.load());
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isBusy = true);
    final isSaved = await _name.save();
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (!isSaved) return;
    Navigator.of(context).pop();
    AppUtils.showSnackBar('이제 이 이름으로 보여요');
  }

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '친구에게 보이는 이름',
    note: '닉네임과 따로예요. 친구들이 알아볼 이름을 적어 주세요',
    applyLabel: '저장',
    canApply: _name.text.trim().isNotEmpty,
    isBusy: _isBusy,
    onApply: () => unawaited(_save()),
    children: [
      MyNameField(_name, label: null),
      const RecordNote('이름을 바꿔도 친구에게 알림은 가지 않아요.'),
      const SizedBox(height: 8),
    ],
  );
}

/// What stands in the field for my name, wherever it is asked for.
class MyNameEditor extends TextEditingController {
  final _service = Get.find<FriendService>();
  bool _isDisposed = false;

  /// Fills in the name others see so far.
  Future<void> load() async {
    await _service.loadProfile();
    if (_isDisposed || text.isNotEmpty) return;
    text = _service.profile.value?.name ?? '';
  }

  /// Saves the name unless it is the chosen one already. Whether it is there
  /// now; if not, the person was told.
  Future<bool> save() async {
    final name = text.trim();
    final profile = _service.profile.value;
    if (profile != null && profile.isChosen && profile.name == name) {
      return true;
    }
    final result = await _service.saveMyName(name);
    if (result is RequestFail) {
      AppUtils.showSnackBar(
        result.serverFail?.message ?? '이름을 저장하지 못했어요. 잠시 뒤 다시 해 주세요',
      );
      return false;
    }
    return true;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

class MyNameField extends StatelessWidget {
  const MyNameField(this.editor, {super.key, this.label = '내 이름'});

  final MyNameEditor editor;

  /// Null where the title over it says it.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final field = DutyTextField(
      label: '친구에게 보이는 내 이름',
      controller: editor,
      maxLength: MyProfile.maxNameLength,
      hint: '예: 김듀잇',
    );
    return label == null ? field : LabeledField(label: label!, child: field);
  }
}
