import 'dart:async';
import 'dart:collection';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/controllers/widget_input_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  late List<Map<String, Object?>> sent;
  late Queue<Completer<RequestResult<int>>> replies;
  late List<(int, String, int)> kept;
  late WidgetInputSync sync;

  RequestFail failWith(int status) =>
      RequestFail(Response<dynamic>(statusCode: status));

  setUp(() {
    sent = [];
    replies = Queue();
    kept = [];
    sync = WidgetInputSync(
      save: (turnId, widgetId, inputs) {
        sent.add(inputs);
        final reply = Completer<RequestResult<int>>();
        replies.add(reply);
        return reply.future;
      },
      onSaved: (turnId, widgetId, revision) =>
          kept.add((turnId, widgetId, revision)),
      delay: const Duration(milliseconds: 100),
      retryDelays: const [
        Duration(milliseconds: 200),
        Duration(milliseconds: 400),
      ],
    );
  });

  tearDown(() => sync.close());

  Map<String, Object?> inputs(int volume) => {
    'state': {'volume': volume},
  };

  testWidgets('waits until the user stops, and sends the last', (tester) async {
    sync.edited(7, 'w_calc', inputs(1));
    await tester.pump(const Duration(milliseconds: 60));
    sync.edited(7, 'w_calc', inputs(2));
    await tester.pump(const Duration(milliseconds: 60));
    expect(sent, isEmpty);
    expect(sync.pending(7, 'w_calc'), isTrue);

    await tester.pump(const Duration(milliseconds: 60));
    expect(sent, [inputs(2)]);
    replies.removeFirst().complete(RequestSuccess(3));
    await tester.pump();
    expect(kept, [(7, 'w_calc', 3)]);
    expect(sync.pending(7, 'w_calc'), isFalse);
  });

  testWidgets('sends one at a time for a widget, the newest once the last is '
      'back', (tester) async {
    sync.edited(7, 'w_calc', inputs(1));
    await tester.pump(const Duration(milliseconds: 120));
    sync.edited(7, 'w_calc', inputs(2));
    sync.edited(7, 'w_calc', inputs(3));
    await tester.pump(const Duration(seconds: 1));
    expect(sent, [inputs(1)], reason: 'the first is still on its way');

    replies.removeFirst().complete(RequestSuccess(1));
    await tester.pump();
    expect(sync.pending(7, 'w_calc'), isTrue);
    await tester.pump(const Duration(milliseconds: 120));
    expect(sent, [inputs(1), inputs(3)]);

    // Another widget goes on its own.
    sync.edited(8, 'w_other', inputs(9));
    await tester.pump(const Duration(milliseconds: 120));
    expect(sent.last, inputs(9));
  });

  testWidgets('tries again while the connection is down, then gives up', (
    tester,
  ) async {
    sync.edited(7, 'w_calc', inputs(1));
    await tester.pump(const Duration(milliseconds: 120));
    replies.removeFirst().complete(failWith(0));
    await tester.pump();
    expect(sync.pending(7, 'w_calc'), isTrue);

    await tester.pump(const Duration(milliseconds: 220));
    expect(sent, hasLength(2));
    replies.removeFirst().complete(failWith(503));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    expect(sent, hasLength(3));
    replies.removeFirst().complete(failWith(0));
    await tester.pump();

    await tester.pump(const Duration(seconds: 5));
    expect(sent, hasLength(3), reason: 'out of tries');
    expect(sync.pending(7, 'w_calc'), isFalse);
    expect(kept, isEmpty);
  });

  testWidgets('a change made while waiting to try again goes in its place', (
    tester,
  ) async {
    sync.edited(7, 'w_calc', inputs(1));
    await tester.pump(const Duration(milliseconds: 120));
    replies.removeFirst().complete(failWith(0));
    await tester.pump();
    sync.edited(7, 'w_calc', inputs(2));
    await tester.pump(const Duration(milliseconds: 120));
    expect(sent, [inputs(1), inputs(2)]);
  });

  testWidgets('drops what the server turns down', (tester) async {
    sync.edited(7, 'w_calc', inputs(1));
    await tester.pump(const Duration(milliseconds: 120));
    replies.removeFirst().complete(failWith(404));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(sent, hasLength(1));
    expect(sync.pending(7, 'w_calc'), isFalse);

    // Nor when the account changed on the way.
    sync.edited(7, 'w_calc', inputs(2));
    await tester.pump(const Duration(milliseconds: 120));
    replies.removeFirst().complete(RequestFail(null));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(sent, hasLength(2));
  });

  testWidgets('sends what waits at once when asked to', (tester) async {
    sync.edited(7, 'w_calc', inputs(1));
    sync.flush();
    await tester.pump();
    expect(sent, [inputs(1)]);
  });

  testWidgets('sends nothing once closed', (tester) async {
    sync.edited(7, 'w_calc', inputs(1));
    sync.close();
    sync.edited(7, 'w_calc', inputs(2));
    await tester.pump(const Duration(seconds: 1));
    expect(sent, isEmpty);
  });
}
