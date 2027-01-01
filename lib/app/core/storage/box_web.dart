import 'dart:convert';

import 'package:web/web.dart' as web;

/// The web build uses the same localStorage key as earlier releases.
class BoxStorage {
  BoxStorage(this.name);
  final String name;

  Map<String, dynamic> _read() {
    final text = web.window.localStorage.getItem(name);
    if (text == null) return {};
    return jsonDecode(text) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> load() async => _read();

  Future<void> update({
    required bool clear,
    required Map<String, dynamic> values,
    required Set<String> removed,
  }) async {
    final next = clear ? <String, dynamic>{} : _read();
    removed.forEach(next.remove);
    next.addAll(values);
    web.window.localStorage.setItem(name, jsonEncode(next));
  }
}
