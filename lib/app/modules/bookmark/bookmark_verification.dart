import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:get/get.dart';

/// A preview or a public response during a login outage has no reliable
/// bookmark flag. The server toggles, so a guessed flag could reverse a save.
/// Track the shared list/detail copy only, never another copy or account.
extension BookmarkVerification<T> on Rx<T> {
  static final _pending = Expando<bool>();

  bool get needsBookmarkRefresh => _pending[this] == true;
  set needsBookmarkRefresh(bool value) => _pending[this] = value ? true : null;

  bool canToggleBookmark() {
    if (!needsBookmarkRefresh) return true;
    AppUtils.showSnackBar('북마크 상태를 확인하지 못했어요. 목록을 새로고침한 뒤 다시 시도해 주세요.');
    return false;
  }
}
