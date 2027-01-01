import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/utils/server_answer.dart';
import 'package:duty_it/app/core/wake/account_alarms.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';

/// Leads to the server as whoever is signed in, once the app has come that
/// far: an alarm that rings does not wait for it. Null where nobody is.
typedef WakeLine = Future<WakeApi?> Function();

/// What the server knows of waking up: which alarms the phone rings, whether
/// somebody got up, and who helps with it.
class WakeApi {
  const WakeApi(this._client);

  final ApiClient _client;

  /// Whether the same may work at another time, as with a line that is down.
  static bool mayWorkLater(RequestFail failure) =>
      switch (failure.response?.statusCode) {
        null || 0 || 408 || 429 => true,
        final status => status >= 500,
      };

  /// An older server knows nothing of alarms.
  static bool isUnknown(RequestFail failure) =>
      const {404, 405}.contains(failure.response?.statusCode);

  /// Takes the place of all that was handed in before. Only a phone may.
  Future<RequestResult<bool>> handIn(AlarmReport report) => _client.ask(
    'PUT',
    '/v1/wake/alarms',
    body: report.toValue(),
    read: ServerAnswer.none,
  );

  Future<RequestResult<AccountAlarms>> alarms() => _client.ask(
    'GET',
    '/v1/wake/alarms',
    read: ServerAnswer.one(AccountAlarms.fromValue),
  );

  /// They got up for [alarm]. The first answer counts, from whatever device.
  Future<RequestResult<bool>> answer(AccountAlarm alarm) => _client.ask(
    'POST',
    '/v1/wake/awake',
    body: alarm.toAnswer(),
    read: ServerAnswer.none,
  );

  /// The devices signed in to the account, one of which may ring in place of
  /// the phone.
  Future<RequestResult<List<SignedInDevice>>> devices() =>
      _client.getSignedInDevices();

  static final _helper = ServerAnswer.one(
    (value) => switch (value['helper']) {
      final Map<String, dynamic> helper => WakeHelper.fromValue(helper),
      _ => null,
    },
  );

  Future<RequestResult<WakeHelper?>> helper() =>
      _client.ask('GET', '/v1/wake/helper', read: _helper);

  /// Takes the place of whoever was asked before.
  Future<RequestResult<WakeHelper?>> askForHelp(WakePerson person) => _client
      .ask('PUT', '/v1/wake/helper', body: person.toValue(), read: _helper);

  Future<RequestResult<bool>> dropHelper() => _client.drop('/v1/wake/helper');

  Future<RequestResult<List<WakeRequest>>> requests() => _client.ask(
    'GET',
    '/v1/wake/requests',
    read: ServerAnswer.many(WakeRequest.fromValue),
  );

  Future<RequestResult<bool>> accept(int request) => _client.ask(
    'POST',
    '/v1/wake/requests/$request/accept',
    read: ServerAnswer.none,
  );

  /// Says no, or stops after a yes.
  Future<RequestResult<bool>> decline(int request) =>
      _client.drop('/v1/wake/requests/$request');

  /// Who gets up for the same duty on [day], as `2026-12-28`.
  Future<RequestResult<List<WakeMate>>> mates(String day) => _client.ask(
    'GET',
    '/v1/wake/mates',
    query: {'dutyDate': day},
    read: ServerAnswer.many(WakeMate.fromValue),
  );

  Future<RequestResult<bool>> nudge(String day, WakePerson person) =>
      _client.ask(
        'POST',
        '/v1/wake/mates/nudge',
        body: {'dutyDate': day, ...person.toValue()},
        read: ServerAnswer.none,
      );
}
