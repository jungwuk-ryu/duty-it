import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/server_answer.dart';
import 'package:duty_it/app/core/utils/server_value.dart';

/// The server's side of a ward: who is in it, coming in, and its rosters.
class WardApi {
  const WardApi(this._client);

  final ApiClient _client;

  static final _mine = ServerAnswer.one(MyWard.fromValue);

  // ---------- My ward ----------

  Future<RequestResult<MyWard>> getMine() =>
      _client.ask('GET', '/v1/ward', read: _mine);

  Future<RequestResult<MyWard>> saveRules({
    required bool asksFirst,
    required bool isOpenToUploads,
  }) => _client.ask(
    'PUT',
    '/v1/ward/rules',
    body: {'approvalRequired': asksFirst, 'openUpload': isOpenToUploads},
    read: _mine,
  );

  Future<RequestResult<MyWard>> saveMembership({
    required WardVisibility visibility,
    required bool hearsOfRosters,
  }) => _client.ask(
    'PUT',
    '/v1/ward/membership',
    body: {'visibility': visibility.code, 'rosterAlarm': hearsOfRosters},
    read: _mine,
  );

  /// Looks for me in the rosters by another name. One that is in none of them
  /// is taken only [evenIfMissing].
  Future<RequestResult<MyWard>> saveMyName(
    String name, {
    bool evenIfMissing = false,
  }) => _client.ask(
    'PUT',
    '/v1/ward/my-name',
    body: {'name': name, 'evenIfMissing': evenIfMissing},
    read: _mine,
  );

  Future<RequestResult<MyWard>> setUploader(
    int memberId, {
    required bool isUploader,
  }) => _client.ask(
    'PUT',
    '/v1/ward/members/$memberId',
    body: {'uploader': isUploader},
    read: _mine,
  );

  Future<RequestResult<bool>> removeMember(int memberId) =>
      _client.drop('/v1/ward/members/$memberId');

  /// Leaves the ward. It goes on under [successorId] when I looked after it.
  Future<RequestResult<bool>> leave({int? successorId}) => _client.ask(
    'POST',
    '/v1/ward/leave',
    body: {'successorId': successorId},
    read: ServerAnswer.none,
  );

  /// Asks a member to be friends. Gives their number as one if they are now:
  /// they had asked me before.
  Future<RequestResult<int?>> befriend(int memberId) => _client.ask(
    'POST',
    '/v1/ward/members/$memberId/friend-request',
    read: ServerAnswer.one((answer) => answer['friendId'] as int?),
  );

  // ---------- Coming in ----------

  Future<RequestResult<WardInvite>> getInvite() => _client.ask(
    'GET',
    '/v1/ward/invite',
    read: ServerAnswer.one(WardInvite.fromValue),
  );

  /// Makes another one. Whoever has the one before cannot use it any more.
  Future<RequestResult<WardInvite>> renewInvite() => _client.ask(
    'POST',
    '/v1/ward/invite/renew',
    read: ServerAnswer.one(WardInvite.fromValue),
  );

  Future<RequestResult<MyWard>> acceptRequest(int id) =>
      _client.ask('POST', '/v1/ward/requests/$id/accept', read: _mine);

  /// Turns somebody down. They do not hear of it.
  Future<RequestResult<bool>> declineRequest(int id) =>
      _client.drop('/v1/ward/requests/$id');

  /// Takes back that I would like to come in.
  Future<RequestResult<bool>> dropApplication() =>
      _client.drop('/v1/ward/request');

  /// Hospitals whose name has [text] in it, for writing it as others do. None
  /// when the server has nothing to say.
  Future<List<Company>> hospitalsLike(String text) async =>
      switch (await _client.searchCompanies(keyword: text, size: 4)) {
        RequestSuccess(:final data) => data.companies,
        RequestFail() => const [],
      };

  Future<RequestResult<WardLookup>> lookUp(String hospital, String name) =>
      _client.ask(
        'GET',
        '/v1/wards/lookup',
        query: {'hospital': hospital, 'name': name},
        read: ServerAnswer.one(WardLookup.fromValue),
      );

  /// Opens a ward that I look after. Sent again it changes nothing.
  Future<RequestResult<MyWard>> create({
    required String hospital,
    required String name,
    required String myName,
    required WardVisibility visibility,
    required bool asksFirst,
    required bool isOpenToUploads,
  }) => _client.ask(
    'POST',
    '/v1/wards',
    body: {
      'hospital': hospital,
      'name': name,
      'myName': myName,
      'visibility': visibility.code,
      'approvalRequired': asksFirst,
      'openUpload': isOpenToUploads,
    },
    read: _mine,
  );

  /// Asks to be let into a ward without having been invited.
  Future<RequestResult<MyWard>> apply({
    required String hospital,
    required String name,
    required String myName,
    required WardVisibility visibility,
  }) => _client.ask(
    'POST',
    '/v1/wards/join-requests',
    body: {
      'hospital': hospital,
      'name': name,
      'myName': myName,
      'visibility': visibility.code,
    },
    read: _mine,
  );

  Future<RequestResult<WardPreview>> find(String code) => _client.ask(
    'POST',
    '/v1/wards/find',
    body: {'code': code},
    read: ServerAnswer.one(WardPreview.fromValue),
  );

  static String _invitation(String token) =>
      '/v1/wards/open/${Uri.encodeComponent(token)}';

  Future<RequestResult<WardPreview>> open(String token) => _client.ask(
    'GET',
    _invitation(token),
    read: ServerAnswer.one(WardPreview.fromValue),
  );

  /// Looks into the rosters of a ward for what I would get by coming in.
  Future<RequestResult<WardNameFound>> findName(String token, String name) =>
      _client.ask(
        'POST',
        '${_invitation(token)}/roster-name',
        body: {'name': name},
        read: ServerAnswer.one(WardNameFound.fromValue),
      );

  /// I am in when the answer has the ward, and wait for its owner when it has
  /// my application.
  Future<RequestResult<MyWard>> join(
    String token, {
    required String name,
    required WardVisibility visibility,
  }) => _client.ask(
    'POST',
    '${_invitation(token)}/join',
    body: {'name': name, 'visibility': visibility.code},
    read: _mine,
  );

  // ---------- Rosters ----------

  static String _month(DateTime month) =>
      '/v1/ward/rosters/${ServerValue.writeMonth(month)}';

  Future<RequestResult<WardRoster>> getRoster(DateTime month) => _client.ask(
    'GET',
    _month(month),
    read: ServerAnswer.one(WardRoster.fromValue),
  );

  /// Puts a month in, in place of the one that was there.
  Future<RequestResult<WardRoster>> saveRoster(WardSheet sheet) => _client.ask(
    'PUT',
    _month(sheet.month),
    body: sheet.toValue(),
    read: ServerAnswer.one(WardRoster.fromValue),
  );

  Future<RequestResult<bool>> deleteRoster(DateTime month) =>
      _client.drop(_month(month));
}
