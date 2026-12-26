import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EventTypeCatalog', () {
    test('an out-of-range order cannot break loading the list', () {
      final answer = EventTypeListAnswer.fromBody(
        '[{"code":"ETC","name":"기타","displayOrder":1e309},'
        '{"code":"SEMINAR","name":"세미나","displayOrder":-1}]',
      ) as EventTypesListed;
      expect(answer.types.first.displayOrder, 0);
      final catalog = EventTypeCatalog.listed(answer.types);
      expect(catalog.types.map((e) => e.code), ['SEMINAR', 'ETC']);
    });

    test(
      'the server list keeps its order, then the first of a repeated code',
      () {
        final catalog = EventTypeCatalog.listed(const [
          EventTypeInfo(code: 'ETC', name: '기타', displayOrder: 110),
          EventTypeInfo(code: 'SEMINAR', name: '세미나', displayOrder: 20),
          EventTypeInfo(code: 'WEBINAR', name: '웨비나', displayOrder: 20),
          EventTypeInfo(code: 'SEMINAR', name: '세미나 2', displayOrder: 1),
        ]);
        expect(catalog.listed, isTrue);
        expect(catalog.types.map((type) => type.code), [
          'SEMINAR',
          'WEBINAR',
          'ETC',
        ]);
        expect(catalog.nameOf('SEMINAR'), '세미나');
      },
    );

    test('names fall back to the built-in name, then 기타', () {
      final catalog = EventTypeCatalog.listed(const [
        EventTypeInfo(code: 'CONTEST', name: '공모전·대회'),
      ]);
      expect(catalog.nameOf('CONTEST'), '공모전·대회');
      expect(catalog.nameOf('VOLUNTEER'), '봉사');
      expect(catalog.nameOf('UNKNOWN'), '기타');
    });

    test('the built-in types are every type the app had', () {
      final builtIn = EventTypeCatalog.builtIn;
      expect(builtIn.listed, isFalse);
      expect(builtIn.types.map((type) => type.code), [
        for (final type in EventType.values) type.name,
      ]);
      expect(builtIn.nameOf('CONFERENCE'), '컨퍼런스/학술대회');
    });

    test('a query has the chosen types the list offers, in its order', () {
      final listed = EventTypeCatalog.listed(const [
        EventTypeInfo(code: 'CONFERENCE', name: '컨퍼런스/학술대회', displayOrder: 10),
        EventTypeInfo(code: 'INTERNSHIP', name: '인턴십·수련', displayOrder: 95),
      ]);
      expect(
        listed.queryFor({'INTERNSHIP', 'REMOVED', 'CONFERENCE'}),
        const EventTypeQuery(['CONFERENCE', 'INTERNSHIP'], exact: true),
      );
      expect(listed.queryFor({}).codes, isEmpty);
      expect(
        EventTypeCatalog.builtIn.queryFor({'INTERNSHIP', 'TRAINING'}),
        const EventTypeQuery(['TRAINING'], exact: false),
      );
      expect(EventTypeQuery.all.codes, isEmpty);
    });
  });

  group('Event', () {
    test('reads the exact type and its name, else the legacy type', () {
      final current = Event.fromJson({
        'id': 1,
        'eventType': 'TRAINING',
        'eventTypeCode': 'INTERNSHIP',
        'eventTypeName': ' 인턴십·수련 ',
      });
      expect(current.eventTypeCode, 'INTERNSHIP');
      expect(current.eventTypeName, '인턴십·수련');
      expect(current.legacyEventType, 'TRAINING');

      final legacy = Event.fromJson({'id': 2, 'eventType': 'SEMINAR'});
      expect(legacy.eventTypeCode, 'SEMINAR');
      expect(legacy.eventTypeName, isNull);
      expect(legacy.legacyEventType, 'SEMINAR');

      final blank = Event.fromJson({
        'id': 3,
        'eventType': 'WEBINAR',
        'eventTypeCode': '',
        'eventTypeName': ' ',
      });
      expect(blank.eventTypeCode, 'WEBINAR');
      expect(blank.eventTypeName, isNull);

      expect(Event.fromJson({'id': 4}).eventTypeCode, 'ETC');
      expect(Event.fromJson({'id': 4}).legacyEventType, isNull);
    });

    test('an event kept on the device reads back the same', () {
      const event = Event(
        id: 5,
        eventTypeCode: 'INTERNSHIP',
        eventTypeName: '인턴십·수련',
        legacyEventType: 'TRAINING',
      );
      expect(Event.fromJson(event.toJson()), event);
      // Without the legacy type, the exact code is not mistaken for it.
      const exact = Event(id: 6, eventTypeCode: 'INTERNSHIP');
      expect(Event.fromJson(exact.toJson()), exact);
    });
  });
}
