import 'dart:convert';

import 'package:duty_it/app/services/server_outage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The page about our servers, as it is with [reports] on it.
String _page(List<Map<String, dynamic>> reports, {String? announcement}) =>
    jsonEncode({
      'data': {
        'type': 'status_page',
        'attributes': {
          'aggregate_state': 'operational',
          'announcement': announcement,
        },
      },
      'included': [
        {
          'type': 'status_page_resource',
          'attributes': {'public_name': '듀잇 서버', 'status': 'operational'},
        },
        for (final report in reports)
          {'type': 'status_report', 'attributes': report},
      ],
    });

Map<String, dynamic> _report(
  String title, {
  String startsAt = '2026-12-28T00:00:00.000Z',
  String? endsAt,
  String state = 'downtime',
}) => {
  'title': title,
  'starts_at': startsAt,
  'ends_at': endsAt,
  'aggregate_state': state,
};

void main() {
  final now = DateTime.utc(2026, 12, 28, 6);
  ServerOutage read(String page) => ServerOutage.read(page, now: now);

  test('tells what we wrote about it, and until when', () {
    expect(
      read(_page([_report(' 서버 점검 ', endsAt: '2026-12-28T18:00:00.000Z')])),
      // On Korea's clocks.
      ServerOutage.server(title: '서버 점검', until: DateTime.utc(2026, 12, 29, 3)),
    );
    expect(
      read(_page([_report('서버 장애')])),
      const ServerOutage.server(title: '서버 장애'),
    );
  });

  test('leaves out reports that are over, resolved or still to come', () {
    expect(
      read(
        _page([
          _report('지난 점검', endsAt: '2026-12-28T05:00:00.000Z'),
          _report('끝난 장애', state: 'resolved'),
          _report('다음 점검', startsAt: '2026-12-30T00:00:00.000Z'),
          _report(' '),
        ]),
      ),
      const ServerOutage.server(),
    );
  });

  test('reads the announcement without its links', () {
    expect(
      read(
        _page(
          [],
          announcement: '지금 <a href="https://example.test">복구</a> 중이에요',
        ),
      ),
      const ServerOutage.server(title: '지금 복구 중이에요'),
    );
    expect(read(_page([], announcement: '  ')), const ServerOutage.server());
  });

  test('is the server also where the page cannot be read', () {
    expect(read('<html>'), const ServerOutage.server());
    expect(read('[]'), const ServerOutage.server());
  });

  test('is the connection where even the page gives no answer', () async {
    Future<ServerOutage> find(Future<http.Response> Function() answer) =>
        ServerOutage.find(client: MockClient((_) => answer()), now: () => now);
    expect(
      await find(() async => throw http.ClientException('no route')),
      const ServerOutage.offline(),
    );
    expect(
      await find(() async => http.Response('', 502)),
      const ServerOutage.server(),
    );
    expect(
      await find(
        () async =>
            http.Response.bytes(utf8.encode(_page([_report('서버 장애')])), 200),
      ),
      const ServerOutage.server(title: '서버 장애'),
    );
  });
}
