// ignore_for_file: constant_identifier_names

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

  /// The types the events list shows. Volunteering has a list of its own
  /// beside it.
  static final List<EventType> feedTypes = List.unmodifiable([
    for (final type in values)
      if (type != VOLUNTEER) type,
  ]);

  static EventType getByDisplayName(String displayName) {
    var items = EventType.values.where((e) => e.displayName == displayName);
    if (items.isEmpty) return ETC;
    return items.first;
  }
}
