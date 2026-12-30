import 'package:duty_it/app/services/diary/diary_account.dart';
import 'package:duty_it/app/services/diary/diary_vault.dart';

/// How the locked diary is spoken of.
abstract final class VaultWords {
  /// Where the pages are kept, for the heading above them. Some of them may be
  /// [apart], of another account.
  static String where(DiaryVaultStatus? status, {required int apart}) =>
      switch (status) {
        DiaryVaultStatus.open when apart > 0 => '$apart장은 이 기기에만 있어요',
        DiaryVaultStatus.open => '잠가서 계정에 보관해요',
        DiaryVaultStatus.closed => '아직 잠겨 있어요',
        _ => '이 기기에만 저장돼요',
      };

  /// Where one page is kept, for whoever writes on it.
  static String placeOf(DiaryPlace? place) => switch (place) {
    DiaryPlace.account => '잠가서 계정에도 저장돼요',
    DiaryPlace.waiting => '이 기기에 저장 · 연결되면 잠가서 보내요',
    DiaryPlace.closed => '이 기기에만 저장 · 비밀번호를 넣으면 이어져요',
    DiaryPlace.apart => '다른 계정에서 쓰던 일지라 이 기기에만 저장돼요',
    _ => '이 기기에만 저장돼요',
  };

  /// What becomes of the pages that were written with another account.
  static String apart({required bool goAlong}) => goAlong
      ? '비밀번호로 잠가서 이 계정에도 보관해요. 이 계정을 쓰는 다른 기기에서도 볼 수 있어요.'
      : '이 계정에는 올리지 않고 이 기기에서만 볼 수 있어요.';

  /// Why something was not done. [what] is a verb such as `켜지`.
  static String failed(String what, DiaryTrouble trouble) => switch (trouble) {
    DiaryTrouble.unreachable => '연결되지 않아 $what 못했어요. 연결을 확인하고 다시 해 주세요',
    DiaryTrouble.keysChanged => '다른 기기에서도 바꾸고 있어요. 잠시 뒤 다시 해 주세요',
    DiaryTrouble.changed => '다른 기기에서 일지를 끄거나 새로 시작했어요',
    DiaryTrouble.locked => '이 기기의 일지가 잠겼어요. 비밀번호를 다시 넣어 주세요',
    DiaryTrouble.signedOut => '로그인이 풀려서 $what 못했어요. 다시 로그인해 주세요',
    DiaryTrouble.outdated => '이 버전에서 읽지 못하는 일지가 있어요. 앱을 업데이트하고 다시 해 주세요',
    _ => '$what 못했어요. 잠시 뒤 다시 해 주세요',
  };
}
