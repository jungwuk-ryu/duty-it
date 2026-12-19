/// Where the phone was when the person asked for postings near them.
///
/// Kept in memory for the list on screen and never written out: the server
/// measures distance from it and forgets it, and so does the app once the
/// person turns nearby off or leaves.
class NearbyOrigin {
  NearbyOrigin({
    required double latitude,
    required double longitude,
    required this.approximate,
    required this.foundAt,
  }) : latitude = _round(latitude),
       longitude = _round(longitude);

  /// Degrees, to three places (about 100 m): the server works to 100 m, so
  /// anything finer would only say more about where the person is.
  final double latitude;
  final double longitude;

  /// The phone only shared an approximate place, a few kilometres wide.
  final bool approximate;

  final DateTime foundAt;

  /// The area the server measures distances in (WGS84).
  static bool isInKorea(double latitude, double longitude) =>
      latitude >= 32.0 &&
      latitude <= 39.5 &&
      longitude >= 123.5 &&
      longitude <= 132.5;

  static double _round(double degrees) => (degrees * 1000).round() / 1000;

  Map<String, String> toQuery() => {
    'latitude': latitude.toStringAsFixed(3),
    'longitude': longitude.toStringAsFixed(3),
  };

  // Its place stays out of logs and error reports.
  @override
  String toString() => 'NearbyOrigin(approximate: $approximate)';
}
