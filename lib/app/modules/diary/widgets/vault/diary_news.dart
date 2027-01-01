import 'dart:async';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/diary/widgets/diary_page_sheet.dart';
import 'package:duty_it/app/modules/diary/widgets/vault/diary_vault_sheet.dart';
import 'package:duty_it/app/services/diary/diary_engine.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Long enough to read about a day and to look at it.
const _reading = Duration(seconds: 5);

/// Puts [news] about the locked diary in a line at the bottom of the screen.
void showDiaryNews(DiaryNews news) {
  switch (news) {
    case DiaryPagesMet(:final met):
      _showMeeting(met);
    case DiaryArrived(isNew: true, :final count, :final trouble):
      AppUtils.showSnackBar(switch (count) {
        _ when trouble != null => '켰어요 · 연결되면 잠가서 보내요',
        0 => '켰어요 · 이제 쓰는 일지는 잠가서 계정에도 보관해요',
        _ => '일지 $count장을 잠가서 보냈어요',
      });
    case DiaryArrived(:final count, :final met, :final trouble):
      final photo = _last(met.photos);
      final opened = switch (count) {
        _ when trouble != null => '열었어요 · 연결되면 나머지를 받아 와요',
        0 when !(DiaryVault.current?.isAllItsOwn ?? true) =>
          '열었어요 · 이제 쓰는 일지는 잠가서 계정에도 보관해요',
        0 => '이제 이 기기의 일지도 이어져요',
        _ => '일지 $count장을 열었어요',
      };
      final joined = met.joined.length;
      AppUtils.showSnackBar(
        joined == 0 ? opened : '$opened · 같은 날 쓴 $joined장은 이어 붙였어요',
        duration: _reading,
        mainButton: photo == null ? null : _toPage('사진 고르기', photo),
      );
    case DiaryTurnedOff():
      // It may have been begun anew, with another password.
      final isAnew =
          DiaryVault.current?.status.value == DiaryVaultStatus.closed;
      AppUtils.showSnackBar(
        isAnew
            ? '다른 기기에서 일지 비밀번호를 새로 정했어요'
            : '다른 기기에서 그만 보기로 했어요 · 일지는 이 기기에 그대로 있어요',
        duration: _reading,
        mainButton: isAnew ? _toPassword() : null,
      );
    case DiaryLockedFromAfar():
      AppUtils.showSnackBar(
        '다른 기기에서 일지를 잠갔어요 · 비밀번호를 넣으면 다시 이어져요',
        duration: _reading,
        mainButton: _toPassword(),
      );
  }
}

/// What was written twice stays, one after the other. Whoever wrote it should
/// know why there is more on the page than they put there.
void _showMeeting(DiaryMeeting met) {
  final (:joined, :photos) = met;
  final at = _last(photos) ?? _last(joined);
  if (at == null) return;
  final days = photos.isEmpty ? joined : photos;
  final which = days.length == 1
      ? '${DutyWords.date(at.day)} 일지'
      : '일지 ${days.length}장';
  AppUtils.showSnackBar(
    photos.isEmpty
        ? '$which${KoreanParticle.object(which)} 다른 기기에서 쓴 글과 이어 붙였어요'
        : '$which에 넣은 사진이 두 기기에서 달라요',
    duration: _reading,
    mainButton: _toPage(photos.isEmpty ? '보기' : '고르기', at),
  );
}

DiaryDay? _last(Set<DiaryDay> days) =>
    days.isEmpty ? null : days.reduce((a, b) => a.day.isAfter(b.day) ? a : b);

/// Null for whoever has that page before them.
SnackAction? _toPage(String label, DiaryDay at) => DiaryPageSheet.isShowing(at)
    ? null
    : _action(label, (context) => DiaryPageSheet.show(context, at));

SnackAction? _toPassword() => switch (DiaryVault.current) {
  final vault? => _action(
    '열기',
    (context) => DiaryVaultSheet.show(context, vault),
  ),
  null => null,
};

SnackAction _action(
  String label,
  Future<void> Function(BuildContext context) show,
) => SnackAction(
  label: label,
  onTap: () {
    if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
    if (Get.context case final context?) unawaited(show(context));
  },
);
