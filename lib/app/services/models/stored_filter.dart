import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

/// A filter's fields are optional and independent across app versions.
/// Reading a filter never migrates or removes the saved JSON.
class StoredFilter {
  StoredFilter(String boxName) : _box = LocalBox(boxName);

  final LocalBox _box;

  Map<String, dynamic>? get _saved {
    final raw = _box.read<Object?>('filter');
    return raw is Map<String, dynamic> ? raw : null;
  }

  T read<T extends Object>(T Function(Map<String, dynamic>) decode) {
    final saved = _saved;
    if (saved == null) return decode(const {});

    T? tryRead(Map<String, dynamic> fields) {
      try {
        return decode(fields);
      } catch (_) {
        // Generated decoders can throw on casts, dates and unknown enums.
        return null;
      }
    }

    final filter = tryRead(saved);
    if (filter != null) return filter;

    // Recover the readable fields, including the known choices in a list
    // with an unfamiliar enum value. Use the model's own wire names.
    // Bound repeated decoding of corrupt input on the startup path. This
    // limit applies only to recovery, never to a valid saved filter.
    const maxAttempts = 512;
    final usable = <String, dynamic>{};
    for (final MapEntry(:key, :value) in saved.entries.take(maxAttempts)) {
      if (tryRead({key: value}) != null) {
        usable[key] = value;
      } else if (value is List && tryRead({key: const []}) != null) {
        final choices = <Object?>[];
        for (final item in value.take(maxAttempts)) {
          final single = {
            key: [item],
          };
          if (tryRead(single) != null) choices.add(item);
        }
        usable[key] = choices;
      }
    }
    return tryRead(usable) ?? decode(const {});
  }

  /// Keep the original representation of untouched fields, including
  /// choices this app or the current server does not offer.
  void save(Map<String, dynamic> before, Map<String, dynamic> after) {
    final saved = _saved;
    const equality = DeepCollectionEquality();
    _box.write('filter', {
      ...?saved,
      for (final MapEntry(:key, :value) in after.entries)
        if (saved == null || !equality.equals(before[key], value)) key: value,
    });
  }

  void reset() => _box.remove('filter');
}
