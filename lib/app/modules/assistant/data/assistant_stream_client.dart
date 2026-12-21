import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/modules/assistant/data/sse_decoder.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_live_event.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:http/http.dart' as http;

/// Why a stream could not be read to its end.
enum AssistantStreamFailure {
  /// No connection, or it broke. Worth trying again.
  network,

  /// Nothing came, not even the server's ping, for too long.
  idle,

  /// Still not signed in after signing in again.
  unauthorized,

  /// This server has no assistant.
  notFound,

  /// The server answered with an error instead of a stream.
  server,
}

class AssistantStreamException implements Exception {
  const AssistantStreamException(
    this.failure, {
    this.statusCode,
    this.code,
    this.message,
  });

  final AssistantStreamFailure failure;
  final int? statusCode;
  final String? code;
  final String? message;

  bool get retryable =>
      failure == AssistantStreamFailure.network ||
      failure == AssistantStreamFailure.idle ||
      (failure == AssistantStreamFailure.server &&
          (statusCode == null || statusCode! >= 500 || statusCode == 408));

  @override
  String toString() =>
      'AssistantStreamException($failure, $statusCode, $code, $message)';
}

/// Signs requests for the signed-in user. [refresh] signs in again first,
/// after the server turned the last token down. Null when there is no one
/// to sign in as; an error when signing in could not finish for now, which
/// is tried again like a broken connection.
typedef AssistantTokenProvider = Future<String?> Function({bool refresh});

/// Opens the assistant's answer streams, and the one that tells what
/// happens in the conversation on the user's other phones.
///
/// GetConnect hands a body over only once it has all of it, so the streams
/// are read with `package:http` instead: each event is handed on as it
/// arrives. Every stream has its own client, so cancelling a subscription
/// closes its connection at once.
class AssistantStreamClient {
  AssistantStreamClient({
    required this.baseUrl,
    required this.token,
    required this.userAgent,
    http.Client Function()? clientFactory,
    this.connectTimeout = const Duration(seconds: 20),
    this.idleTimeout = const Duration(seconds: 45),
  }) : _clientFactory = clientFactory ?? http.Client.new;

  /// The API's base, such as `https://host/api`, the way `.env` names it.
  final String baseUrl;
  final AssistantTokenProvider token;
  final String userAgent;
  final http.Client Function() _clientFactory;
  final Duration connectTimeout;

  /// The server pings every 15 seconds on each stream.
  final Duration idleTimeout;

  /// Asks a question. Sending the same [clientMessageId] again joins that
  /// question's answer instead of asking anew.
  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  }) => _open(
    'POST',
    '/v1/assistant/messages',
    body: jsonEncode({
      'clientMessageId': clientMessageId,
      'text': text,
      'screen': ?screen,
      'ref': ?ref,
    }),
    read: AssistantStreamEvent.fromSse,
  );

  /// Joins an answer again, from a snapshot of what it has so far.
  Stream<AssistantStreamEvent> follow(int turnId) => _open(
    'GET',
    '/v1/assistant/turns/$turnId/stream',
    read: AssistantStreamEvent.fromSse,
  );

  /// What happens in the user's conversation from now on, on any phone: a
  /// question asked, a widget filled in. The server closes it now and then,
  /// to be opened again.
  Stream<AssistantLiveEvent> events() =>
      _open('GET', '/v1/assistant/events', read: AssistantLiveEvent.fromSse);

  Uri _uri(String path) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$base$path');
  }

  /// A stream of the events [read] makes of what the server sends, leaving
  /// out those it gives null for.
  Stream<T> _open<T extends Object>(
    String method,
    String path, {
    String? body,
    required T? Function(SseMessage message) read,
  }) {
    late final StreamController<T> controller;
    http.Client? client;
    StreamSubscription<SseMessage>? subscription;
    Timer? idle;
    var closed = false;

    void stop() {
      idle?.cancel();
      closed = true;
      client?.close();
      client = null;
    }

    void fail(Object error, [StackTrace? stackTrace]) {
      if (closed) return;
      stop();
      controller.addError(_classify(error), stackTrace);
      unawaited(controller.close());
    }

    void watch() {
      idle?.cancel();
      idle = Timer(idleTimeout, () {
        unawaited(subscription?.cancel());
        fail(const AssistantStreamException(AssistantStreamFailure.idle));
      });
    }

    Future<http.StreamedResponse> send(String bearer) {
      final request = http.Request(method, _uri(path))
        ..headers.addAll({
          HttpHeaders.acceptHeader: 'text/event-stream',
          HttpHeaders.authorizationHeader: 'Bearer $bearer',
          HttpHeaders.cacheControlHeader: 'no-cache',
          HttpHeaders.userAgentHeader: userAgent,
        });
      if (body != null) {
        request.headers[HttpHeaders.contentTypeHeader] =
            'application/json; charset=utf-8';
        request.body = body;
      }
      return client!.send(request).timeout(connectTimeout);
    }

    Future<void> start() async {
      try {
        var bearer = await token();
        if (closed) return;
        if (bearer == null) {
          throw const AssistantStreamException(
            AssistantStreamFailure.unauthorized,
          );
        }
        client = _clientFactory();
        var response = await send(bearer);
        if (closed) return;
        if (response.statusCode == HttpStatus.unauthorized) {
          unawaited(response.stream.drain<void>().catchError((_) {}));
          bearer = await token(refresh: true);
          if (closed) return;
          if (bearer == null) {
            throw const AssistantStreamException(
              AssistantStreamFailure.unauthorized,
            );
          }
          response = await send(bearer);
          if (closed) return;
        }
        final type = response.headers[HttpHeaders.contentTypeHeader] ?? '';
        if (response.statusCode != HttpStatus.ok ||
            !type.contains('text/event-stream')) {
          throw await _failureOf(response);
        }
        watch();
        subscription = response.stream
            .map((chunk) {
              watch();
              return chunk;
            })
            .transform(const SseDecoder())
            .listen(
              (message) {
                final event = read(message);
                if (event != null && !closed) controller.add(event);
              },
              onError: fail,
              onDone: () {
                if (closed) return;
                stop();
                unawaited(controller.close());
              },
              cancelOnError: true,
            );
      } catch (error, stackTrace) {
        fail(error, stackTrace);
      }
    }

    controller = StreamController<T>(
      onListen: () => unawaited(start()),
      onCancel: () async {
        final listening = subscription;
        stop();
        await listening?.cancel();
      },
    );
    return controller.stream;
  }

  static Future<AssistantStreamException> _failureOf(
    http.StreamedResponse response,
  ) async {
    String? code;
    String? message;
    try {
      final text = await response.stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(const Duration(seconds: 5));
      final json = asJsonMap(text.length > 20000 ? null : text);
      code = asText(json?['code']);
      message = asText(json?['message']);
    } catch (_) {
      // The status alone says enough.
    }
    final status = response.statusCode;
    return AssistantStreamException(
      switch (status) {
        HttpStatus.unauthorized ||
        HttpStatus.forbidden => AssistantStreamFailure.unauthorized,
        HttpStatus.notFound => AssistantStreamFailure.notFound,
        _ => AssistantStreamFailure.server,
      },
      statusCode: status,
      code: code,
      message: message,
    );
  }

  static AssistantStreamException _classify(Object error) => switch (error) {
    AssistantStreamException() => error,
    TimeoutException() => const AssistantStreamException(
      AssistantStreamFailure.network,
    ),
    _ => const AssistantStreamException(AssistantStreamFailure.network),
  };
}
