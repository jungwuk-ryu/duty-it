import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/server_answer.dart';
import 'package:duty_it/app/core/utils/server_value.dart';

/// The server's side of wards: who is in one, coming in, and its rosters.
class WardApi {
  const WardApi(this._client) : _me = null;

  const WardApi._(this._client, this._me);

  final ApiClient _client;

  /// The number I have as a member, which tells the server which of my wards
  /// it is about.
  final int? _me;

  /// The same for the ward in which I am the member [me].
  WardApi of(int me) => WardApi._(_client, me);

  static final _mine = ServerAnswer.one(MyWard.fromValue);

  /// Where something of the ward is, [path] within it.
  String _at(String path) => '/v1/ward/$path${_me == null ? '' : '?me=$_me'}';

  // ---------- My wards ----------

  Future<RequestResult<MyWards>> getAll() => _client.ask(
    'GET',
    '/v1/wards/mine',
    read: ServerAnswer.one(MyWards.fromValue),
  );

  Future<RequestResult<MyWard>> saveRules({
    required bool asksFirst,
    required bool isOpenToUploads,
  }) => _client.ask(
    'PUT',
    _at('rules'),
    body: {'approvalRequired': asksFirst, 'openUpload': isOpenToUploads},
    read: _mine,
  );

  Future<RequestResult<MyWard>> saveMembership({
    required WardVisibility visibility,
    required bool hearsOfRosters,
  }) => _client.ask(
    'PUT',
    _at('membership'),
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
    _at('my-name'),
    body: {'name': name, 'evenIfMissing': evenIfMissing},
    read: _mine,
  );

  Future<RequestResult<MyWard>> setUploader(
    int memberId, {
    required bool isUploader,
  }) => _client.ask(
    'PUT',
    _at('members/$memberId'),
    body: {'uploader': isUploader},
    read: _mine,
  );

  /// Has [memberId] look after the ward from now on. I stay in it.
  Future<RequestResult<MyWard>> handOver(int memberId) => _client.ask(
    'PUT',
    _at('owner'),
    body: {'memberId': memberId},
    read: _mine,
  );

  Future<RequestResult<bool>> removeMember(int memberId) =>
      _client.drop(_at('members/$memberId'));

  /// Leaves the ward. It goes on under [successorId] when I looked after it.
  Future<RequestResult<bool>> leave({int? successorId}) => _client.ask(
    'POST',
    _at('leave'),
    body: {'successorId': successorId},
    read: ServerAnswer.none,
  );

  /// Asks a member to be friends. Gives their number as one if they are now:
  /// they had asked me before.
  Future<RequestResult<int?>> befriend(int memberId) => _client.ask(
    'POST',
    _at('members/$memberId/friend-request'),
    read: ServerAnswer.one((answer) => answer['friendId'] as int?),
  );

  // ---------- Coming in ----------

  Future<RequestResult<WardInvite>> getInvite() => _client.ask(
    'GET',
    _at('invite'),
    read: ServerAnswer.one(WardInvite.fromValue),
  );

  /// Makes another one. Whoever has the one before cannot use it any more.
  Future<RequestResult<WardInvite>> renewInvite() => _client.ask(
    'POST',
    _at('invite/renew'),
    read: ServerAnswer.one(WardInvite.fromValue),
  );

  Future<RequestResult<MyWard>> acceptRequest(int id) =>
      _client.ask('POST', _at('requests/$id/accept'), read: _mine);

  /// Turns somebody down. They do not hear of it.
  Future<RequestResult<bool>> declineRequest(int id) =>
      _client.drop(_at('requests/$id'));

  /// Takes back that I would like to come in.
  Future<RequestResult<bool>> dropApplication(int id) =>
      _client.drop('/v1/ward/request?id=$id');

  /// Hospitals whose name has [text] in it, for writing it as others do. None
  /// when the server has nothing to say.
  Future<List<Company>> hospitalsLike(String text) async =>
      switch (await _client.searchCompanies(keyword: text, size: 4)) {
        RequestSuccess(:final data) => data.companies,
        RequestFail() => const [],
      };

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

  String _month(DateTime month) =>
      _at('rosters/${ServerValue.writeMonth(month)}');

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
