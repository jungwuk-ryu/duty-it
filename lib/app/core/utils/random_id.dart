import 'dart:math';

const _characters =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// Letters and digits that no other phone will come up with. Numbers in order
/// would not do: two phones could each make something different with the same
/// one, and the account would take the two for one.
String randomId(int length) {
  final random = Random.secure();
  return String.fromCharCodes(
    Iterable.generate(
      length,
      (_) => _characters.codeUnitAt(random.nextInt(_characters.length)),
    ),
  );
}
