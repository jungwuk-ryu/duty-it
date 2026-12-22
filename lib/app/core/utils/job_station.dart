/// The nearest station, as Work24 writes it: `3호선 정발산 2번출구 500M`.
class JobStation {
  const JobStation({
    required this.line,
    required this.name,
    this.exit,
    this.distance,
  });

  /// `3호선`, `경의중앙선`. Cities share line numbers, so it has no color.
  final String line;

  /// `정발산역`
  final String name;

  /// `2번 출구`
  final String? exit;

  /// `500m`, `1km`
  final String? distance;

  /// Where there is a subway. Elsewhere employers name the station people
  /// change trains at, as if the hospital stood beside it.
  static final _subwayRegion = RegExp(
    '서울|경기|인천|부산|대구|대전|광주|울산'
    '|천안|아산|춘천|양산|김해|경산|구미|칠곡',
  );

  /// Null where [address] has no subway to be near.
  static JobStation? parse(String raw, {required String address}) {
    final region = address.split(' ').take(2).join(' ');
    if (!_subwayRegion.hasMatch(region)) return null;
    final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    final match = RegExp(
      r'^(\S+(?:호선|선|철도|라인))\s+(.+?)'
      r'(?:\s*(\d+(?:-\d+)?)\s*번?\s*출구)?(?:\s*([\d.]+)\s*(k?m))?$',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return null;
    final name = match[2]!.trim();
    return JobStation(
      line: match[1]!,
      name: RegExp(r'역(?:\s*\(.*\))?$').hasMatch(name) ? name : '$name역',
      exit: match[3] == null ? null : '${match[3]}번 출구',
      distance: match[4] == null
          ? null
          : '${match[4]}${match[5]!.toLowerCase()}',
    );
  }
}
