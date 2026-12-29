import 'dart:async';

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_line.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/vault_settings_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Whether the diary can be read on other devices too, and the way to have it
/// so. For where [DiaryVault.isOffered].
class DiaryVaultRow extends StatelessWidget {
  const DiaryVaultRow(this.vault, {super.key, this.isApart = false});

  final DiaryVault vault;

  /// Whether it stands away from the diary, and has to say that it is about
  /// that.
  final bool isApart;

  static const _padding = EdgeInsets.fromLTRB(16, 14, 16, 14);

  void _begin(BuildContext context) =>
      unawaited(DiaryVaultSheet.show(context, vault));

  Future<void> _set(BuildContext context) async {
    // Where the pages are locked, so is what opens them.
    if (!await (DiaryLock.current?.open() ?? Future.value(true))) return;
    if (context.mounted) await VaultSettingsSheet.show(context, vault);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final count = vault.count.value;
    final unseen = vault.unseen.value;
    final status = vault.status.value;
    final (:title, :text, :label, :spoken, :onTap) = switch (status) {
      DiaryVaultStatus.closed => (
        title: switch (unseen) {
          _ when isApart => unseen == 0 ? '일지도 이어서 쓰기' : '잠긴 일지 $unseen장이 있어요',
          0 => '비밀번호를 넣으면 이어져요',
          1 => '비밀번호를 넣으면 열려요',
          _ => '비밀번호 하나로 모두 열려요',
        },
        text: isApart ? '비밀번호를 넣으면 여기서도 이어져요' : '정해 둔 비밀번호 그대로예요',
        label: unseen == 0 ? '넣기' : '열기',
        spoken: '일지 비밀번호 넣기',
        onTap: () => _begin(context),
      ),
      DiaryVaultStatus.open => (
        title: isApart ? '일지는 잠가서 보관해요' : '다른 기기에서도 보여요',
        text: vault.isWaiting
            ? '연결되면 잠가서 보내요'
            : count == 0
            ? '일지를 쓰면 잠가서 보관해요'
            : isApart
            ? '$count장 · 서버에는 잠긴 글자만 있어요'
            : '일지 $count장을 잠가서 보관하고 있어요',
        label: '설정',
        spoken: '다른 기기에서 보기 설정',
        onTap: () => unawaited(_set(context)),
      ),
      _ => (
        title: isApart ? '일지도 다른 기기에서 보기' : '다른 기기에서도 보기',
        text: '비밀번호로 잠가서 듀잇도 못 읽어요',
        label: '켜기',
        spoken: '다른 기기에서도 보기 켜기',
        onTap: () => _begin(context),
      ),
    };
    return Padding(
      padding: _padding,
      child: DiaryLine(
        mark: _Lock(isOpen: status == DiaryVaultStatus.open),
        title: title,
        text: text,
        button: RecordButton(label: label, spoken: spoken, onTap: onTap),
      ),
    );
  });
}

/// The padlock of the diary, as large as the icons of the other lines.
class _Lock extends StatelessWidget {
  const _Lock({required this.isOpen});

  final bool isOpen;

  @override
  Widget build(BuildContext context) {
    final lock = isOpen ? DecorItem.openLock : DecorItem.lock;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 36,
        child: Center(
          child: ItemPicture(
            lock,
            pose: ItemPose.day,
            unit: ItemPicture.unitFor(
              lock.shape(ItemPose.day),
              width: 32,
              height: 34,
              most: 23,
            ),
          ),
        ),
      ),
    );
  }
}
