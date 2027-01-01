import 'dart:async';

import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/account/widgets/signed_in_devices.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/new_password.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/recovery_code_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/secret_field.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/marked_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Where the locked diary can be read, and what opens it. For a device on which
/// it is open.
class VaultSettingsSheet extends StatefulWidget {
  const VaultSettingsSheet(this.vault, {super.key});

  static Future<void> show(BuildContext context, DiaryVault vault) =>
      ConditionSheet.show(context, (_) => VaultSettingsSheet(vault));

  final DiaryVault vault;

  @override
  State<VaultSettingsSheet> createState() => _VaultSettingsSheetState();
}

class _VaultSettingsSheetState extends State<VaultSettingsSheet> {
  DiaryVault get _vault => widget.vault;

  /// Another device may lock it, or take it out of the account, meanwhile.
  late final Worker _closing;

  @override
  void initState() {
    super.initState();
    _closing = ever(_vault.status, (_) => _leaveIfClosed());
  }

  @override
  void dispose() {
    _closing.dispose();
    super.dispose();
  }

  /// Whoever finds the phone unlocked is not to take the diary over.
  Future<bool> _isOwner() async =>
      await (DiaryLock.current?.askForOwner() ?? Future.value(true)) && mounted;

  /// Closes the sheet where the diary is not open here any more.
  void _leaveIfClosed() {
    if (!mounted || _vault.status.value == DiaryVaultStatus.open) return;
    // What lies above has its own say first.
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
  }

  Future<void> _changePassword() async {
    if (!await _isOwner() || !mounted) return;
    final isDone = await ConditionSheet.show<bool>(
      context,
      (context) => NewPassword(
        title: '새 비밀번호를 정해 주세요',
        note: '지금 비밀번호로는 더 이상 열리지 않아요',
        applyLabel: '바꾸기',
        isAmong: _vault.goesAlong,
        count: _vault.count.value,
        isThere: true,
        onChosen: (password) async {
          final trouble = await _vault.changeKeys(password: password);
          if (trouble != null) return VaultWords.failed('바꾸지', trouble);
          TextInput.finishAutofillContext();
          if (context.mounted) Navigator.of(context).pop(true);
          return null;
        },
      ),
    );
    if (isDone ?? false) {
      AppUtils.showSnackBar('비밀번호를 바꿨어요 · 열려 있는 기기는 그대로 열려요');
    }
    _leaveIfClosed();
  }

  Future<void> _renewCode() async {
    if (!await _isOwner() || !mounted) return;
    final code = RecoveryCode.make();
    final outcome = await RecoveryCodeSheet.show(
      context,
      code: code,
      isFirst: false,
      onKept: () => _vault.changeKeys(code: code),
    );
    switch (outcome) {
      case (trouble: null):
        AppUtils.showSnackBar('복구 코드를 바꿨어요 · 전에 받은 코드는 버려도 돼요');
      case (trouble: final trouble?):
        AppUtils.showSnackBar(VaultWords.failed('바꾸지', trouble));
      case null:
        break;
    }
    _leaveIfClosed();
  }

  /// Has the pages of another account go to this one, too.
  Future<void> _takeAlong(int count) async {
    if (!await _isOwner() || !mounted) return;
    switch (await _vault.takeAlong()) {
      case null:
        AppUtils.showSnackBar('일지 $count장도 잠가서 보관했어요');
      case DiaryTrouble.unreachable:
        AppUtils.showSnackBar('연결되면 일지 $count장도 잠가서 보내요');
      // That is told of already.
      case DiaryTrouble.locked || DiaryTrouble.changed:
        break;
      case final trouble:
        AppUtils.showSnackBar(VaultWords.failed('보관하지', trouble));
    }
  }

  Future<bool> _lock(SignedInDevice device) async {
    final isLocked = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (dialog) => AccountDialog(
        title: '${device.name}의 일지를 잠글까요?',
        content:
            '거기서는 비밀번호를 다시 넣어야 새로 쓴 일지가 이어져요. '
            '이미 받아 둔 일지는 그 기기에 남아 있어요.',
        actionText: '잠그기',
        action: () async {
          final trouble = await _vault.lockDevice(device.id);
          if (trouble != null) {
            AppUtils.showSnackBar(VaultWords.failed('잠그지', trouble));
            return false;
          }
          if (dialog.mounted) Navigator.of(dialog).pop(true);
          return true;
        },
      ),
    );
    if (isLocked ?? false) {
      AppUtils.showSnackBar('${device.name}의 일지를 잠갔어요');
      return true;
    }
    return false;
  }

  Future<void> _turnOff() async {
    if (!await _isOwner() || !mounted) return;
    final isOff = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (dialog) => AccountDialog(
        title: '다른 기기에서 그만 볼까요?',
        content:
            '계정에 잠가 둔 일지를 모두 지워요. 지운 것은 되돌릴 수 없지만, '
            '일지는 이 기기와 이미 열어 둔 기기에 그대로 있어요.',
        actionText: '그만 보기',
        action: () async {
          final trouble = await _vault.turnOff();
          if (trouble != null && trouble != DiaryTrouble.changed) {
            AppUtils.showSnackBar(VaultWords.failed('지우지', trouble));
            return false;
          }
          if (dialog.mounted) Navigator.of(dialog).pop(trouble == null);
          return true;
        },
      ),
    );
    if (isOff ?? false) AppUtils.showSnackBar('이제 일지는 이 기기에만 있어요');
    _leaveIfClosed();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final count = _vault.count.value;
    return ConditionSheet(
      title: '다른 기기에서도 보기',
      note: _vault.isWaiting
          ? '연결되면 기다리는 일지를 잠가서 보내요'
          : switch (count) {
              0 => '일지를 쓰면 잠가서 보관해요',
              1 => '일지 1장을 잠가 뒀어요',
              _ => '일지 $count장을 비밀번호 하나로 잠가 뒀어요',
            },
      children: [
        const SizedBox(height: 6),
        SignedInDevices.ofDiary(onLockDiary: _lock),
        const SizedBox(height: 24),
        SettingsGroup(
          title: '일지를 여는 방법',
          children: [
            SettingsTile(
              icon: Icons.lock_outline_rounded,
              title: '비밀번호 바꾸기',
              subtitle: '모든 일지에 한꺼번에 바뀌어요',
              trailing: const SettingsChevron(),
              onTap: () => unawaited(_changePassword()),
            ),
            SettingsTile(
              icon: Icons.key_outlined,
              title: '복구 코드 새로 만들기',
              subtitle: '전에 받은 코드는 못 쓰게 돼요',
              trailing: const SettingsChevron(),
              onTap: () => unawaited(_renewCode()),
            ),
          ],
        ),
        if (_vault.apart.value case final apart when apart > 0) ...[
          const SizedBox(height: 18),
          MarkedLine(
            mark: const IconTile(Icons.phonelink_lock_rounded),
            title: '다른 계정에서 쓴 일지 $apart장',
            text: '이 기기에만 있어요',
            button: RecordButton(
              label: '함께 보관',
              spoken: '다른 계정에서 쓴 일지도 함께 보관하기',
              onTap: () => unawaited(_takeAlong(apart)),
            ),
          ),
        ],
        const RecordNote(
          '듀잇 서버가 아는 건 일지가 몇 장인지와 언제 저장했는지뿐이에요. '
          '날짜와 글, 기분, 사진은 모두 잠겨 있어요.',
          top: 14,
        ),
        const SizedBox(height: 4),
        Center(
          child: SecretLink(
            '다른 기기에서 그만 보기',
            onTap: () => unawaited(_turnOff()),
          ),
        ),
      ],
    );
  });
}
