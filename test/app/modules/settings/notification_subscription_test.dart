import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a type alert keeps the exact type and its name', () {
    final subscription = NotificationSubscription.fromJson({
      'id': 1,
      'type': 'EVENT_TYPE',
      'eventType': 'TRAINING',
      'eventTypeCode': 'INTERNSHIP',
      'eventTypeName': '인턴십·수련',
    });
    final draft = subscription.toDraft();
    expect(draft.eventTypeCode, 'INTERNSHIP');
    expect(draft.key, 'EVENT_TYPE:INTERNSHIP');
    expect(draft.label, '인턴십·수련');
  });

  test('a type alert from a server before the type list uses its type', () {
    final draft = NotificationSubscription.fromJson({
      'id': 2,
      'type': 'EVENT_TYPE',
      'eventType': 'CONTINUING_EDUCATION',
    }).toDraft();
    expect(draft.eventTypeCode, 'CONTINUING_EDUCATION');
    expect(draft.eventTypeName, isNull);
    expect(draft.label, '보수교육');
  });

  test('a new type alert names the type for both server versions', () {
    const draft = NotificationSubscriptionDraft(
      type: NotificationSubscriptionType.eventType,
      eventTypeCode: 'INTERNSHIP',
      eventTypeName: '인턴십·수련',
    );
    expect(draft.toCreateJson(), {
      'type': 'EVENT_TYPE',
      'eventTypeCode': 'INTERNSHIP',
      'eventType': 'INTERNSHIP',
    });
    expect(
      const NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventKeyword,
        keyword: ' 학회 ',
      ).toCreateJson(),
      {'type': 'EVENT_KEYWORD', 'keyword': '학회'},
    );
  });
}
