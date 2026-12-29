import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_line.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/recovery_entry_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What is left to somebody who forgot the password of the diary.
class ForgottenSheet extends StatefulWidget {
  const ForgottenSheet(this.vault, {super.key});

  /// Completes with true once the diary is open on this device.
  static Future<bool?> show(BuildContext context, DiaryVault vault) =>
      ConditionSheet.show(context, (_) => ForgottenSheet(vault));

  final DiaryVault vault;

  @override
  State<ForgottenSheet> createState() => _ForgottenSheetState();
}

class _ForgottenSheetState extends State<ForgottenSheet> {
  /// The other devices that can read the diary. Null while nobody knows.
  List<SignedInDevice>? _open;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    final result = await Get.find<ApiClient>().getSignedInDevices();
    if (!mounted) return;
    if (result case RequestSuccess(:final data)) {
      setState(
        () => _open = [
          for (final device in data)
            if (device.hasDiaryOpen && !device.isCurrent) device,
        ],
      );
    }
  }

  Future<void> _useCode() async {
    final isOpen = await RecoveryEntrySheet.show(context, widget.vault);
    if (mounted && (isOpen ?? false)) Navigator.of(context).pop(true);
  }

  Future<void> _startAnew() async {
    final open = _open;
    final count = widget.vault.count.value;
    final navigator = Navigator.of(context);
    final isGone = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (context) => AccountDialog(
        title: '계정에 잠가 둔 일지${count > 0 ? ' $count장을' : '를'} 지울까요?',
        content: [
          '지운 일지는 되돌릴 수 없어요. 이 기기에 쓴 일지는 그대로 있어요.',
          switch (open) {
            // It would be wrong to promise that somebody has them.
            null => '다른 기기에 열려 있지 않다면 누구도 다시 볼 수 없어요.',
            [] => '열려 있는 기기가 없어서 누구도 다시 볼 수 없어요. 복구 코드를 한 번 더 찾아보세요.',
            [final device, ...] =>
              '${device.name}에 열려 있는 일지도 그대로 있어요. 새 비밀번호를 정하고 '
                  '거기에도 넣으면 다시 이어져요.',
          },
        ].join('\n\n'),
        actionText: '지우고 새로 시작하기',
        action: () async {
          final trouble = await widget.vault.turnOff();
          if (!context.mounted) return false;
          Navigator.of(context).pop(trouble == null);
          if (trouble != null) {
            AppUtils.showSnackBar(VaultWords.failed('지우지', trouble));
          }
          return true;
        },
      ),
    );
    // The sheet below asks for a new password then.
    if (mounted && (isGone ?? false)) navigator.pop(false);
  }

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '비밀번호를 잊었나요?',
    note: '듀잇도 몰라서 알려드릴 수는 없어요',
    children: [
      const SizedBox(height: 6),
      if (_open case [final device, ...]) ...[
        DiaryLine(
          mark: IconTile(
            device.isTablet ? Icons.tablet_rounded : Icons.smartphone_rounded,
          ),
          title: '${device.name}에는 일지가 열려 있어요',
          text:
              '그 기기의 ‘다른 기기에서도 보기’에서 비밀번호를 새로 정하면 '
              '여기서도 그 비밀번호로 열려요',
        ),
        const SizedBox(height: 8),
      ],
      RecordLink(
        icon: Icons.key_outlined,
        title: '복구 코드로 열기',
        note: '사진이나 종이에 남겨 둔 ${RecoveryCode.length}자예요',
        onTap: () => unawaited(_useCode()),
      ),
      RecordLink(
        icon: Icons.delete_outline_rounded,
        title: '잠긴 일지를 지우고 새로 시작하기',
        note: '이 기기에 쓴 일지는 그대로 있어요',
        onTap: () => unawaited(_startAnew()),
      ),
    ],
  );
}
