/// Uri.parse accepts percent-encoded bytes that may not be UTF-8.
/// Decode here so a broken cold-start link cannot stop later links.
({int id, bool inApp})? eventLink(Uri uri) {
  try {
    return _parse(uri);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}

/// Event detail links shared by the website, iOS, and Android.
int? eventIdFromDeepLink(Uri uri) {
  final link = eventLink(uri);
  return link != null && link.inApp ? link.id : null;
}

({int id, bool inApp})? _parse(Uri uri) {
  if (uri.userInfo.isNotEmpty) return null;
  final segments = uri.pathSegments.toList();
  if (segments.isNotEmpty && segments.last.isEmpty) segments.removeLast();

  String? value;
  var inApp = true;
  if (uri.scheme == 'https' &&
      uri.host.toLowerCase() == 'www.dutyit.net' &&
      (!uri.hasPort || uri.port == 443) &&
      segments.length == 2 &&
      (segments.first == 'events' || segments.first == 'visitEvent')) {
    if (segments.first == 'visitEvent') {
      // Links shared before 1.7 open the organizer's page.
      final target = uri.queryParametersAll['openIn'];
      if (target != null && target.length != 1) return null;
      inApp = target?.single == 'app';
    }
    value = segments[1];
  } else if (uri.scheme == 'dutyit' &&
      uri.host == 'events' &&
      !uri.hasPort &&
      segments.length == 1) {
    value = segments.single;
  }

  final id = value == null ? null : positiveLinkId(value);
  return id == null ? null : (id: id, inApp: inApp);
}

/// An id written in a link, if it can be one.
int? positiveLinkId(String value) {
  if (!RegExp(r'^\d+$').hasMatch(value)) return null;
  final id = int.tryParse(value);
  // Keep IDs compatible with the website's positive safe-integer validation.
  return id != null && id > 0 && id <= 9007199254740991 ? id : null;
}
