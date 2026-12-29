import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/account/widgets/signed_in_devices.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_row.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_merge_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/sync/duty_sync_words.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Where the roster is kept: what goes to the account, what never leaves this
/// device, and which devices show it.
class DutySyncSheet extends StatelessWidget {
  const DutySyncSheet({super.key});

  static Future<void> show(BuildContext context) =>
      // The one thing to do comes first.
      DutySyncService.current?.status.value == DutySyncStatus.undecided
      ? DutyMergeSheet.show(context)
      : ConditionSheet.show(context, (_) => const DutySyncSheet());

  @override
  Widget build(BuildContext context) {
    final sync = DutySyncService.current!;
    return Obx(() {
      final status = sync.status.value;
      final isGuest = status == DutySyncStatus.phoneOnly;
      final diary = DiaryBook.current?.role;
      final vault = DiaryVault.current;
      return ConditionSheet(
        title: isGuest ? '로그인하면 계정에도 저장해요' : '저장과 동기화',
        note: isGuest
            ? '폰을 바꿔도, 태블릿에서 열어도 그대로 이어져요'
            : DutySyncWords.status(status, sync.unsent.value),
        applyLabel: isGuest ? '로그인하기' : '근무표 합치기',
        onApply: switch (status) {
          DutySyncStatus.phoneOnly => () {
            Navigator.of(context).pop();
            Get.toNamed(Routes.LOGIN);
          },
          DutySyncStatus.undecided => () {
            Navigator.of(context).pop();
            unawaited(DutyMergeSheet.show(Get.context!));
          },
          _ => null,
        },
        children: [
          if (status == DutySyncStatus.waiting) ...[
            const _Line('근무표는 이 기기에 그대로 있어요. 연결되면 바로 보내요.'),
            const SizedBox(height: 12),
          ],
          _Places(
            diary: diary,
            isDiaryInAccount: vault?.status.value == DiaryVaultStatus.open,
          ),
          if (!isGuest) ...[
            if (diary != null && vault != null && vault.isOffered) ...[
              const SizedBox(height: 10),
              _Box(child: DiaryVaultRow(vault, isApart: true)),
            ],
            const SizedBox(height: 24),
            const SignedInDevices(),
          ],
          const SizedBox(height: 12),
        ],
      );
    });
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    AppUtils.keepWords(text),
    semanticsLabel: text,
    style: TextStyle(
      color: context.colors.secondaryText,
      fontSize: 14,
      height: 1.5,
    ),
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.child, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(18),
    ),
    child: child,
  );
}

/// What is kept where, side by side.
class _Places extends StatelessWidget {
  const _Places({required this.diary, required this.isDiaryInAccount});

  /// Whose diary there is, if anybody's.
  final DiaryRole? diary;
  final bool isDiaryInAccount;

  @override
  Widget build(BuildContext context) {
    final diary = this.diary?.title;
    final places = [
      _Place(
        icon: Icons.cloud_done_outlined,
        title: '계정에 저장해요',
        things: [
          '근무표와 그날의 기록',
          '근무 종류',
          '희망 오프와 마감일',
          '출발 시각',
          if (diary != null && isDiaryInAccount) '잠근 $diary',
        ],
      ),
      _Place(
        icon: Icons.lock_outline_rounded,
        title: '이 기기에만 둬요',
        things: [
          '급여 기준과 명세서',
          '폰 캘린더의 일정',
          if (diary != null && !isDiaryInAccount) diary,
        ],
      ),
    ];
    return _Box(
      padding: const EdgeInsets.all(18),
      child: stacksForText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 18,
              children: places,
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [for (final place in places) Expanded(child: place)],
            ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({required this.icon, required this.title, required this.things});

  final IconData icon;
  final String title;
  final List<String> things;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(icon, size: 18, color: colors.text),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final thing in things)
            Text(
              AppUtils.keepWords(thing),
              semanticsLabel: thing,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                height: 1.65,
              ),
            ),
        ],
      ),
    );
  }
}
