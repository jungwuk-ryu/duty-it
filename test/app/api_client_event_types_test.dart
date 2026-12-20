import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api(this.status, {this.body, this.etag})
    : super(currentFirebaseUser: () => null);

  final int status;
  final String? body;
  final String? etag;
  String? path;
  Map<String, String>? sentHeaders;

  @override
  Future<Response<T>> get<T>(
    String url, {
    Map<String, String>? headers,
    String? contentType,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
  }) async {
    path = url;
    sentHeaders = headers;
    return Response<T>(
      statusCode: status,
      bodyString: body,
      headers: {'etag': ?etag},
    );
  }
}

void main() {
  test('the list is read with the unusable entries left out', () async {
    final api = _Api(
      200,
      body:
          '[{"code":"CONFERENCE","name":"컨퍼런스/학술대회","description":" ",'
          '"displayOrder":10},{"code":"lower","name":"x"},{"code":"ETC"},'
          '{"code":"INTERNSHIP","name":" 인턴십·수련 ","displayOrder":95}]',
      etag: 'W/"a"',
    );
    final answer = await api.getEventTypes();
    expect(api.path, '/v1/event-types');
    expect(api.sentHeaders, isEmpty);
    expect(answer, isA<EventTypesListed>());
    answer as EventTypesListed;
    expect(answer.etag, 'W/"a"');
    expect(answer.types, const [
      EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
      EventTypeInfo(code: 'INTERNSHIP', name: '인턴십·수련', displayOrder: 95),
    ]);
  });

  test('a kept list is confirmed with its tag', () async {
    final api = _Api(304);
    final answer = await api.getEventTypes(etag: 'W/"a"');
    expect(api.sentHeaders, {'If-None-Match': 'W/"a"'});
    expect(answer, isA<EventTypesUnchanged>());
  });

  test('a 304 to a request without a tag is no answer', () async {
    expect(await _Api(304).getEventTypes(), isA<EventTypesUnavailable>());
  });

  test('a server without the list answers as one that keeps no list', () async {
    for (final status in [401, 404, 405, 410]) {
      expect(
        await _Api(status).getEventTypes(etag: 'W/"a"'),
        isA<EventTypesNotListed>(),
        reason: '$status',
      );
    }
  });

  test('other failures and unreadable bodies are no answer for now', () async {
    for (final status in [0, 403, 408, 429, 500, 503]) {
      expect(
        await _Api(status).getEventTypes(),
        isA<EventTypesUnavailable>(),
        reason: '$status',
      );
    }
    for (final body in [null, '', 'not json', '{}', '[]', '[{"code":"A"}]']) {
      expect(
        await _Api(200, body: body).getEventTypes(),
        isA<EventTypesUnavailable>(),
        reason: '$body',
      );
    }
  });
}
