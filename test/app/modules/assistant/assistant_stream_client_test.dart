import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/modules/assistant/data/assistant_stream_client.dart';
import 'package:duty_it/app/modules/assistant/data/sse_decoder.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_live_event.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SseDecoder', () {
    Future<List<SseMessage>> decode(List<List<int>> chunks) =>
        Stream.fromIterable(chunks).transform(const SseDecoder()).toList();

    test('reads events split anywhere, in any line ending', () async {
      final body = utf8.encode(
        '\uFEFF: ping\r\n\r\nid:1\r\nevent:text_delta\r\ndata:{"part":0,"text":"안녕"}\r\n\r\n'
        'event: status\ndata: {"text":"찾고 있어요"}\n\n'
        'event:done\rdata:{"status":"COMPLETED"}\r\r'
        'event:error\ndata:{"code":"X"}',
      );
      // One byte at a time splits every multi-byte character too.
      final messages = await decode([
        for (final byte in body) [byte],
      ]);
      expect(messages.map((m) => m.event), ['text_delta', 'status', 'done']);
      expect(messages.first.id, '1');
      expect(jsonDecode(messages.first.data), {'part': 0, 'text': '안녕'});
      expect(jsonDecode(messages[1].data), {'text': '찾고 있어요'});
    });

    test('joins data lines and skips events without data', () async {
      final messages = await decode([
        utf8.encode('event:a\n\ndata:one\ndata:two\n\n'),
      ]);
      expect(messages, hasLength(1));
      expect(messages.single.event, 'message');
      expect(messages.single.data, 'one\ntwo');
    });
  });

  group('AssistantStreamEvent', () {
    test('keeps the stream slot numbers of a snapshot', () {
      final event = AssistantStreamEvent.fromSse(
        SseMessage(
          event: 'snapshot',
          data: jsonEncode({
            'turnId': 7,
            'clientMessageId': 'c-1',
            'status': 'RUNNING',
            'statusText': '생각하고 있어요',
            'parts': [
              {'type': 'text', 'text': '', 'part': 0},
              {
                'type': 'widget',
                'widget': {'v': 1},
                'fallbackText': '위젯',
                'part': 1,
              },
              {'type': 'text', 'text': '이어서', 'part': 2},
              {'type': 'future_kind', 'part': 3},
              {'type': 'map', 'part': 4, 'fallbackText': '병동 위치: 본관 5층'},
            ],
          }),
        ),
      ) as SnapshotEvent;
      expect(event.turnId, 7);
      expect(event.parts.keys, [0, 1, 2, 4]);
      expect(event.parts[1], isA<WidgetPart>());
      expect((event.parts[2] as TextPart).text, '이어서');
      // A part of a newer kind shows as its text, in its own slot.
      final newer = event.parts[4] as WidgetPart;
      expect(newer.widget, isNull);
      expect(newer.fallbackText, '병동 위치: 본관 5층');
    });

    test('shows a part of a newer kind as the text it comes with', () {
      final event = AssistantStreamEvent.fromSse(
        SseMessage(
          event: 'map',
          data: jsonEncode({'part': 3, 'pins': [], 'fallbackText': '본관 5층'}),
        ),
      );
      expect(event, isA<PartEvent>());
      event as PartEvent;
      expect(event.part, 3);
      expect((event.value as WidgetPart).fallbackText, '본관 5층');
      // With no text, or no slot, there is nothing to show.
      for (final data in [
        {'part': 3, 'pins': []},
        {'part': 3, 'fallbackText': '  '},
        {'fallbackText': '본관 5층'},
      ]) {
        expect(
          AssistantStreamEvent.fromSse(
            SseMessage(event: 'map', data: jsonEncode(data)),
          ),
          isNull,
        );
      }
    });

    test('reads what to ask next as the last part', () {
      final event = AssistantStreamEvent.fromSse(
        SseMessage(
          event: 'suggestions',
          data: jsonEncode({
            'part': 2,
            'items': [
              {'label': '내일 근무', 'text': '내일 근무가 뭐야?'},
            ],
          }),
        ),
      );
      expect(event, isA<PartEvent>());
      final PartEvent(:part, :value) = event! as PartEvent;
      expect(part, 2);
      expect((value as SuggestionsPart).items.single.text, '내일 근무가 뭐야?');
    });

    test('ignores what it cannot read', () {
      expect(
        AssistantStreamEvent.fromSse(
          const SseMessage(event: 'text_delta', data: 'not json'),
        ),
        isNull,
      );
      expect(
        AssistantStreamEvent.fromSse(
          const SseMessage(event: 'brand_new', data: '{}'),
        ),
        isNull,
      );
    });
  });

  group('AssistantLiveEvent', () {
    AssistantLiveEvent? read(String event, Object? data) =>
        AssistantLiveEvent.fromSse(
          SseMessage(event: event, data: jsonEncode(data)),
        );

    test('reads a question asked and what was put in a widget', () {
      final hello =
          read('hello', {
                'latestTurnId': 9,
                'runningTurnId': null,
                'heartbeatSeconds': 15,
              })!
              as LiveHello;
      expect((hello.latestTurnId, hello.runningTurnId), (9, null));

      final turn =
          read('turn', {
                'turnId': 10,
                'clientMessageId': 'app.x.1',
                'userText': '국시 일정',
                'screen': 'JOBS',
                'status': 'RUNNING',
                'createdAt': '2026-12-22T09:00:00',
              })!
              as LiveTurn;
      expect(turn.item.turnId, 10);
      expect(turn.item.clientMessageId, 'app.x.1');
      expect(turn.item.userText, '국시 일정');
      expect(turn.item.screen, 'JOBS');
      expect(turn.item.status, 'RUNNING');
      expect(turn.item.parts, isEmpty);

      final inputs =
          read('widget_inputs', {
                'turnId': 10,
                'widgetId': 'w_quiz',
                'inputs': {
                  'quizzes': {
                    'root': {
                      'answers': {'q1': 'X'},
                    },
                  },
                },
                'revision': 3,
                'updatedAt': '2026-12-22T09:01:00',
                'deviceId': 'app-tablet',
              })!
              as LiveWidgetInputs;
      expect((inputs.turnId, inputs.widgetId), (10, 'w_quiz'));
      expect(inputs.inputs.revision, 3);
      expect(inputs.inputs.inputs['quizzes'], isA<Map>());
      expect(inputs.deviceId, 'app-tablet');
    });

    test('reads that the conversation changed', () {
      expect(read('history_changed', {}), isA<LiveHistoryChanged>());
    });

    test('ignores what it cannot read, and what it does not know', () {
      expect(read('turn', {'turnId': 10}), isNull);
      expect(read('widget_inputs', {'turnId': 10, 'widgetId': 'w'}), isNull);
      expect(read('memory_changed', {'id': 1}), isNull);
      expect(
        AssistantLiveEvent.fromSse(
          const SseMessage(event: 'hello', data: 'not json'),
        ),
        isNull,
      );
    });
  });

  group('AssistantStreamClient', () {
    late HttpServer server;
    late List<HttpRequest> requests;
    late Future<void> Function(HttpRequest) handle;

    setUp(() async {
      requests = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        requests.add(request);
        await handle(request);
      });
    });

    tearDown(() => server.close(force: true));

    AssistantStreamClient client({
      Duration idle = const Duration(seconds: 5),
      List<bool>? refreshes,
    }) => AssistantStreamClient(
      baseUrl: 'http://127.0.0.1:${server.port}/api/',
      userAgent: 'test',
      idleTimeout: idle,
      token: ({bool refresh = false}) async {
        refreshes?.add(refresh);
        return refresh ? 'fresh' : 'stale';
      },
    );

    Future<void> sse(HttpRequest request, List<String> frames) async {
      // Hand every frame over at once, as the server's proxy is told to.
      request.response.bufferOutput = false;
      request.response.headers.contentType = ContentType(
        'text',
        'event-stream',
        charset: 'utf-8',
      );
      for (final frame in frames) {
        request.response.write(frame);
        await request.response.flush();
      }
      await request.response.close();
    }

    test('asks with the question and hands events on as they come', () async {
      String? body;
      handle = (request) async {
        body = await utf8.decoder.bind(request).join();
        await sse(request, [
          'id:0\nevent:snapshot\ndata:{"turnId":3,"status":"RUNNING","parts":[]}\n\n',
          ': ping\n\n',
          'id:1\nevent:text_delta\ndata:{"part":0,"text":"안녕하세요"}\n\n',
          'id:2\nevent:done\ndata:{"turnId":3,"status":"COMPLETED","quota":{"limit":30,"used":1,"remaining":29}}\n\n',
        ]);
      };
      final events = await client()
          .ask(clientMessageId: 'c-1', text: '안녕', screen: 'JOBS')
          .toList();
      expect(requests.single.uri.path, '/api/v1/assistant/messages');
      expect(requests.single.headers.value('authorization'), 'Bearer stale');
      expect(jsonDecode(body!), {
        'clientMessageId': 'c-1',
        'text': '안녕',
        'screen': 'JOBS',
      });
      expect(events.map((e) => e.runtimeType), [
        SnapshotEvent,
        TextDeltaEvent,
        DoneEvent,
      ]);
      expect((events.last as DoneEvent).quota?.remaining, 29);
    });

    test('reads the live events, ping by ping', () async {
      handle = (request) => sse(request, [
        'event:hello\ndata:{"latestTurnId":4,"runningTurnId":null}\n\n',
        ': ping\n\n',
        'event:turn\ndata:{"turnId":5,"clientMessageId":"c-5","userText":"질문","status":"RUNNING"}\n\n',
        'event:someday\ndata:{}\n\n',
      ]);
      final events = await client().events().toList();
      expect(requests.single.method, 'GET');
      expect(requests.single.uri.path, '/api/v1/assistant/events');
      expect(events.map((e) => e.runtimeType), [LiveHello, LiveTurn]);
    });

    test('signs in again once when the token is turned down', () async {
      final refreshes = <bool>[];
      handle = (request) async {
        if (request.headers.value('authorization') == 'Bearer stale') {
          request.response.statusCode = 401;
          await request.response.close();
          return;
        }
        await sse(request, [
          'event:snapshot\ndata:{"turnId":5,"status":"COMPLETED","parts":[]}\n\n',
          'event:done\ndata:{"turnId":5,"status":"COMPLETED"}\n\n',
        ]);
      };
      final events = await client(refreshes: refreshes).follow(5).toList();
      expect(refreshes, [false, true]);
      expect(requests.map((r) => r.uri.path).toSet(), {
        '/api/v1/assistant/turns/5/stream',
      });
      expect(events.last, isA<DoneEvent>());
    });

    test(
      'takes a token it cannot have for now for a broken connection',
      () async {
        final stream = AssistantStreamClient(
          baseUrl: 'http://127.0.0.1:${server.port}/api/',
          userAgent: 'test',
          token: ({bool refresh = false}) async =>
              throw const SocketException('offline'),
        ).follow(1);
        await expectLater(
          stream.toList(),
          throwsA(
            isA<AssistantStreamException>()
                .having(
                  (e) => e.failure,
                  'failure',
                  AssistantStreamFailure.network,
                )
                .having((e) => e.retryable, 'retryable', isTrue),
          ),
        );
        expect(requests, isEmpty);
      },
    );

    test('tells a missing assistant apart from a broken connection', () async {
      handle = (request) async {
        request.response.statusCode = 404;
        request.response.headers.contentType = ContentType.json;
        request.response.write('{"code":"NOT_FOUND","message":"없어요"}');
        await request.response.close();
      };
      await expectLater(
        client().follow(1).toList(),
        throwsA(
          isA<AssistantStreamException>()
              .having(
                (e) => e.failure,
                'failure',
                AssistantStreamFailure.notFound,
              )
              .having((e) => e.code, 'code', 'NOT_FOUND'),
        ),
      );
    });

    test('gives up on a stream that falls silent', () async {
      final hold = Completer<void>();
      addTearDown(() {
        if (!hold.isCompleted) hold.complete();
      });
      handle = (request) async {
        request.response.bufferOutput = false;
        request.response.headers.contentType = ContentType(
          'text',
          'event-stream',
        );
        request.response.write(
          'event:snapshot\ndata:{"turnId":1,"status":"RUNNING","parts":[]}\n\n',
        );
        await request.response.flush();
        await hold.future;
      };
      final events = <AssistantStreamEvent>[];
      await expectLater(
        client(idle: const Duration(milliseconds: 300))
            .follow(1)
            .forEach(events.add),
        throwsA(
          isA<AssistantStreamException>().having(
            (e) => e.failure,
            'failure',
            AssistantStreamFailure.idle,
          ),
        ),
      );
      expect(events.single, isA<SnapshotEvent>());
    });

    test('closes the connection when the listener leaves', () async {
      final closed = Completer<void>();
      handle = (request) async {
        request.response.bufferOutput = false;
        request.response.headers.contentType = ContentType(
          'text',
          'event-stream',
        );
        request.response.write(
          'event:snapshot\ndata:{"turnId":1,"status":"RUNNING","parts":[]}\n\n',
        );
        void finish([Object? _]) {
          if (!closed.isCompleted) closed.complete();
        }

        unawaited(request.response.done.then(finish, onError: finish));
        // Keep pinging, as the server does, until the client goes away.
        for (var i = 0; i < 250 && !closed.isCompleted; i++) {
          try {
            request.response.write(': ping\n\n');
          } catch (_) {
            finish();
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      };
      final first = Completer<void>();
      final subscription = client().follow(1).listen((_) {
        if (!first.isCompleted) first.complete();
      });
      await first.future;
      await subscription.cancel();
      await closed.future.timeout(const Duration(seconds: 5));
    });
  });
}
