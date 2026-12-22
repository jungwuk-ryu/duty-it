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
}
