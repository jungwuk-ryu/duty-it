/// A registered address, made ready to read and to search a map for.
abstract final class AddressText {
  /// [address] without its postal code and the marks that a form leaves
  /// around parts that were not filled in: "(12345)  듀잇로 33, . (듀잇동)" is
  /// "듀잇로 33 (듀잇동)".
  static String tidy(String address) => address
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'^ ?(?:\( ?\d{5} ?\)|\d{5}(?!\d)) ?'), '')
      // "듀잇로 20-0" is number 20.
      .replaceAll(RegExp(r'(?<=\d)-0(?!\d)'), '')
      .replaceAll(RegExp(r',[ ,]*, ?'), ', ')
      .replaceAll(RegExp(r'(?<![ ,.-])[ ,.-]+(?=\((?!주\)))'), ' ')
      .replaceFirst(RegExp(r'(?<![ ,.-])[ ,.-]+$'), '')
      .trim();
}
