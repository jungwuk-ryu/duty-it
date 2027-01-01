import 'package:duty_it/app/services/diary/phone_lock.dart';

/// A phone whose owner is asked for, and is there or not.
class FakePhoneLock implements PhoneLock {
  FakePhoneLock({this.has = UnlockWay.face});

  /// Null for a phone without a lock.
  UnlockWay? has;
  bool isOwner = true;

  /// How often somebody was asked.
  int asked = 0;

  /// What it was told about the list of recent apps.
  bool? staysOut;

  @override
  Future<UnlockWay?> way() async => has;

  @override
  Future<bool> unlock(String reason) async {
    asked++;
    return isOwner;
  }

  @override
  Future<void> stayOutOfRecents({required bool stays}) async =>
      staysOut = stays;
}
