import 'dart:convert';

import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Why the server gives no answer, as far as this phone can tell.
@immutable
class ServerOutage {
  const ServerOutage.offline() : isServer = false, title = null, until = null;

  const ServerOutage.server({this.title, this.until}) : isServer = true;

  /// The server is in trouble rather than this phone's connection.
  final bool isServer;

  /// What we wrote about it, such as a planned check.
  final String? title;

  /// When it should be over, on Korea's clocks.
  final DateTime? until;

  /// The page about our servers. It is kept elsewhere, so that it can be read
  /// while they are down.
  static final _page = Uri.parse('https://status.dutyit.net/index.json');

  /// Finds out by asking the page about our servers: when even that gives no
  /// answer, it is the connection.
  static Future<ServerOutage> find({
    http.Client? client,
    DateTime Function() now = DateTime.now,
  }) async {
    final asking = client ?? http.Client();
    try {
      final answer = await asking
          .get(_page)
          .timeout(const Duration(seconds: 6));
      if (answer.statusCode >= 400) return const ServerOutage.server();
      return read(utf8.decode(answer.bodyBytes), now: now());
    } catch (_) {
      return const ServerOutage.offline();
    } finally {
      asking.close();
    }
  }

  /// Reads the page as it is at [now].
  @visibleForTesting
  static ServerOutage read(String page, {required DateTime now}) {
    try {
      final json = jsonDecode(page) as Map<String, dynamic>;
      for (final item in json['included'] as List? ?? const []) {
        if (item
            case {
              'type': 'status_report',
              'attributes':
                  {
                    'title': final String title,
                    'starts_at': final String startsAt,
                    'aggregate_state': final String state,
                  } &&
                  final Map<String, dynamic> report,
            }
            when title.trim().isNotEmpty && state != 'resolved') {
          final ends = DateTime.tryParse('${report['ends_at']}');
          if (DateTime.parse(startsAt).isAfter(now)) continue;
          if (ends != null && !ends.isAfter(now)) continue;
          return ServerOutage.server(
            title: title.trim(),
            until: ends?.toUtc().seoulWallTime,
          );
        }
      }
      final announcement =
          (json['data'] as Map?)?['attributes']?['announcement'];
      // It may have links in it.
      final text = announcement is String
          ? announcement
                .replaceAll(RegExp('<[^>]*>'), ' ')
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim()
          : '';
      return ServerOutage.server(title: text.isEmpty ? null : text);
    } catch (_) {
      return const ServerOutage.server();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ServerOutage &&
      other.isServer == isServer &&
      other.title == title &&
      other.until == until;

  @override
  int get hashCode => Object.hash(isServer, title, until);

  @override
  String toString() => isServer ? 'server: $title until $until' : 'offline';
}
