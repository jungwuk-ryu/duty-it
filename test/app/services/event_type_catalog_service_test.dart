import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api() : super(currentFirebaseUser: () => null);

  final answers = <FutureOr<EventTypeListAnswer> Function()>[];
  final sentTags = <String?>[];

  void answer(EventTypeListAnswer answer) => answers.add(() => answer);

  @override
  Future<EventTypeListAnswer> getEventTypes({String? etag}) async {
    sentTags.add(etag);
    if (answers.isEmpty) return const EventTypesUnavailable();
    return answers.removeAt(0)();
  }
}

const _internship = EventTypeInfo(
  code: 'INTERNSHIP',
  name: '인턴십·수련',
  displayOrder: 95,
);

final _serverTypes = [
  const EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
  const EventTypeInfo(code: 'TRAINING', name: '연수', displayOrder: 90),
  _internship,
  const EventTypeInfo(code: 'ETC', name: '기타', displayOrder: 110),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Api api;
  late LocalBox box;
  late DateTime now;

  setUpAll(() async {
    await LocalBox.init(EventTypeCatalogService.storageBoxName);
  });

  setUp(() async {
    Get.reset();
    box = LocalBox(EventTypeCatalogService.storageBoxName);
    await box.erase();
    api = _Api();
    now = DateTime(2026, 12, 20, 9);
  });

  tearDown(() async {
    await Get.delete<EventTypeCatalogService>(force: true);
    Get.reset();
  });

  EventTypeCatalogService start() =>
      Get.put(EventTypeCatalogService(api: api, box: box, now: () => now));

  Future<void> keep(
    List<EventTypeInfo> types, {
    required Duration age,
    String? etag = 'W/"kept"',
  }) => box.write('catalog', {
    'listed': true,
    'types': [for (final type in types) type.toJson()],
    'etag': ?etag,
    'readAt': now.subtract(age).millisecondsSinceEpoch,
  });

  List<String> codes(EventTypeCatalogService service) => [
    for (final type in service.catalog.types) type.code,
  ];

  test('the built-in types stand in until the server list arrives', () async {
    api.answer(EventTypesListed(_serverTypes, etag: 'W/"a"'));
    final service = start();
    expect(service.catalog, EventTypeCatalog.builtIn);

    await pumpEventQueue();
    expect(service.catalog.listed, isTrue);
    expect(codes(service), ['CONFERENCE', 'TRAINING', 'INTERNSHIP', 'ETC']);
    expect(api.sentTags, [null]);
    final kept = box.read<Map>('catalog')!;
    expect(kept['etag'], 'W/"a"');
    expect(kept['listed'], isTrue);
    expect((kept['types'] as List).length, 4);
  });

  test(
    'a kept list shows at once, and an unreachable server keeps it',
    () async {
      await keep(_serverTypes, age: const Duration(minutes: 10));
      api.answer(const EventTypesUnavailable());
      final service = start();
      expect(codes(service), ['CONFERENCE', 'TRAINING', 'INTERNSHIP', 'ETC']);

      await pumpEventQueue();
      expect(api.sentTags, ['W/"kept"']);
      expect(codes(service), ['CONFERENCE', 'TRAINING', 'INTERNSHIP', 'ETC']);
    },
  );

  test('a list under five minutes old is not read again', () async {
    await keep(_serverTypes, age: const Duration(minutes: 4));
    final service = start();
    await pumpEventQueue();
    expect(api.sentTags, isEmpty);
    expect(service.catalog.listed, isTrue);
  });

  test('an unchanged list is confirmed with its tag and stays fresh for five minutes', () async {
    await keep(_serverTypes, age: const Duration(minutes: 6));
    api.answer(const EventTypesUnchanged());
    final service = start();
    await pumpEventQueue();
    expect(api.sentTags, ['W/"kept"']);
    expect(codes(service), ['CONFERENCE', 'TRAINING', 'INTERNSHIP', 'ETC']);

    now = now.add(const Duration(minutes: 4, seconds: 59));
    await service.refreshIfStale();
    expect(api.sentTags, hasLength(1));

    now = now.add(const Duration(seconds: 1));
    api.answer(EventTypesListed([_internship], etag: 'W/"b"'));
    await service.refreshIfStale();
    expect(api.sentTags, ['W/"kept"', 'W/"kept"']);
    expect(codes(service), ['INTERNSHIP']);
    expect(box.read<Map>('catalog')!['etag'], 'W/"b"');
  });

  test('a failed read is tried again after 30 seconds, not before', () async {
    final service = start();
    await pumpEventQueue();
    expect(api.sentTags, hasLength(1));
    expect(service.catalog, EventTypeCatalog.builtIn);

    now = now.add(const Duration(seconds: 29));
    await service.refreshIfStale();
    expect(api.sentTags, hasLength(1));

    now = now.add(const Duration(seconds: 1));
    api.answer(EventTypesListed(_serverTypes));
    await service.refreshIfStale();
    expect(api.sentTags, hasLength(2));
    expect(service.catalog.listed, isTrue);
  });

  test('calls during a read share it', () async {
    final answer = Completer<EventTypeListAnswer>();
    api.answers.add(() => answer.future);
    final service = start();
    await pumpEventQueue();
    final first = service.refreshIfStale();
    final second = service.refreshIfStale();
    answer.complete(EventTypesListed(_serverTypes));
    await Future.wait([first, second]);
    expect(api.sentTags, hasLength(1));
    expect(service.catalog.listed, isTrue);
  });

  test('a server without a list gives the built-in types, and no tag is sent to it', () async {
    await keep(_serverTypes, age: const Duration(minutes: 6));
    api.answer(const EventTypesNotListed());
    final service = start();
    await pumpEventQueue();
    expect(service.catalog, EventTypeCatalog.builtIn);
    expect(box.read<Map>('catalog')!['listed'], isFalse);

    now = now.add(const Duration(minutes: 5));
    await service.refreshIfStale();
    expect(api.sentTags, ['W/"kept"', null]);
  });

  test('a 304 for a list the app does not hold counts as no answer', () async {
    api.answer(const EventTypesUnchanged());
    final service = start();
    await pumpEventQueue();
    expect(service.catalog, EventTypeCatalog.builtIn);

    now = now.add(const Duration(seconds: 30));
    await service.refreshIfStale();
    expect(api.sentTags, [null, null]);
  });

  test('an unusable kept list is ignored and read again at once', () async {
    await box.write('catalog', {'listed': true, 'types': 'x', 'readAt': 1});
    final service = start();
    expect(service.catalog, EventTypeCatalog.builtIn);
    await pumpEventQueue();
    expect(api.sentTags, [null]);
  });

  test('a timestamp outside DateTime range cannot stop startup', () async {
    await box.write('catalog', {
      'listed': true,
      'types': [_internship.toJson()],
      'etag': 'W/"kept"',
      'readAt': 1797738845000000000,
    });
    api.answer(EventTypesListed(_serverTypes));
    final service = start();
    expect(service.catalog, EventTypeCatalog.builtIn);
    await pumpEventQueue();
    expect(api.sentTags, [null]);
    expect(service.catalog, EventTypeCatalog.listed(_serverTypes));
  });

  test('a partially unreadable list is replaced without its tag', () async {
    await box.write('catalog', {
      'listed': true,
      'types': [_internship.toJson(), {'code': 'ETC'}],
      'etag': 'W/"kept"',
      'readAt': now.millisecondsSinceEpoch,
    });
    final service = start();
    await pumpEventQueue();
    expect(service.catalog, EventTypeCatalog.builtIn);
    expect(api.sentTags, [null]);
  });

  test('a malformed cached tag does not block refreshing valid types', () async {
    await keep(_serverTypes, age: const Duration(hours: 1), etag: 'a\nb');
    final service = start();
    await pumpEventQueue();
    expect(service.catalog, EventTypeCatalog.listed(_serverTypes));
    expect(api.sentTags, [null]);
  });

  test('a clock set back does not make the kept list look fresh', () async {
    await keep(_serverTypes, age: const Duration(hours: -1));
    start();
    await pumpEventQueue();
    expect(api.sentTags, ['W/"kept"']);
  });

  test('coming back to the app reads a stale list again', () async {
    api.answer(EventTypesListed(_serverTypes, etag: 'W/"a"'));
    final service = start();
    await pumpEventQueue();

    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(api.sentTags, [null]);

    now = now.add(const Duration(minutes: 5));
    service.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(api.sentTags, [null, 'W/"a"']);
  });

  test('a thrown request keeps the list and counts as no answer', () async {
    await keep(_serverTypes, age: const Duration(minutes: 6));
    api.answers.add(() => throw StateError('offline'));
    final service = start();
    await pumpEventQueue();
    expect(service.catalog.listed, isTrue);

    now = now.add(const Duration(seconds: 29));
    await service.refreshIfStale();
    expect(api.sentTags, hasLength(1));
  });

  group('names', () {
    test(
      'an event shows the name sent with it, else its code from the list',
      () async {
        await keep(_serverTypes, age: Duration.zero);
        start();
        expect(
          const Event(
            id: 1,
            eventTypeCode: 'INTERNSHIP',
            eventTypeName: '인턴십',
          ).typeName,
          '인턴십',
        );
        expect(
          const Event(id: 2, eventTypeCode: 'INTERNSHIP').typeName,
          '인턴십·수련',
        );
        expect(const Event(id: 3, eventTypeCode: 'CONTEST').typeName, '공모전');
        expect(const Event(id: 4, eventTypeCode: 'NEW_KIND').typeName, '기타');
      },
    );

    test('names work before the list is registered', () {
      expect(EventTypeCatalogService.nameFor('SEMINAR'), '세미나');
      expect(EventTypeCatalogService.nameFor('INTERNSHIP'), '기타');
    });

    test('event cards shorten only the conference name', () {
      expect(compactEventTypeName('컨퍼런스/학술대회'), '학술대회');
      expect(compactEventTypeName('인턴십·수련'), '인턴십·수련');
    });
  });
}
