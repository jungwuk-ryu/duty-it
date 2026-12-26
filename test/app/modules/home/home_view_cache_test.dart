import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/events_page_info.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/storage/box_io.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/home/cache/home_view_cache.dart';
import 'package:flutter_test/flutter_test.dart';

class _Storage extends Fake implements LocalBox {
  final values = <String, dynamic>{};
  bool full = false;

  @override
  T? read<T>(String key) => values[key] as T?;

  @override
  bool hasData(String key) => values.containsKey(key);

  @override
  Future<void> write(String key, dynamic value) async {
    if (full) throw StateError('Disk full');
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    if (full) throw StateError('Disk full');
    values.remove(key);
  }
}

void main() {
  const key = 'events_snapshot_v2';
  const page = EventsResponse(
    events: [Event(id: 3)],
    pageInfo: EventsPageInfo(hasNext: false, nextCursor: null, pageSize: 5),
    reqUrl: 'https://api.example.test/v2/events?size=5&bookmarked=false',
  );
  late _Storage box;
  late HomeViewCache cache;
  late Map<String, dynamic> row;

  setUp(() async {
    box = _Storage();
    cache = HomeViewCache(box: box);
    await cache.saveEvents('A', page);
    row = box.values[key];
  });

  test(
    'a 1.6 home file never supplies a private page or its old request',
    () async {
      final directory = await Directory.systemTemp.createTemp('home-upgrade-');
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/homeContainer';
      final old = jsonEncode({
        'event_list': {
          'content': [
            {'id': 15, 'title': '예전 행사', 'isBookmarked': true},
          ],
          'pageInfo': {'hasNext': false, 'nextCursor': null, 'pageSize': 5},
        },
        'last_update': DateTime.now().millisecondsSinceEpoch,
        'request_url': 'https://api.example.test/v2/events?bookmarked=true',
        'unrelated': 'keep',
      });
      await File('$path.gs').writeAsString(old);
      await File('$path.bak').writeAsString(old);
      Future<LocalBox> open() async {
        final storage = LocalBox.open(
          BoxStorage(HomeViewCache.boxName, directory: () async => directory),
        );
        expect(await storage.initStorage, isTrue);
        return storage;
      }

      final upgraded = HomeViewCache(box: await open());
      for (final uid in ['A', 'B', null]) {
        expect(upgraded.getEvents(uid), isNull);
        expect(upgraded.getEventsPath(uid), isNull);
      }
      await upgraded.saveEvents('A', page);
      final storage = await open();
      final reopened = HomeViewCache(box: storage);
      expect(reopened.getEvents('A')?.events.single.id, 3);
      expect(reopened.getEvents('B'), isNull);
      expect(storage.read('unrelated'), 'keep');
      expect(storage.keys, unorderedEquals([key, 'unrelated']));
      expect(await File('$path.bak').exists(), isFalse);
    },
  );

  test('drops only bad or expired previews without replaying them', () async {
    box.values['unrelated'] = 23;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final bad in [
      {...row, 'savedAt': now - const Duration(days: 7).inMilliseconds},
      {...row, 'savedAt': now + const Duration(days: 1).inMilliseconds},
      {...row, 'savedAt': 9223372036854775807},
      {...row, 'response': 'old schema'},
      for (final event in [
        {'id': 1.9},
        {'id': -2},
        {'id': 3, 'title': 1},
        {'id': 3, 'startAt': 'invalid'},
        {'id': 3, 'title': '가' * 90000},
      ])
        {
          ...row,
          'response': {
            ...page.toJson(),
            'content': [event],
          },
        },
      for (final query in [
        'size=5&size=50000',
        'cursor=next',
        'searchKeyword=test',
        'bookmarked=true',
        'size=%FF',
      ])
        {...row, 'requestUrl': '/v2/events?$query'},
    ]) {
      box.values[key] = bad;
      var requests = 0;
      await cache.refresh(
        uid: 'A',
        isCurrent: () => true,
        load: (_) async {
          requests++;
          return page;
        },
      );
      expect(requests, 0);
      expect(box.values.containsKey(key), isFalse);
      expect(cache.getEvents('A'), isNull);
      expect(box.values['unrelated'], 23);
    }
  });

  test(
    'oversized and malformed refreshes leave the last good page intact',
    () async {
      await cache.refresh(
        uid: 'A',
        isCurrent: () => true,
        load: (_) async => throw const FormatException(),
      );
      for (final answer in [
        page.copyWith(events: [Event(id: 4, thumbnail: 'a' * 300000)]),
        page.copyWith(
          events: List.generate(51, (index) => Event(id: index + 1)),
        ),
        page.copyWith(pageInfo: page.pageInfo.copyWith(hasNext: true)),
        page.copyWith(reqUrl: '/v2/events?size=100000000'),
        page.copyWith(reqUrl: ''),
        page.copyWith(events: [const Event(id: 0)]),
      ]) {
        await cache.refresh(
          uid: 'A',
          isCurrent: () => true,
          load: (_) async => answer,
        );
        expect(box.values[key], same(row));
      }
    },
  );

  test(
    'background fetch never reverts a newer bookmark or renews its age',
    () async {
      final pending = Completer<EventsResponse>();
      final refresh = cache.refresh(
        uid: 'A',
        isCurrent: () => true,
        load: (_) => pending.future,
      );
      await cache.applyBookmark('A', 3, true);
      pending.complete(page);
      await refresh;
      expect(cache.getEvents('A')!.events.single.isBookmarked, isTrue);
      expect(box.values[key]['savedAt'], row['savedAt']);
    },
  );

  test(
    'storage failures do not fail live actions or background refresh',
    () async {
      box.full = true;
      await cache.applyBookmark('A', 3, true);
      await cache.refresh(
        uid: 'A',
        isCurrent: () => true,
        load: (_) async => page,
      );
      box.values[key] = 'invalid';
      expect(cache.getEvents('A'), isNull);
      await pumpEventQueue();
    },
  );
}
