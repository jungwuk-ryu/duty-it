import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  _Api(this.body) : super(currentFirebaseUser: () => null);

  final String body;

  @override
  Future<Response<T>> get<T>(
    String url, {
    Map<String, String>? headers,
    String? contentType,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
  }) async => Response<T>(statusCode: 200, bodyString: body);

  @override
  Future<Response<T>> post<T>(
    String? url,
    dynamic body, {
    String? contentType,
    Map<String, String>? headers,
    Map<String, dynamic>? query,
    Decoder<T>? decoder,
    Progress? uploadProgress,
  }) async => Response<T>(statusCode: 201, bodyString: this.body);
}

void main() {
  test('alert kinds the app does not offer are left out of the list', () async {
    final result = await _Api(
      '[{"id":1,"type":"EVENT_KEYWORD","keyword":"학회"},'
      '{"id":2,"type":"VOLUNTEER_REGION","region":"SEOUL"},'
      '{"id":3,"type":"EVENT_TYPE","eventType":"SEMINAR"},'
      '{"id":4,"type":"SOMETHING_NEW"}]',
    ).getSubscriptions();
    final subscriptions =
        (result as RequestSuccess<List<NotificationSubscription>>).data;
    // Volunteer conditions are offered now; a kind added later is not.
    expect(subscriptions.map((subscription) => subscription.id), [1, 2, 3]);
  });

  test('unusable conditions cannot become an empty or partial list', () async {
    for (final body in [
      '{"items":[]}',
      '[{"id":5,"type":"JOB_COMPANY","company":{"id":3.5}}]',
      '[{"id":8,"type":"VOLUNTEER_REGION","region":"SEOUL","eligibility":"NEW"}]',
      '[{"id":1,"type":"EVENT_KEYWORD","keyword":"학회"},'
          '{"id":1,"type":"EVENT_KEYWORD","keyword":"행사"}]',
      '[{"id":2,"type":"EVENT_KEYWORD","keyword":"학회"},null]',
      '[{"id":3,"type":"EVENT_HOST"}]',
    ]) {
      expect(await _Api(body).getSubscriptions(), isA<RequestFail>());
    }
  });

  test('a different subscription cannot confirm creation', () async {
    const draft = NotificationSubscriptionDraft(
      type: NotificationSubscriptionType.eventKeyword,
      keyword: '간호 학회',
    );
    final other = _Api('{"id":1,"type":"EVENT_KEYWORD","keyword":"채용"}');
    expect(await other.createSubscription(draft), isA<RequestFail>());
    final saved = _Api('{"id":1,"type":"EVENT_KEYWORD","keyword":"간호  학회"}');
    expect(await saved.createSubscription(draft), isA<RequestSuccess>());
  });
}
