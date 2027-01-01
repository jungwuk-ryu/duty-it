import 'dart:math';

/// What opens the diary when the password is forgotten: letters that the phone
/// draws, and that nobody but the person ever sees.
abstract final class RecoveryCode {
  /// Without those that are easily taken for others.
  static const letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const length = 24;
  static const groupLength = 4;

  static String make([Random? random]) {
    final source = random ?? Random.secure();
    return [
      for (var i = 0; i < length; i++) letters[source.nextInt(letters.length)],
    ].join();
  }

  /// What somebody typed or pasted, as it was meant.
  static String tidy(String text) => text
      .replaceAll(RegExp(r'[\s-]'), '')
      .toUpperCase()
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');

  /// The way it is shown, for the eye to go through group by group.
  static List<String> groupsOf(String code) => [
    for (var at = 0; at < code.length; at += groupLength)
      code.substring(at, min(at + groupLength, code.length)),
  ];
}
