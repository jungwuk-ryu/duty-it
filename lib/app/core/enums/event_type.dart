// ignore_for_file: constant_identifier_names

import 'package:duty_it/app/core/models/event_type_info.dart';

/// The event types every DuIt server has had.
///
/// The server keeps the list now (EventTypeCatalogService reads it), and an
/// administrator can add types or rename these. The app uses these only
/// until it has read the server's list, for a server that keeps no list, and
/// to read filters saved by older versions, which stored the names below.
enum EventType {
  CONFERENCE('컨퍼런스/학술대회'),
  SEMINAR('세미나'),
  WEBINAR('웨비나'),
  WORKSHOP('워크숍'),
  CONTEST('공모전'),
  CONTINUING_EDUCATION("보수교육"),
  EDUCATION("교육"),
  VOLUNTEER("봉사"),
  TRAINING("연수"),
  SUPPORTERS("서포터즈"),
  ETC('기타');

  final String displayName;
  const EventType(this.displayName);

  /// The type as the server's list first had it.
  EventTypeInfo get info => EventTypeInfo(
    code: name,
    name: displayName,
    displayOrder: (index + 1) * 10,
  );

  static EventType? byCode(String code) {
    for (final type in values) {
      if (type.name == code) return type;
    }
    return null;
  }

  static EventType? byDisplayName(String displayName) {
    for (final type in values) {
      if (type.displayName == displayName) return type;
    }
    return null;
  }
}
