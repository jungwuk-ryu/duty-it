import 'package:flutter/services.dart';

/// How the phone's owner shows that it is them.
enum UnlockWay {
  face('Face ID', 'Face ID로'),
  touch('Touch ID', 'Touch ID로'),
  optic('Optic ID', 'Optic ID로'),
  passcode('기기 암호', '기기 암호로'),

  /// The passcode as well, on an iPhone whose owner said no to Face ID here.
  faceOff('기기 암호', '기기 암호로'),

  /// Android phones with a finger enrolled, which know no face.
  finger('지문', '지문으로'),

  /// Android does not say whether it is going to look for a finger or a face.
  biometric('생체 인식', '생체 인식으로'),

  /// A pattern or a number, on Android.
  screen('화면 잠금', '화면 잠금으로');

  const UnlockWay(this.label, this.by);

  final String label;

  /// The [label] as the means to something.
  final String by;
}

/// The lock of the phone itself, for what only its owner is to read.
class PhoneLock {
  const PhoneLock();

  static const _channel = MethodChannel('com.dutyit.app/lock');

  /// Null on a phone without a lock.
  Future<UnlockWay?> way() async {
    try {
      return UnlockWay.values.asNameMap()[await _channel.invokeMethod<String>(
        'way',
      )];
    } on MissingPluginException {
      return null;
    }
  }

  /// Asks for the owner, and tells whether they were there. Not everybody who
  /// is asked is, or wants to say so.
  Future<bool> unlock(String reason) async =>
      await _channel.invokeMethod<bool>('unlock', reason) ?? false;

  /// Android shows what an app looked like when it was left. iPhones do as
  /// well, but there the app can still cover it.
  Future<void> stayOutOfRecents({required bool stays}) =>
      _channel.invokeMethod<void>('stayOutOfRecents', stays);
}
