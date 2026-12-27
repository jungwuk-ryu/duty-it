import 'dart:convert';

import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:flutter/foundation.dart';

/// An event type as DuIt lists it: a code that never changes, and the name,
/// description and place in the list that an administrator can change.
@immutable
class EventTypeInfo {
  final String code;
  final String name;
  final String? description;
  final int displayOrder;

  const EventTypeInfo({
    required this.code,
    required this.name,
    this.description,
    this.displayOrder = 0,
  });

  static final RegExp _codePattern = RegExp(r'^[A-Z][A-Z0-9_]{0,29}$');

  /// Whether [value] has the form of a type code.
  static bool isCode(String value) => _codePattern.hasMatch(value);

  /// The type [json] describes, or null when it is not a usable type.
  static EventTypeInfo? tryParse(Object? json) {
    if (json is! Map) return null;
    final code = json['code'];
    final name = json['name'];
    if (code is! String || !isCode(code)) return null;
    if (name is! String || name.trim().isEmpty) return null;
    final description = json['description'];
    final order = json['displayOrder'];
    return EventTypeInfo(
      code: code,
      name: name.trim(),
      description: description is String && description.trim().isNotEmpty
          ? description.trim()
          : null,
      displayOrder: order is num && order.isFinite ? order.toInt() : 0,
    );
  }

  Map<String, Object?> toJson() => {
    'code': code,
    'name': name,
    if (description != null) 'description': description,
    'displayOrder': displayOrder,
  };

  @override
  bool operator ==(Object other) =>
      other is EventTypeInfo &&
      other.code == code &&
      other.name == name &&
      other.description == description &&
      other.displayOrder == displayOrder;

  @override
  int get hashCode => Object.hash(code, name, description, displayOrder);

  @override
  String toString() => 'EventTypeInfo($code, $name)';
}

/// The event types the app offers, and whether they are the server's list.
@immutable
class EventTypeCatalog {
  final List<EventTypeInfo> types;

  /// Whether [types] is the list the server keeps, rather than the built-in
  /// types that stand in before the first answer and for a server that
  /// keeps no list.
  final bool listed;

  final Map<String, EventTypeInfo> _byCode;

  EventTypeCatalog._(this.types, {required this.listed})
    : _byCode = {for (final type in types) type.code: type};

  /// The server's list, in its order. Repeated codes keep their first entry.
  factory EventTypeCatalog.listed(Iterable<EventTypeInfo> types) {
    final seen = <String>{};
    final unique = [
      for (final type in types)
        if (seen.add(type.code)) type,
    ];
    // A stable sort, so equal places keep the server's order.
    mergeSort(
      unique,
      compare: (a, b) => a.displayOrder.compareTo(b.displayOrder),
    );
    return EventTypeCatalog._(List.unmodifiable(unique), listed: true);
  }

  /// The types every DuIt server has had.
  static final EventTypeCatalog builtIn = EventTypeCatalog._(
    List.unmodifiable([for (final type in EventType.values) type.info]),
    listed: false,
  );

  EventTypeInfo? byCode(String code) => _byCode[code];

  bool contains(String code) => _byCode.containsKey(code);

  /// The types the events list offers: all but volunteering, which has a
  /// list and alerts of its own beside events.
  List<EventTypeInfo> get feedTypes => [
    for (final type in types)
      if (type.code != EventType.VOLUNTEER.name) type,
  ];

  /// The name of [code]: this list's, else the built-in one, else 기타.
  String nameOf(String code) =>
      _byCode[code]?.name ??
      EventType.byCode(code)?.displayName ??
      EventType.ETC.displayName;

  /// The query for the chosen types this list offers, in its order.
  EventTypeQuery queryFor(Iterable<String> codes) {
    final chosen = codes.toSet();
    return EventTypeQuery([
      for (final type in types)
        if (chosen.contains(type.code)) type.code,
    ], exact: listed);
  }

  /// The events list's query: the chosen types, else every type, but never
  /// volunteering, which has a list of its own beside events. The server
  /// skips a code it no longer has.
  EventTypeQuery feedQueryFor(Iterable<String> codes) {
    final offered = {for (final type in feedTypes) type.code};
    final chosen = codes.where(offered.contains);
    return queryFor(chosen.isEmpty ? offered : chosen);
  }

  @override
  bool operator ==(Object other) =>
      other is EventTypeCatalog &&
      other.listed == listed &&
      listEquals(other.types, types);

  @override
  int get hashCode => Object.hash(listed, Object.hashAll(types));
}

/// The event types a list of events is narrowed to.
///
/// A server that lists its types takes their exact codes as `typeCodes`. A
/// server without a list knows only the built-in types, sent as `types`; a
/// newer server answers those the way older apps expect, each built-in type
/// with the types shown as it to them.
@immutable
class EventTypeQuery {
  final List<String> codes;
  final bool exact;

  const EventTypeQuery(this.codes, {required this.exact});

  /// No narrowing: events of every type.
  static const EventTypeQuery all = EventTypeQuery([], exact: true);

  String get parameter => exact ? 'typeCodes' : 'types';

  @override
  bool operator ==(Object other) =>
      other is EventTypeQuery &&
      other.exact == exact &&
      listEquals(other.codes, codes);

  @override
  int get hashCode => Object.hash(exact, Object.hashAll(codes));

  @override
  String toString() => 'EventTypeQuery($parameter: $codes)';
}

/// The server's answer to a request for its event type list.
sealed class EventTypeListAnswer {
  const EventTypeListAnswer();

  /// The answer in a successful response's [body]: the list, or
  /// [EventTypesUnavailable] when the body holds no usable type.
  static EventTypeListAnswer fromBody(String? body, {String? etag}) {
    if (body == null) return const EventTypesUnavailable();
    final Object? decoded;
    try {
      decoded = json.decode(body);
    } on FormatException {
      return const EventTypesUnavailable();
    }
    if (decoded is! List) return const EventTypesUnavailable();
    final types = [for (final item in decoded) ?EventTypeInfo.tryParse(item)];
    if (types.isEmpty) return const EventTypesUnavailable();
    return EventTypesListed(
      types,
      etag: etag != null && etag.isNotEmpty ? etag : null,
    );
  }
}

/// The server's current list.
class EventTypesListed extends EventTypeListAnswer {
  final List<EventTypeInfo> types;
  final String? etag;

  const EventTypesListed(this.types, {this.etag});
}

/// The list has not changed since the one whose tag was sent.
class EventTypesUnchanged extends EventTypeListAnswer {
  const EventTypesUnchanged();
}

/// The server keeps no list: it has exactly the built-in types.
class EventTypesNotListed extends EventTypeListAnswer {
  const EventTypesNotListed();
}

/// No answer now (offline, a timeout, a server error or an unreadable body).
class EventTypesUnavailable extends EventTypeListAnswer {
  const EventTypesUnavailable();
}
