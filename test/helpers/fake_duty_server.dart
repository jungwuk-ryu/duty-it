import 'dart:convert';

/// The account's side of the duty space, merging as the server does: what a
/// phone has seen, its edits replace field by field; what it has not seen, the
/// later edit keeps. Rows changed by the ward's roster never win over people.
class FakeDutyServer {
  final _rows = <(String collection, String key), _Row>{};
  var _revision = 0;

  /// Changes when the server came back from a backup.
  var epoch = 1;

  /// Collections it has not heard of.
  Set<String> unknown = {};

  Map<String, Map<String, dynamic>?> of(String collection) => {
    for (final MapEntry(key: (name, key), value: row) in _rows.entries)
      if (name == collection) key: row.value,
  };

  /// The server changes a field by itself, as when the ward uploads a roster.
  void editByServer(String collection, String key, Map<String, dynamic> with_) {
    final row = _rows[(collection, key)];
    final before = row?.value ?? const {};
    if (row?.value != null &&
        with_.entries.every((field) => before[field.key] == field.value)) {
      return;
    }
    _rows[(collection, key)] = _Row(
      value: {...before, ...with_},
      revision: ++_revision,
      // Not a person's change, so when and in which revision stay as they are.
      changedRevision: row?.changedRevision ?? 0,
      changedAt: row?.changedAt ?? 0,
      changedBy: row?.changedBy,
    );
  }

  Map<String, dynamic> sync(
    int deviceId,
    Map<String, dynamic> body, {
    required int now,
    int pageSize = 1000,
  }) {
    final request = jsonDecode(jsonEncode(body)) as Map<String, dynamic>;
    final cursor = request['cursor'] as String?;
    final parts = cursor?.split('.');
    final seen =
        parts != null &&
            int.parse(parts[0]) == epoch &&
            int.parse(parts[1]) <= _revision
        ? int.parse(parts[1])
        : null;
    final before = _revision;
    final conflicts = <Map<String, dynamic>>[];
    final rejected = <Map<String, dynamic>>[];
    final merged = <(String, String)>{};
    final skew = now - (request['sentAt'] as int);

    for (final MapEntry(key: name, value: changes)
        in (request['changes'] as Map<String, dynamic>).entries) {
      for (final change in (changes as List).cast<Map<String, dynamic>>()) {
        final key = change['key'] as String;
        if (unknown.contains(name)) {
          rejected.add({
            'collection': name,
            'key': key,
            'code': 'INVALID',
            'message': 'unknown',
          });
          continue;
        }
        final sentAt = change['changedAt'] as int;
        final at = (skew.abs() > 60000 ? sentAt + skew : sentAt).clamp(0, now);
        final row = _rows[(name, key)];
        final stored = row?.value;
        final value = change['value'] as Map<String, dynamic>?;
        final fields = (change['changedFields'] as List?)?.cast<String>();
        final sent = value == null
            ? null
            : stored == null || fields == null
            ? value
            : {...stored, for (final field in fields) field: value[field]};
        if (row != null && jsonEncode(_sorted(sent)) == row.text) {
          if (at > row.changedAt) row.touch(at, deviceId);
          continue;
        }
        final unseen = row != null && row.changedRevision > (seen ?? 0);
        final keepsSent = !unseen || at > row.changedAt;
        if (unseen) {
          if (row.changedBy != deviceId && at != row.changedAt) {
            conflicts.add({
              'collection': name,
              'key': key,
              'kept': keepsSent ? 'SENT' : 'STORED',
              'other': keepsSent ? stored : sent,
              'deviceName': 'device ${row.changedBy}',
            });
          }
          if (!keepsSent) continue;
        }
        if (row != null && row.revision > (seen ?? 0)) merged.add((name, key));
        final revision = ++_revision;
        _rows[(name, key)] = _Row(
          value: sent,
          revision: revision,
          changedRevision: revision,
          changedAt: row != null && at <= row.changedAt
              ? row.changedAt + 1
              : at,
          changedBy: deviceId,
        );
      }
    }

    if (request['more'] == true && (seen ?? 0) < before) {
      return {
        'cursor': seen == null ? null : cursor,
        'reset': seen == null,
        'more': true,
        'changes': <String, dynamic>{},
        'conflicts': conflicts,
        'rejected': rejected,
      };
    }
    final changed = [
      for (final entry in _rows.entries)
        if (entry.value.revision > (seen ?? 0) &&
            entry.value.revision <= before)
          entry,
    ]..sort((a, b) => a.value.revision.compareTo(b.value.revision));
    final page = changed.take(pageSize).toList();
    final more = changed.length > page.length;
    final given = <(String, String)>{
      for (final entry in page) entry.key,
      if (!more) ...merged,
    };
    final changes = <String, List<dynamic>>{};
    for (final (name, key) in given) {
      final row = _rows[(name, key)]!;
      (changes[name] ??= []).add({
        'key': key,
        'changedAt': row.changedAt,
        'value': row.value,
      });
    }
    return jsonDecode(
      jsonEncode({
        'cursor': _revision == 0
            ? null
            : '$epoch.${more ? page.last.value.revision : _revision}',
        'reset': seen == null,
        'more': more,
        'changes': changes,
        'conflicts': conflicts,
        'rejected': rejected,
      }),
    ) as Map<String, dynamic>;
  }
}

Map<String, dynamic>? _sorted(Map<String, dynamic>? value) => value == null
    ? null
    : {for (final key in value.keys.toList()..sort()) key: value[key]};

class _Row {
  _Row({
    required this.value,
    required this.revision,
    required this.changedRevision,
    required this.changedAt,
    required this.changedBy,
  }) : text = jsonEncode(_sorted(value));

  final Map<String, dynamic>? value;
  final String text;
  final int revision;
  final int changedRevision;
  int changedAt;
  int? changedBy;

  void touch(int at, int by) {
    changedAt = at;
    changedBy = by;
  }
}
