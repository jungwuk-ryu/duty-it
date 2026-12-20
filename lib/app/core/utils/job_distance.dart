/// How far a workplace is, as the server gives it: kilometres rounded down to
/// 0.1, so 0.0 means under 100 m and 1.2 means 1.2 to 1.3 km.
abstract final class JobDistance {
  /// `100m 이내`, `300m`, `1.2km`, `12km`.
  static String label(double km) {
    final tenths = _tenths(km);
    if (tenths <= 0) return '100m 이내';
    if (tenths < 10) return '${tenths * 100}m';
    if (tenths < 100) return '${tenths ~/ 10}.${tenths % 10}km';
    return '${tenths ~/ 10}km';
  }

  /// What a screen reader says for [label].
  static String spoken(double km) {
    final tenths = _tenths(km);
    if (tenths <= 0) return '100미터 이내';
    if (tenths < 10) return '${tenths * 100}미터';
    if (tenths < 100) {
      return tenths % 10 == 0
          ? '${tenths ~/ 10}킬로미터'
          : '${tenths ~/ 10}점${tenths % 10}킬로미터';
    }
    return '${tenths ~/ 10}킬로미터';
  }

  // Doubles such as 1.2 sit a hair under their tenth.
  static int _tenths(double km) => (km * 10 + 1e-6).floor();
}
