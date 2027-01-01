import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/core/models/events_response.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_sorting_type.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/models/volunteer_program_detail.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/modules/settings/models/deadline_alarm.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/notifications/models/app_notification.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/core/models/server_fail.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/login_device.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';

class ApiClient extends GetConnect {
  ApiClient({
    this._background = false,
    bool? asDevice,
    User? Function()? currentFirebaseUser,
    this._readDevice = LoginDevice.read,
  }) : _namesDevice = asDevice ?? !_background,
       _currentUser = currentFirebaseUser ?? _firebaseUser;

  static User? _firebaseUser() => FirebaseAuth.instance.currentUser;
  final User? Function() _currentUser;
  final bool _background;
  final bool _namesDevice;
  final Future<LoginDevice?> Function() _readDevice;
  final _requestSessionKey = Object();
  int _generation = 0;
  int _settingsRevision = 0;
  int _loginAttempt = 0;
  (String?, int) get _session => (_currentUser()?.uid, _generation);
  String? _loginUid;
  Future<RequestResult<LoginResult>>? _loginFuture;
  String? _tokenUid;
  String? _token;
  bool _tokenNamesDevice = false;

  /// Whether the server knows which of the account's devices this is, as it
  /// has to for them to share a roster.
  bool get isSignedInAsDevice => _token != null && _tokenNamesDevice;

  static AppUser? get _knownProfile =>
      Get.isRegistered<AuthService>() ? Get.find<AuthService>().appUser : null;

  bool _isCurrent(_RequestSession request) =>
      !request.finished &&
      request.account == _session &&
      (request.memberId == null || request.memberId == _knownProfile?.id);

  // GetConnect recreates the request on a 401. Keep both attempts bound to
  // the account that initiated the operation, including anonymous requests.
  _RequestSession _requestSession() {
    final request = Zone.current[_requestSessionKey] as _RequestSession?;
    if (request == null || !_isCurrent(request)) throw _SessionChanged();
    return request;
  }

  static bool _signsIn(Uri url) =>
      url.path.contains('/v1/auth/') || url.path.contains('/v2/auth/');

  /// Friends, their groups and rooms, meeting them, and the ward.
  static final _friendPath = RegExp(
    '/v1/(friend|meetups|my-profile|user-blocks|duty-link|ward)',
  );

  // Public browsing and view counts still work when login is unavailable.
  // All other mutations, and the member's private lists, need a bearer.
  static bool _requiresAccount(String method, Uri url) {
    final path = url.path;
    if (method.toLowerCase() != 'get') {
      // Whoever was given the code of a ward may look at it.
      return !path.contains('/v1/views/') && !path.endsWith('/v1/wards/find');
    }
    return path.endsWith('/v1/users/me') ||
        path.endsWith('/v1/companies/bookmarked') ||
        path.endsWith('/v1/volunteer-bookmarks') ||
        path.endsWith('/v1/subscriptions') ||
        path.endsWith('/v2/alarms') ||
        path.endsWith('/v1/devices') ||
        path.contains('/v1/assistant/') ||
        path.contains('/v1/deadline-alarms/') ||
        path.contains('/v1/job-applications/') ||
        path.contains('/v1/diary/') ||
        path.contains('/v1/wake/') ||
        // What there is to have is there for everybody, at /plus/plans.
        path.endsWith('/v1/plus') ||
        // What a link leads to is there for everybody.
        (path.contains(_friendPath) && !path.contains('/open/')) ||
        url.queryParameters['bookmarked'] == 'true';
  }

  @override
  void onInit() {
    super.onInit();

    httpClient.baseUrl = dotenv.env['server'];
    httpClient.timeout = const Duration(seconds: 15);
    httpClient.defaultContentType = 'application/json';
    httpClient.userAgent = buildUserAgent();
    // Browsers send their own.
    httpClient.sendUserAgent = !kIsWeb;

    httpClient.addRequestModifier<void>((request) async {
      final session = _requestSession();
      final path = request.url.path;
      if (_signsIn(request.url)) return request;

      final uid = session.account.$1;
      final deviceRequest = path.contains('/v1/users/device/');
      // An account's first request, such as a list reloading the moment it
      // signs in, starts that account's login: sent anonymous, it would get
      // a guest's answer, such as postings without their bookmarks. So does
      // the next one after a login that could not finish.
      RequestResult<LoginResult>? login;
      if (uid != null &&
          uid != _tokenUid &&
          (deviceRequest || _loginUid != uid)) {
        login = await loginAndRefreshToken();
      } else if (_loginUid == uid) {
        login = await _loginFuture;
      }
      _requestSession();
      request.headers.remove('Authorization');
      session.guestFallback = false;
      final requiresAccount = _requiresAccount(request.method, request.url);
      if (uid != null && uid == _tokenUid && _token != null) {
        // A 401 can sign the same UID into a newly created membership. Do
        // not replay a private request from the previous one on its behalf.
        if (requiresAccount) session.memberId ??= _knownProfile?.id;
        request.headers['Authorization'] = 'Bearer $_token';
      } else {
        if (requiresAccount) {
          // Keep transient failures retryable for pending widget edits. A
          // login 404 must never masquerade as an already-deleted item.
          if (login is RequestFail) {
            final status = login.response?.statusCode;
            if (status == 0 ||
                status == 408 ||
                status == 429 ||
                (status ?? 0) >= 500) {
              throw _LoginUnavailable(login);
            }
          }
          throw _SessionChanged();
        }
        session.guestFallback = uid != null;
      }
      return request;
    });

    httpClient.addAuthenticator<void>((request) async {
      if (!_signsIn(request.url) && _requestSession().account.$1 != null) {
        await loginAndRefreshToken();
      }
      return request;
    });

    httpClient.maxAuthRetries = 1;

    loginAndRefreshToken();
  }

  void invalidateSession() {
    _generation++;
    _loginAttempt++;
    _loginUid = null;
    _loginFuture = null;
    _tokenUid = null;
    _token = null;
    _tokenNamesDevice = false;
  }

  @override
  void onClose() {
    invalidateSession();
    super.onClose();
  }

  String buildUserAgent() {
    final platform = kIsWeb
        ? 'web'
        : Platform.isAndroid
        ? 'android'
        : Platform.isIOS
        ? 'ios'
        : 'unknown';

    return 'Duit-Client/1.0.0 (flutter; $platform${_background ? '; background' : ''}; ${kDebugMode ? 'debug' : 'release'})';
  }

  Map<String, String> _cleanQuery(Map<String, dynamic> raw) {
    final m = <String, String>{};
    raw.forEach((k, v) {
      if (v != null) m[k] = "$v";
    });
    return m;
  }

  RequestResult<T> _wrap<T>(
    Response rp,
    T Function(Response rp)? map, {
    required bool guestFallback,
  }) {
    if (rp.isOk || rp.statusCode == 201 || rp.statusCode == 204) {
      try {
        final data = T == EmptyBody ? EmptyBody() as T : map!(rp);
        return RequestSuccess<T>(data, guestFallback: guestFallback);
      } catch (e, s) {
        // A parser's exception can include the response, even a login token.
        unawaited(reportError('Invalid $T response (${e.runtimeType})', s));

        return RequestFail(
          Response(
            statusCode: 500,
            statusText: 'DECODE_ERROR',
            bodyString: json.encode(
              ServerFail(
                code: 'DECODE_ERROR',
                message: '서버의 응답을 처리하지 못했어요.',
                timestamp: DateTime.now(),
              ).toJson(),
            ),
          ),
        );
      }
    }
    return RequestFail(rp);
  }

  Future<RequestResult<T>> _send<T>(
    Future<Response> Function() reqFn, {
    T Function(Response rp)? map,
    int? memberId,
  }) async {
    _RequestSession? session;
    try {
      session = _RequestSession(_session, memberId);
      // GetConnect's own limit ends where the answer begins, and would wait
      // without end for the rest of one that stalls.
      final rp = await runZoned(
        reqFn,
        zoneValues: {_requestSessionKey: session},
      ).timeout(httpClient.timeout * 4);
      if (!_isCurrent(session)) return RequestFail(null);
      if (rp.statusCode == null) return _unanswered(rp.statusText);
      return _wrap<T>(rp, map, guestFallback: session.guestFallback);
    } on _SessionChanged {
      return RequestFail(null);
    } on _LoginUnavailable catch (error) {
      return error.failure;
    } on TimeoutException catch (e) {
      return _unanswered('$e');
    } catch (e, s) {
      unawaited(reportError('API request failed (${e.runtimeType})', s));
      return RequestFail(
        Response(
          statusCode: -1,
          statusText: 'Unhandled Exception',
          bodyString: json.encode(
            ServerFail(
              code: 'UNHANDLED',
              message: '알 수 없는 오류가 발생했어요.',
              timestamp: DateTime.now(),
            ).toJson(),
          ),
        ),
      );
    } finally {
      // Future.timeout stops waiting but GetConnect may still be waiting for
      // login or a 401 retry. Do not send a mutation after reporting failure.
      session?.finished = true;
    }
  }

  // These mutations are confirmed by 204. A gateway can return a login page
  // with 200, and 202 only acknowledges receipt. Callers act on success,
  // including deleting the Firebase account after withdrawal.
  static bool _noContent(Response rp) {
    if (rp.statusCode != HttpStatus.noContent) {
      throw const FormatException('Expected 204');
    }
    return true;
  }

  static bool _emptyOk(Response rp) {
    final text = rp.bodyString ?? rp.body?.toString() ?? '';
    if (rp.statusCode != HttpStatus.ok || text.trim().isNotEmpty) {
      throw const FormatException('Expected an empty 200');
    }
    return true;
  }

  // Generated decoders call num.toInt(). A fractional ID would silently
  // address another row on the next bookmark, edit or deletion.
  static int _id(Object? raw) {
    if (raw is! int || raw <= 0) throw const FormatException('Invalid ID');
    return raw;
  }

  static Map<String, dynamic> _record(Object? raw, {int? expectedId}) {
    final record = raw as Map<String, dynamic>;
    final id = _id(record['id']);
    if (expectedId != null && id != expectedId) {
      throw const FormatException('Unexpected ID');
    }
    return record;
  }

  // Fail an invalid list as a whole. Treating it as empty or filtering out
  // broken rows replaces saved state with a misleading partial snapshot.
  static List<Map<String, dynamic>> _records(Object? raw, {String key = 'id'}) {
    final records = (raw as List).cast<Map<String, dynamic>>();
    final ids = <int>{};
    for (final item in records) {
      if (!ids.add(_id(item[key]))) {
        throw const FormatException('Duplicate ID');
      }
    }
    return records;
  }

  static Map<String, dynamic> _page(Response rp) {
    final page = _jsonBody(rp) as Map<String, dynamic>;
    _records(page['content']);
    return page;
  }

  static bool _bookmarkState(Response rp, String key, int expectedId) {
    final body = _jsonBody(rp) as Map<String, dynamic>;
    // Older responses carry only the bookmark state.
    if (body.containsKey(key) && _id(body[key]) != expectedId) {
      throw const FormatException('Unexpected bookmark target');
    }
    return body['isBookmarked'] as bool;
  }

  /// Deletes what [path] names. What is gone already counts as deleted: it
  /// went on another device, or the answer to an earlier try was lost.
  Future<RequestResult<bool>> _delete(String path) async {
    final result = await _send(() => delete(path), map: _noContent);
    if (result is RequestFail &&
        result.response?.statusCode == HttpStatus.notFound) {
      // A gateway's HTML error page does not say the item was deleted.
      final body = result.response?.bodyString;
      if (body == null ||
          body.isEmpty ||
          result.serverFail?.code == 'NOT_FOUND') {
        return RequestSuccess(true);
      }
    }
    return result;
  }

  /// A request the server gave no answer to. GetConnect catches what stopped
  /// it, and leaves only its text, [reason], in a response without a status.
  static RequestFail _unanswered(String? reason) {
    if (reason?.startsWith('TimeoutException') ?? false) {
      return RequestFail(
        Response(
          statusCode: 408,
          statusText: 'Request Timeout',
          bodyString: json.encode(
            ServerFail(
              code: 'TIMEOUT',
              message: '요청 시간이 초과되었습니다.',
              timestamp: DateTime.now(),
            ).toJson(),
          ),
        ),
      );
    }
    return RequestFail(
      Response(
        statusCode: 0,
        statusText: 'Network Error',
        bodyString: json.encode(
          ServerFail(
            code: 'NETWORK_ERROR',
            message: '네트워크 연결을 확인해 주세요.',
            timestamp: DateTime.now(),
          ).toJson(),
        ),
      ),
    );
  }

  // ---------- Alarm ----------

  /// 알람 목록 조회 (alarms)
  Future<RequestResult<List<AppNotification>>> getNotificationList(
    int page, {
    int size = 10,
  }) async {
    return await _send(
      () async => await get(
        '/v2/alarms',
        query: {
          'page': "$page",
          'size': '$size',
          'sortDirection': 'DESC',
          'field': 'ID',
          // Alarms of every kind come only to apps that can show one they do
          // not know. A server from before that leaves them out, and those
          // about volunteer programs unless they are asked for.
          'includeAll': 'true',
          'includeVolunteer': 'true',
        },
      ),
      map: (rp) => [
        for (final row in _page(rp)['content']) AppNotification.fromJson(row),
      ],
    );
  }

  /// 알람 하나 읽음 처리 (/alarms/{alarmId}/read) - 푸시를 눌러 열었을 때
  Future<RequestResult<bool>> readNotification(int alarmId) async {
    return await _send(
      () async => await patch('/v1/alarms/$alarmId/read', null),
      map: _noContent,
    );
  }

  /// 알람 모두 읽음 처리 (/alarms/read-all)
  Future<RequestResult<bool>> readAllNotification() async {
    return await _send(
      () async => await patch('/v1/alarms/read-all', null),
      map: _noContent,
    );
  }

  /// 알람 삭제 처리 (/alarms/{alarmId})
  Future<RequestResult<bool>> deleteNotification(int alarmId) =>
      _delete('/v1/alarms/$alarmId');

  // ---------- Auth ----------

  /// 소셜 로그인 (auth/social)
  Future<RequestResult<LoginResult>> loginAndRefreshToken() {
    final firebaseUser = _currentUser();
    final uid = firebaseUser?.uid;
    if (_loginUid == uid && _loginFuture != null) return _loginFuture!;
    // A rejected or malformed refresh must not leave the old bearer usable.
    _tokenUid = null;
    _token = null;
    _tokenNamesDevice = false;
    _loginUid = uid;
    final attempt = ++_loginAttempt;
    return _loginFuture = _login(firebaseUser, attempt).whenComplete(() {
      if (_loginAttempt == attempt) _loginFuture = null;
    });
  }

  Future<RequestResult<LoginResult>> _login(User? user, int attempt) async {
    if (user == null) return RequestFail(null);
    var fbToken = await _idToken(user);
    bool active() =>
        _currentUser()?.uid == user.uid && _loginAttempt == attempt;
    if (!active()) return RequestFail(null);
    if (fbToken == null) {
      _loginUid = null;
      return RequestFail(null);
    }
    final auth = Get.find<AuthService>();
    // What runs in the background goes without, unless it is there for this
    // very device.
    var device = _namesDevice && auth.listsDevices ? await _readDevice() : null;
    if (!active()) return RequestFail(null);
    final revision = _settingsRevision;
    var result = await _postLogin(user, fbToken, device);
    if (!active()) return RequestFail(null);
    if (device != null && _knowsNoDevices(result)) {
      auth.listsDevices = false;
      device = null;
      result = await _postLogin(user, fbToken, null);
      if (!active()) return RequestFail(null);
    }
    if (SessionEnd.of(result) == SessionEnd.expired) {
      // The phone's clock may have kept an ID token past its end.
      fbToken = await _idToken(user, refresh: true);
      if (!active()) return RequestFail(null);
      if (fbToken != null) result = await _postLogin(user, fbToken, device);
      if (!active()) return RequestFail(null);
    }
    if (result is RequestSuccess<LoginResult>) {
      _tokenUid = user.uid;
      _token = result.data.accessToken;
      _tokenNamesDevice = device != null;
      // A settings PATCH can finish while this token is being refreshed.
      // Keep its newer profile when both responses name the same member.
      final saved = auth.appUser;
      if (revision != _settingsRevision &&
          saved != null &&
          saved.id == result.data.user.id) {
        return RequestSuccess(result.data.copyWith(user: saved));
      }
      auth.appUser = result.data.user;
      await auth.syncAnalyticsUserId();
    } else if (!_turnsAccountDown(result)) {
      _loginUid = null;
    } else if (SessionEnd.of(result) case final end? when !_background) {
      auth.endedByServer(end);
    }
    return result;
  }

  static Future<String?> _idToken(User user, {bool refresh = false}) async {
    try {
      final token = await user
          .getIdToken(refresh)
          .timeout(const Duration(seconds: 15));
      return token == null || token.trim().isEmpty ? null : token;
    } catch (ex, st) {
      unawaited(reportError('ID token unavailable (${ex.runtimeType})', st));
      return null;
    }
  }

  Future<RequestResult<LoginResult>> _postLogin(
    User user,
    String idToken,
    LoginDevice? device,
  ) => _send<LoginResult>(
    () => device == null
        ? post('/v1/auth/social', idToken)
        : post('/v2/auth/social', {
            'idToken': idToken,
            'device': device.toJson(),
            'opened': !_background && _isOnScreen,
          }),
    map: (rp) {
      final body = _jsonBody(rp) as Map<String, dynamic>;
      final result = LoginResult.fromJson({
        ...body,
        'user': _checkProfile(body['user'], user.uid),
      });
      if (result.accessToken.isEmpty ||
          result.accessToken.contains(RegExp(r'\s')) ||
          result.tokenType.toLowerCase() != 'bearer') {
        throw const FormatException('Invalid bearer');
      }
      return result;
    },
  );

  /// Whether someone is looking at the app, rather than the system having
  /// woken it. Nothing is known yet while it starts, which it does for people.
  static bool get _isOnScreen =>
      switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
        _ => false,
      };

  /// Whether the server is from before phones signed in one by one. It takes
  /// the address for one that needs a sign-in.
  static bool _knowsNoDevices(RequestResult<LoginResult> result) =>
      result is RequestFail &&
      switch (result.response?.statusCode) {
        HttpStatus.notFound || HttpStatus.methodNotAllowed => true,
        HttpStatus.unauthorized => SessionEnd.of(result) == null,
        _ => false,
      };

  /// Whether the server refused the account, rather than could not answer for
  /// now.
  static bool _turnsAccountDown(RequestResult<LoginResult> result) =>
      result is RequestFail &&
      (result.response?.statusCode == HttpStatus.unauthorized ||
          result.response?.statusCode == HttpStatus.forbidden);

  // ---------- Devices ----------

  /// The devices signed in to the account, this one first (/devices) - GET
  Future<RequestResult<List<SignedInDevice>>> getSignedInDevices() => _send(
    () => get('/v1/devices'),
    map: (rp) => [
      for (final item in _records(_jsonBody(rp))) SignedInDevice.fromJson(item),
    ],
  );

  /// Signs another of the account's devices out (/devices/{id}) - DELETE
  Future<RequestResult<bool>> signOutDevice(int id) =>
      _delete('/v1/devices/$id');

  /// Ends the sign-in of this phone (/devices/current) - DELETE
  Future<RequestResult<bool>> signOutThisDevice() =>
      _delete('/v1/devices/current');

  // ---------- Deadline alarms ----------

  static DeadlineAlarmSettings _deadlineAlarms(Response rp) =>
      DeadlineAlarmSettings.fromJson(_jsonBody(rp) as Map<String, dynamic>);

  /// When bookmarked deadlines are told (/deadline-alarms/settings) - GET
  Future<RequestResult<DeadlineAlarmSettings>> getDeadlineAlarms() =>
      _send(() => get('/v1/deadline-alarms/settings'), map: _deadlineAlarms);

  /// Replaces them (/deadline-alarms/settings) - PUT
  Future<RequestResult<DeadlineAlarmSettings>> saveDeadlineAlarms(
    DeadlineAlarmSettings settings,
  ) => _send(
    () => put('/v1/deadline-alarms/settings', settings.toJson()),
    map: _deadlineAlarms,
  );

  /// What will be told next (/deadline-alarms/upcoming) - GET
  Future<RequestResult<List<UpcomingDeadlineAlarm>>>
  getUpcomingDeadlineAlarms() => _send(
    () => get('/v1/deadline-alarms/upcoming', query: {'size': '5'}),
    map: (rp) => [
      for (final item in (_jsonBody(rp) as List).cast<Map<String, dynamic>>())
        UpcomingDeadlineAlarm.fromJson(item),
    ],
  );

  // ---------- Duty roster ----------

  /// Sends what changed on this phone and takes what changed elsewhere
  /// (/sync) - POST
  Future<RequestResult<Map<String, dynamic>>> syncDuty(
    Map<String, dynamic> request,
  ) => _send(
    () => post('/v1/sync', request),
    map: (rp) {
      final answer = _jsonBody(rp) as Map<String, dynamic>;
      // Taken for an empty answer, anything else would have the phone believe
      // the account has what was sent.
      if (answer['changes'] is! Map ||
          answer['conflicts'] is! List ||
          answer['rejected'] is! List ||
          answer['more'] is! bool ||
          answer['reset'] is! bool) {
        throw const FormatException('Invalid sync answer');
      }
      return answer;
    },
  );

  /// Sends [method] to [path] for a part of the duty space that keeps its own
  /// addresses, and has [read] make sense of the answer, null where there is
  /// nothing in it.
  Future<RequestResult<T>> ask<T>(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    required T Function(Object? answer) read,
  }) => _send(
    () => request<dynamic>(path, method, body: body, query: query),
    map: (rp) =>
        read(rp.statusCode == HttpStatus.noContent ? null : _jsonBody(rp)),
  );

  /// Has the server drop what is at [path]. Gone already is as good.
  Future<RequestResult<bool>> drop(String path) => _delete(path);

  /// Korea's public holidays (/holidays) - GET
  Future<RequestResult<Map<DateTime, String>>> getHolidays() => _send(
    () => get('/v1/holidays'),
    map: (rp) => {
      for (final item in (_jsonBody(rp) as List).cast<Map<String, dynamic>>())
        DateTime.parse('${item['date']}T00:00:00Z'): item['name'] as String,
    },
  );

  // ---------- User ----------

  static Map<String, dynamic> _checkProfile(
    Object? raw,
    String? uid, {
    int? expectedId,
    bool forSettings = false,
  }) {
    final profile = _record(raw, expectedId: expectedId);
    if (profile.containsKey('providerId') && profile['providerId'] != uid) {
      throw const FormatException('Invalid account');
    }
    // A null switch explicitly means off for legacy accounts. A missing
    // switch says nothing about its value and cannot be sent back as false.
    final settings = profile['alarmSettings'];
    final complete =
        settings is Map &&
        const AlarmSettings().toJson().keys.every(settings.containsKey);
    if (forSettings &&
        (!complete || profile['autoAddBookmarkToCalendar'] is! bool)) {
      throw const FormatException('Incomplete user settings');
    }
    final known = _knownProfile;
    if (known != null && known.id == profile['id']) {
      return {
        ...known.toJson(),
        ...profile,
        if (profile['autoAddBookmarkToCalendar'] == null)
          'autoAddBookmarkToCalendar': known.autoAddBookmarkToCalendar,
        if (!complete) 'alarmSettings': known.alarmSettings.toJson(),
      };
    }
    return profile;
  }

  /// 현재 사용자 정보 조회 (/users/me) - GET
  Future<RequestResult<AppUser>> getCurrentUser() async {
    final account = _session;
    final revision = _settingsRevision;
    final id = _knownProfile?.id;
    final result = await _send<AppUser>(
      () async => await get('/v1/users/me'),
      map: (rp) => AppUser.fromJson(
        _checkProfile(_jsonBody(rp), account.$1, expectedId: id),
      ),
    );
    if (_session != account || revision != _settingsRevision) {
      return RequestFail(null);
    }
    await _applyCurrentUser(result, account.$1);
    return result;
  }

  Future<RequestResult<AppUser>> updateUserSettings(
    AlarmSettings alarmSettings,
  ) async {
    final account = _session;
    final user = _knownProfile;
    if (account.$1 == null || user == null) return RequestFail(null);

    // Each caller changes one switch. The endpoint replaces all of them, so
    // read a complete base without publishing it over the user's edit.
    final previous = user.alarmSettings.toJson();
    final changes = alarmSettings.toJson()
      ..removeWhere((key, value) => previous[key] == value);
    if (changes.length != 1) return RequestFail(null);
    AppUser profile(Response rp) => AppUser.fromJson(
      _checkProfile(
        _jsonBody(rp),
        account.$1,
        expectedId: user.id,
        forSettings: true,
      ),
    );
    final current = await _send(() => get('/v1/users/me'), map: profile);
    if (current is RequestFail) return current;
    if (_session != account || _knownProfile?.id != user.id) {
      return RequestFail(null);
    }
    final latest = (current as RequestSuccess<AppUser>).data;
    final desired = AlarmSettings.fromJson({
      ...latest.alarmSettings.toJson(),
      ...changes,
    });
    final result = await _send<AppUser>(
      () => patch('/v1/users/settings', {
        'autoAddBookmarkToCalendar': latest.autoAddBookmarkToCalendar,
        'alarmSettings': desired.toJson(),
      }),
      memberId: user.id,
      map: (rp) {
        final saved = profile(rp);
        if (saved.alarmSettings != desired ||
            saved.autoAddBookmarkToCalendar !=
                latest.autoAddBookmarkToCalendar) {
          throw const FormatException('Unconfirmed settings');
        }
        return saved;
      },
    );
    if (_session != account || _knownProfile?.id != user.id) {
      return RequestFail(null);
    }
    if (result is RequestSuccess) _settingsRevision++;
    await _applyCurrentUser(result, account.$1);
    return result;
  }

  Future<void> _applyCurrentUser(
    RequestResult<AppUser> result,
    String? uid,
  ) async {
    if (uid == null || _currentUser()?.uid != uid) return;
    if (result is RequestSuccess<AppUser>) {
      final auth = Get.find<AuthService>();
      auth.appUser = result.data;
      await auth.syncAnalyticsUserId();
    }
  }

  /// 닉네임 중복 확인 (/users/check-nickname?nickname=) - GET
  Future<RequestResult<bool>> isNicknameAvailable(String nickname) async {
    return _send(
      () async =>
          await get('/v1/users/check-nickname', query: {'nickname': nickname}),
      map: _emptyOk,
    );
  }

  /// 현재 사용자 닉네임 수정 (/users/nickname) - PATCH
  Future<RequestResult<bool>> updateCurrentUserNickname(String nickname) async {
    final uid = _currentUser()?.uid;
    final id = _knownProfile?.id;
    return _send(
      () async => await patch(
        '/v1/users/nickname',
        jsonEncode({'nickname': nickname.trim()}),
      ),
      memberId: id,
      map: (rp) {
        final profile = _jsonBody(rp) as Map<String, dynamic>;
        _checkProfile(profile, uid, expectedId: id);
        if (rp.statusCode != HttpStatus.ok ||
            profile['nickname'] != nickname.trim()) {
          throw const FormatException('Unconfirmed nickname');
        }
        return true;
      },
    );
  }

  /// 회원탈퇴 (/users) - DELETE
  Future<RequestResult<void>> withdrawUser() async {
    return _send(
      () => delete('/v1/users'),
      map: _noContent,
      memberId: _knownProfile?.id,
    );
  }

  /// 알림 - 사용자 기기 등록 (/users/device/{token}) - PATCH
  Future<RequestResult<void>> registerDevice(String token) {
    return _send(
      () => patch('/v1/users/device/${Uri.encodeComponent(token)}', {}),
      map: _emptyOk,
    );
  }

  /// 알림 - 사용자 기기 삭제 (/users/device/{token}) - DELETE
  Future<RequestResult<void>> unregisterDevice(String token) {
    return _send(
      () => delete('/v1/users/device/${Uri.encodeComponent(token)}'),
      map: _noContent,
    );
  }

  // ---------- Event ----------

  /// 행사 목록 조회 (/v2/events) - GET
  ///
  /// [withoutClosed] 는 모집이 끝난 행사를 뺀다. 모집이 아직 시작되지 않았거나
  /// 모집 날짜를 모르는 행사는 남는다.
  Future<RequestResult<EventsResponse>> getEvents({
    String? cursor,
    bool finished = false,
    bool bookmarked = false,
    int size = 10,
    String field = 'CREATED_AT',
    EventTypeQuery types = EventTypeQuery.all,
    int? hostId,
    String? searchKeyword,
    bool withoutClosed = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    Future<RequestResult<EventsResponse>> page(String? cursor) {
      final openFrom = withoutClosed ? kstToday() : recruitmentDateFrom;
      final query = Uri(
        queryParameters: {
          'bookmarked': bookmarked.toString(),
          'size': size.toString(),
          'field': field,
          'statusGroup': finished ? 'FINISHED' : 'ACTIVE',
          if (cursor != null) 'cursor': cursor,
          if (types.codes.isNotEmpty) types.parameter: types.codes,
          if (hostId != null) 'hostId': hostId.toString(),
          if (searchKeyword != null) 'searchKeyword': searchKeyword,
          if (eventDateFrom != null)
            'eventDateFrom': AppUtils.formatIsoDate(eventDateFrom),
          if (eventDateTo != null)
            'eventDateTo': AppUtils.formatIsoDate(eventDateTo),
          if (openFrom != null)
            'recruitmentDateFrom': AppUtils.formatIsoDate(openFrom),
          if (recruitmentDateTo != null)
            'recruitmentDateTo': AppUtils.formatIsoDate(recruitmentDateTo),
        },
      ).query;
      return getEventsByUrl('/v2/events?$query');
    }

    if (!withoutClosed) return page(cursor);

    // The server goes by whole days, so what closed earlier today still comes
    // and is left out here. A page that empties gives way to the next one: a
    // list cannot go on from an empty page.
    final asked = {cursor};
    while (true) {
      final result = await page(cursor);
      if (result is! RequestSuccess<EventsResponse>) return result;
      final response = result.data;
      final events = [
        for (final event in response.events)
          if (!event.isClosed()) event,
      ];
      if (events.isEmpty && response.pageInfo.hasNext) {
        cursor = response.pageInfo.nextCursor;
        if (asked.add(cursor)) continue;
      }
      return RequestSuccess(
        response.copyWith(events: events),
        guestFallback: result.guestFallback,
      );
    }
  }

  Future<RequestResult<EventsResponse>> getEventsByUrl(String url) async {
    return _send(
      () async => await get(url),
      map: (rp) =>
          EventsResponse.fromJson(_page(rp))
              .copyWith(reqUrl: rp.request?.url.toString()),
    );
  }

  /// 행사 유형 목록 (/v1/event-types) - GET
  ///
  /// 관리자가 유형을 더하고 지우므로 서버가 목록을 준다. [etag] 를 보내면 바뀌지
  /// 않은 목록은 304 로 온다. 목록이 없는 서버(그 전 버전)는 401·404·405·410
  /// 으로 답하고, 그 서버의 유형은 앱에 든 기본 유형과 같다.
  Future<EventTypeListAnswer> getEventTypes({String? etag}) async {
    final result = await _send<EventTypeListAnswer>(
      () => get('/v1/event-types', headers: {'If-None-Match': ?etag}),
      map: (rp) => EventTypeListAnswer.fromBody(
        rp.bodyString,
        etag: rp.headers?['etag'],
      ),
    );
    return switch (result) {
      RequestSuccess(:final data) => data,
      RequestFail(:final response) => switch (response?.statusCode) {
        304 when etag != null => const EventTypesUnchanged(),
        401 || 404 || 405 || 410 => const EventTypesNotListed(),
        _ => const EventTypesUnavailable(),
      },
    };
  }

  /// 행사 상세 조회 (/v2/events/{eventId}) - GET
  Future<RequestResult<EventDetail>> getEventDetail(int eventId) async {
    return _send(
      () => get('/v2/events/$eventId'),
      map: (rp) =>
          EventDetail.fromJson(_record(_jsonBody(rp), expectedId: eventId)),
    );
  }

  /// 행사 달력 조회 (/v1/events/calendar) - GET
  ///
  /// 행사 기간이나 모집 기간이 그 달에 걸치는 행사. [bookmarked] 가 false 면
  /// 승인된 행사 전체를 로그인 없이도 주고, 로그인했으면 북마크 여부를 채운다.
  Future<RequestResult<List<Event>>> getEventsForCalendar({
    required int year,
    required int month,
    bool bookmarked = true,
  }) async {
    return _send(
      () async => await get(
        '/v1/events/calendar',
        query: _cleanQuery({
          'year': year,
          'month': month,
          'bookmarked': bookmarked,
        }),
      ),
      map: (rp) => _records(_jsonBody(rp)).map(Event.fromJson).toList(),
    );
  }

  // ---------- Job ----------

  Future<RequestResult<JobPostingsResponse>> getJobPostings({
    String? cursor,
    required bool bookmarked,
    int size = 10,
    String field = 'CREATED_AT',
    required List<WorkRegion> workRegions,
    required List<JobEmploymentType> employmentTypes,
    String? searchKeyword,
    int? companyId,
    NearbyOrigin? origin,
    int? radiusKm,
  }) async {
    assert(
      origin != null || (radiusKm == null && field != 'DISTANCE'),
      'Distance needs the place to measure from.',
    );
    final query = Uri(
      queryParameters: {
        'bookmarked': bookmarked.toString(),
        if (companyId != null) 'companyId': companyId.toString(),
        'size': size.toString(),
        'field': field,
        // Only postings whose workplace the server placed come back, each
        // with its distance from here.
        if (origin != null) ...origin.toQuery(),
        if (origin != null && radiusKm != null) 'radiusKm': '$radiusKm',
        if (cursor != null) 'cursor': cursor,
        if (workRegions.isNotEmpty)
          'workRegions': workRegions.map(
            (workRegion) => workRegion.name.toUpperCase(),
          ),
        if (employmentTypes.isNotEmpty)
          'employmentTypes': employmentTypes.map(
            (employmentType) => employmentType.apiValue,
          ),
        if (searchKeyword != null) 'searchKeyword': searchKeyword,
      },
    ).query;

    return _send(
      () async => await get('/v1/job-postings?$query'),
      map: (rp) => JobPostingsResponse.fromJson(_page(rp)),
    );
  }

  /// 채용공고 달력 조회 (/v1/job-postings/calendar) - GET
  ///
  /// 등록일이나 마감일이 그 달에 있는 공고를 페이지 없이 모두 준다. 마감일이
  /// 없는 채용시까지·상시 공고는 등록일에만 걸린다. [bookmarked] 는 로그인이
  /// 필요하다.
  Future<RequestResult<List<JobPosting>>> getJobPostingsForCalendar({
    required int year,
    required int month,
    bool bookmarked = false,
  }) async {
    return _send(
      () async => await get(
        '/v1/job-postings/calendar',
        query: _cleanQuery({
          'year': year,
          'month': month,
          'bookmarked': bookmarked,
        }),
      ),
      map: (rp) => _records(_jsonBody(rp)).map(JobPosting.fromJson).toList(),
    );
  }

  Future<RequestResult<JobPosting>> getJobPostingDetail(
    int jobPostingId,
  ) async {
    return _send(
      () async => await get('/v1/job-postings/$jobPostingId'),
      map: (rp) =>
          JobPosting.fromJson(_record(_jsonBody(rp), expectedId: jobPostingId)),
    );
  }

  /// The postings of the jobs this account applies for, closed ones too
  /// (/v1/job-applications/postings) - GET
  Future<RequestResult<List<JobPosting>>> getAppliedPostings() => _send(
    () => get('/v1/job-applications/postings'),
    map: (rp) => [
      for (final item in (_jsonBody(rp) as List).cast<Map<String, dynamic>>())
        JobPosting.fromJson(item),
    ],
  );

  Future<RequestResult<bool>> toggleJobBookmark(int jobPostingId) async {
    return _send(
      () async => await post('/v1/job-bookmarks/$jobPostingId', null),
      map: (rp) => _bookmarkState(rp, 'jobPostingId', jobPostingId),
    );
  }

  // ---------- Volunteer ----------

  /// 봉사 피드 (/v1/volunteers) - GET
  ///
  /// [categories] 가 비면 서버가 간호·의료 현장·건강 캠페인만 준다. 검색어는
  /// 2~50자일 때만 보낸다. 청소년만 받는 봉사와 숨긴 카드는 오지 않는다.
  ///
  /// [dates] 는 31일까지, 그중 하루라도 활동하는 카드를 준다. 요일을 모르는
  /// 카드도 활동 기간에 들면 오는데, [weekdays] 나 [timeSlots] 를 함께 보내면
  /// 요일이나 시간대를 모르는 카드는 빠진다.
  Future<RequestResult<VolunteerProgramPage>> getVolunteers({
    String? cursor,
    int size = 20,
    VolunteerSortingType sort = VolunteerSortingType.deadline,
    Iterable<VolunteerCategory> categories = const [],
    VolunteerEligibility eligibility = VolunteerEligibility.all,
    Iterable<WorkRegion> regions = const [],
    Iterable<DateTime> dates = const [],
    Iterable<Weekday> weekdays = const [],
    Iterable<VolunteerTimeSlot> timeSlots = const [],
    bool? online,
    bool includeUpcoming = true,
    String? keyword,
    int? organizationId,
  }) {
    final searchKeyword = volunteerSearchKeyword(keyword);
    final query = Uri(
      queryParameters: {
        'size': '$size',
        'sort': sort.serverValue,
        if (cursor != null) 'cursor': cursor,
        if (categories.isNotEmpty)
          'categories': [for (final c in categories) c.serverValue],
        if (eligibility != VolunteerEligibility.all)
          'eligibility': eligibility.serverValue,
        if (regions.isNotEmpty)
          'regions': [for (final r in regions) r.name.toUpperCase()],
        if (dates.isNotEmpty)
          'dates': [
            for (final date in dates) date.toIso8601String().substring(0, 10),
          ],
        if (weekdays.isNotEmpty)
          'weekdays': [for (final d in weekdays) d.serverValue],
        if (timeSlots.isNotEmpty)
          'timeSlots': [for (final s in timeSlots) s.serverValue],
        if (online != null) 'online': '$online',
        if (!includeUpcoming) 'includeUpcoming': 'false',
        if (searchKeyword != null) 'keyword': searchKeyword,
        if (organizationId != null) 'organizationId': '$organizationId',
      },
    ).query;

    return _send(
      () async => await get('/v1/volunteers?$query'),
      map: (rp) => VolunteerProgramPage.fromJson(_page(rp)),
    );
  }

  /// 봉사 상세 (/v1/volunteers/{programId}) - GET. 마감한 카드도 준다.
  Future<RequestResult<VolunteerProgramDetail>> getVolunteerDetail(
    int programId,
  ) {
    return _send(
      () async => await get('/v1/volunteers/$programId'),
      map: (rp) {
        final body = _jsonBody(rp) as Map<String, dynamic>;
        _record(body['summary'], expectedId: programId);
        return VolunteerProgramDetail.fromJson(body);
      },
    );
  }

  /// 봉사 기관 찾기 (/v1/volunteers/organizations) - GET
  ///
  /// [keyword] 가 없으면 모집 중인 카드가 많은 기관 순으로 준다.
  Future<RequestResult<List<VolunteerOrganization>>>
  searchVolunteerOrganizations({String? keyword, int size = 20}) {
    final trimmed = keyword?.trim();
    return _send(
      () async => await get(
        '/v1/volunteers/organizations',
        query: _cleanQuery({
          'keyword': trimmed == null || trimmed.isEmpty ? null : trimmed,
          'size': size,
        }),
      ),
      map: (rp) =>
          _records(_jsonBody(rp)).map(VolunteerOrganization.fromJson).toList(),
    );
  }

  /// 봉사 기관 상세 (/v1/volunteers/organizations/{organizationId}) - GET
  Future<RequestResult<VolunteerOrganizationDetail>> getVolunteerOrganization(
    int organizationId,
  ) {
    return _send(
      () async => await get('/v1/volunteers/organizations/$organizationId'),
      map: (rp) {
        final body = _jsonBody(rp) as Map<String, dynamic>;
        _record(body['organization'], expectedId: organizationId);
        if (body['subscriptionId'] != null) _id(body['subscriptionId']);
        _records(body['programs']);
        return VolunteerOrganizationDetail.fromJson(body);
      },
    );
  }

  /// 봉사 북마크 토글 (/v1/volunteer-bookmarks/{programId}) - POST
  ///
  /// DU-IT 행사로 올라온 봉사도 행사 북마크가 아니라 이 북마크를 쓴다.
  Future<RequestResult<bool>> toggleVolunteerBookmark(int programId) {
    return _send(
      () async => await post('/v1/volunteer-bookmarks/$programId', null),
      map: (rp) => _bookmarkState(rp, 'programId', programId),
    );
  }

  /// 북마크한 봉사 (/v1/volunteer-bookmarks) - GET, 최근에 북마크한 순
  Future<RequestResult<VolunteerProgramPage>> getVolunteerBookmarks({
    String? cursor,
    int size = 50,
  }) {
    return _send(
      () async => await get(
        '/v1/volunteer-bookmarks',
        query: _cleanQuery({'cursor': cursor, 'size': size}),
      ),
      map: (rp) => VolunteerProgramPage.fromJson(_page(rp)),
    );
  }

  /// The feed searches 2 to 50 characters, counted as the server counts
  /// them. A shorter search is no search, and a longer one keeps its first 50.
  static String? volunteerSearchKeyword(String? keyword) {
    final trimmed = keyword?.trim() ?? '';
    if (trimmed.length < 2) return null;
    if (trimmed.length <= 50) return trimmed;
    var end = 50;
    // Keep an emoji whole rather than half of it.
    final last = trimmed.codeUnitAt(end - 1);
    if (last >= 0xD800 && last <= 0xDBFF) end--;
    final cut = trimmed.substring(0, end).trim();
    // Cut at a run of spaces, too little may be left to search.
    return cut.length < 2 ? null : cut;
  }

  // ---------- Subscription ----------

  // The filter editor identifies conditions by their target. A missing target
  // would merge distinct conditions into one key and later delete both.
  static NotificationSubscription _subscription(Map<String, dynamic> row) {
    final item = NotificationSubscription.fromJson(row);
    switch (item.type) {
      case NotificationSubscriptionType.eventKeyword:
      case NotificationSubscriptionType.jobKeyword:
      case NotificationSubscriptionType.volunteerKeyword:
        if (row['keyword'] is! String || item.keyword!.trim().isEmpty) {
          throw const FormatException('Missing keyword');
        }
      case NotificationSubscriptionType.eventHost:
        _record(row['host']);
      case NotificationSubscriptionType.eventType:
        if (item.eventTypeCode == null) {
          throw const FormatException('Missing event type');
        }
      case NotificationSubscriptionType.jobCompany:
        _record(row['company']);
      case NotificationSubscriptionType.volunteerOrganization:
        _record(row['volunteerOrganization']);
      case NotificationSubscriptionType.volunteerRegion:
        if (item.region == null) throw const FormatException('Invalid region');
    }
    if (item.type.isVolunteer &&
        row.containsKey('eligibility') &&
        item.eligibility == null) {
      throw const FormatException('Invalid eligibility');
    }
    return item;
  }

  /// 맞춤 알림 조건 (/v1/subscriptions) - GET
  ///
  /// 봉사 조건도 함께 받는다. 서버가 나중에 새 종류를 더해도 그 조건만
  /// 건너뛰고 나머지는 보여 준다.
  Future<RequestResult<List<NotificationSubscription>>> getSubscriptions({
    NotificationSubscriptionType? type,
  }) async {
    return _send(
      () async => await get(
        '/v1/subscriptions',
        query: _cleanQuery({
          'type': type?.serverValue,
          // The server keeps them from apps that would drop the whole list.
          'includeVolunteer': type == null ? true : null,
        }),
      ),
      map: (rp) {
        // The server also keeps kinds this app does not offer, made on the
        // web; they are left as they are rather than failing the list.
        final rows = (_jsonBody(rp) as List).cast<Map<String, dynamic>>();
        final known = rows.where(
          (row) =>
              NotificationSubscriptionType.fromServerValue(
                row['type'] as String,
              ) !=
              null,
        );
        return _records(known.toList()).map(_subscription).toList();
      },
    );
  }

  Future<RequestResult<NotificationSubscription>> createSubscription(
    NotificationSubscriptionDraft draft,
  ) async {
    return _send(
      () async => await post('/v1/subscriptions', draft.toCreateJson()),
      map: (rp) {
        final saved = _subscription(_record(_jsonBody(rp)));
        if (saved.toDraft().key != draft.key ||
            (draft.type.isVolunteer &&
                (saved.eligibility ?? VolunteerEligibility.all) !=
                    (draft.eligibility ?? VolunteerEligibility.all))) {
          throw const FormatException('Unexpected subscription');
        }
        return saved;
      },
    );
  }

  Future<RequestResult<bool>> deleteSubscription(int subscriptionId) =>
      _delete('/v1/subscriptions/$subscriptionId');

  // ---------- Company ----------

  /// 회사 찾기 (/v1/companies) - GET
  ///
  /// [keyword] 가 없으면 지금 채용 중인 공고가 많은 회사 순으로 준다. 이름은
  /// 띄어쓰기·대소문자를 무시하고 찾는다.
  Future<RequestResult<CompanyPage>> searchCompanies({
    String? keyword,
    int page = 0,
    int size = 20,
  }) {
    final trimmed = keyword?.trim();
    return _send(
      () async => await get(
        '/v1/companies',
        query: _cleanQuery({
          'keyword': trimmed == null || trimmed.isEmpty ? null : trimmed,
          'page': page,
          'size': size,
        }),
      ),
      map: (rp) => CompanyPage.fromJson(_page(rp)),
    );
  }

  /// 회사 상세 (/v1/companies/{companyId}) - GET
  Future<RequestResult<Company>> getCompanyDetail(int companyId) {
    return _send(
      () async => await get('/v1/companies/$companyId'),
      map: (rp) =>
          Company.fromJson(_record(_jsonBody(rp), expectedId: companyId)),
    );
  }

  /// 북마크한 회사 (/v1/companies/bookmarked) - GET, 최근에 북마크한 순
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() {
    return _send(
      () async => await get('/v1/companies/bookmarked'),
      map: (rp) => _records(_jsonBody(rp)).map(Company.fromJson).toList(),
    );
  }

  /// 회사 북마크 토글 (/v1/company-bookmarks/{companyId}) - POST
  Future<RequestResult<bool>> toggleCompanyBookmark(int companyId) {
    return _send(
      () async => await post('/v1/company-bookmarks/$companyId', null),
      map: (rp) => _bookmarkState(rp, 'companyId', companyId),
    );
  }

  // ---------- Host ----------

  /// 주최 목록 조회 (/hosts) - GET
  Future<RequestResult<List<Host>>> getHosts({
    int page = 0,
    int size = 10,
    SortDirection? sortDirection, // 'ASC' | 'DESC'
    String? field, // 'ID' | 'NAME'
  }) async {
    return _send(
      () async => await get(
        '/v1/hosts',
        query: _cleanQuery({
          'page': page,
          'size': size,
          'sortDirection': sortDirection?.name,
          'field': field,
        }),
      ),
      map: (rp) {
        List<Host> hosts = [];
        for (Map ele in json.decode(rp.bodyString!)['content']) {
          hosts.add(Host.fromJson(Map.from(ele)));
        }

        return hosts;
      },
    );
  }

  // ---------- Bookmark ----------

  /// 북마크 토글 (/bookmarks/{eventId}) - POST (200)
  Future<RequestResult<bool>> toggleBookmark(int eventId) async {
    return _send(
      () async => await post('/v1/bookmarks/$eventId', null),
      map: (rp) => _bookmarkState(rp, 'eventId', eventId),
    );
  }

  // ---------- View ----------

  /// 조회수 증가 (/views/{eventId}) - PATCH (204)
  Future<void> increaseViewCount(int eventId) async {
    await _send(() => patch('/v1/views/$eventId', null), map: (_) => true);
  }

  // ---------- Assistant ----------

  /// The API's base address, for requests this client does not send itself.
  String? get serverBaseUrl => httpClient.baseUrl;

  /// A bearer token for the signed-in user, for requests sent around
  /// GetConnect, such as the assistant's streams. [refresh] signs in again
  /// first, after the server turned the last token down. Null for a guest,
  /// when the account changed meanwhile, or when the server turned the
  /// account down. Throws [TokenUnavailableException] when signing in could
  /// not finish for now, as without a connection: asking again may work.
  Future<String?> accessToken({bool refresh = false}) async {
    final uid = _currentUser()?.uid;
    if (uid == null) return null;
    if (refresh || uid != _tokenUid || _token == null) {
      final result = await loginAndRefreshToken();
      if (_currentUser()?.uid != uid) return null;
      if (_turnsAccountDown(result)) return null;
      if (result case RequestFail(:final response)) {
        throw TokenUnavailableException(response?.statusCode);
      }
    } else if (_loginUid == uid && _loginFuture != null) {
      await _loginFuture;
    }
    if (_currentUser()?.uid != uid || _tokenUid != uid) return null;
    return _token;
  }

  static Object? _jsonBody(Response rp) {
    final text = rp.bodyString;
    if (text == null || text.isEmpty) return rp.body;
    return json.decode(text);
  }

  /// AI 비서 상태 (/assistant/status) - GET
  Future<RequestResult<AssistantStatus>> getAssistantStatus({
    String? screen,
    String? ref,
  }) => _send(
    () => get(
      '/v1/assistant/status',
      query: _cleanQuery({'screen': screen, 'ref': ref}),
    ),
    map: (rp) => AssistantStatus.fromJson(_jsonBody(rp)),
  );

  /// AI 비서 대화 기록 (/assistant/messages) - GET, 오래된 것부터
  Future<RequestResult<AssistantHistoryPage>> getAssistantHistory({
    int? before,
    int size = 20,
  }) => _send(
    () => get(
      '/v1/assistant/messages',
      query: _cleanQuery({'before': before, 'size': size}),
    ),
    map: (rp) {
      final body = _jsonBody(rp) as Map<String, dynamic>;
      final items = _records(body['items'], key: 'turnId');
      if (asBool(body['hasMore']) == true) {
        final next = _id(body['nextBefore']);
        if (items.isEmpty || (before != null && next >= before)) {
          throw const FormatException('History did not advance');
        }
      }
      return AssistantHistoryPage.fromJson(body);
    },
  );

  /// AI 비서 대화 지우기 (/assistant/messages) - DELETE (204)
  Future<RequestResult<bool>> clearAssistantHistory() =>
      _send(() => delete('/v1/assistant/messages'), map: _noContent);

  /// AI 비서 답 멈추기 (/assistant/turns/{turnId}/cancel) - POST
  Future<RequestResult<bool>> cancelAssistantTurn(int turnId) => _send(
    () => post('/v1/assistant/turns/$turnId/cancel', null),
    map: (rp) => asBool(asJsonMap(_jsonBody(rp))?['cancelled']) ?? false,
  );

  /// AI 비서 답 평가 (/assistant/turns/{turnId}/feedback) - PUT (204)
  Future<RequestResult<bool>> setAssistantFeedback(
    int turnId, {
    required String? feedback,
    String? reason,
  }) => _send(
    () => put('/v1/assistant/turns/$turnId/feedback', {
      'feedback': feedback,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    }),
    map: _noContent,
  );

  /// AI 비서 기억 목록 (/assistant/memories) - GET
  Future<RequestResult<AssistantMemories>> getAssistantMemories() => _send(
    () => get('/v1/assistant/memories'),
    map: (rp) {
      final body = _jsonBody(rp) as Map<String, dynamic>;
      final items = _records(body['items']);
      final memories = AssistantMemories.fromJson(body);
      if (memories.items.length != items.length ||
          asBool(body['enabled']) == null) {
        throw const FormatException('Incomplete memories');
      }
      return memories;
    },
  );

  /// AI 비서 기억 추가 (/assistant/memories) - POST (201)
  Future<RequestResult<AssistantMemory>> addAssistantMemory({
    required String category,
    required String content,
  }) => _send(
    () => post('/v1/assistant/memories', {
      'category': category,
      'content': content,
    }),
    map: (rp) =>
        AssistantMemory.fromJson(_record(_jsonBody(rp))) ??
        (throw const FormatException('memory')),
  );

  /// AI 비서 기억 고치기 (/assistant/memories/{memoryId}) - PATCH
  Future<RequestResult<AssistantMemory>> updateAssistantMemory(
    int memoryId, {
    String? category,
    String? content,
  }) => _send(
    () => patch('/v1/assistant/memories/$memoryId', {
      'category': ?category,
      'content': ?content,
    }),
    map: (rp) =>
        AssistantMemory.fromJson(
          _record(_jsonBody(rp), expectedId: memoryId),
        ) ??
        (throw const FormatException('memory')),
  );

  /// AI 비서 기억 지우기 (/assistant/memories/{memoryId}) - DELETE (204)
  Future<RequestResult<bool>> deleteAssistantMemory(int memoryId) =>
      _send(() => delete('/v1/assistant/memories/$memoryId'), map: _noContent);

  /// AI 비서 기억 모두 지우기 (/assistant/memories) - DELETE (204)
  Future<RequestResult<bool>> deleteAllAssistantMemories() =>
      _send(() => delete('/v1/assistant/memories'), map: _noContent);

  /// AI 비서 기억 켜기·끄기 (/assistant/memories/settings) - PUT (204)
  Future<RequestResult<bool>> setAssistantMemoryEnabled(bool enabled) => _send(
    () => put('/v1/assistant/memories/settings', {'enabled': enabled}),
    map: _noContent,
  );

  /// AI 비서가 근무표를 읽게 두기·막기 (/assistant/duty-access) - PUT (204)
  Future<RequestResult<bool>> setAssistantDutyAccess(bool allowed) => _send(
    () => put('/v1/assistant/duty-access', {'allowed': allowed}),
    map: _noContent,
  );

  static final _assistantWidgetId = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

  /// AI 비서 위젯 입력 저장 (/assistant/turns/{turnId}/widgets/{widgetId}/inputs) - PUT
  Future<RequestResult<int>> saveAssistantWidgetInputs(
    int turnId,
    String widgetId, {
    required Map<String, Object?> inputs,
    String? deviceId,
  }) {
    // An id from an answer goes into the path only as the server shapes it.
    if (!_assistantWidgetId.hasMatch(widgetId)) {
      return Future.value(RequestFail(null));
    }
    return _send(
      () => put('/v1/assistant/turns/$turnId/widgets/$widgetId/inputs', {
        'inputs': inputs,
        'deviceId': ?deviceId,
      }),
      map: (rp) {
        // A synthetic revision of zero would drop the pending edit and
        // let older input from another device overwrite it.
        final body = _jsonBody(rp) as Map<String, dynamic>;
        final revision = body['revision'];
        if (revision is! int ||
            revision <= 0 ||
            (body.containsKey('turnId') && _id(body['turnId']) != turnId) ||
            (body.containsKey('widgetId') && body['widgetId'] != widgetId)) {
          throw const FormatException('Invalid widget save confirmation');
        }
        return revision;
      },
    );
  }

  static final _assistantActionId = RegExp(r'^[A-Za-z0-9_-]{8,40}$');

  /// AI 비서 버튼 실행 (/assistant/actions/{actionId}) - POST
  Future<RequestResult<AssistantActionResult>> runAssistantAction(
    String actionId,
  ) {
    // An id from an answer goes into the path only as the server shapes it.
    if (!_assistantActionId.hasMatch(actionId)) {
      return Future.value(RequestFail(null));
    }
    return _send(
      () => post('/v1/assistant/actions/$actionId', null),
      map: (rp) => AssistantActionResult.fromJson(_jsonBody(rp), actionId),
    );
  }
}

class _RequestSession {
  _RequestSession(this.account, this.memberId);

  final (String?, int) account;
  int? memberId;
  bool finished = false;
  bool guestFallback = false;
}

/// Not an [Exception], which GetConnect would answer for as if the server
/// could not be reached.
class _SessionChanged extends Error {}

class _LoginUnavailable extends Error {
  _LoginUnavailable(this.failure);
  final RequestFail failure;
}

/// Signing in could not finish for now, as without a connection or while
/// the server was down. Asking again may work; signing in again is not
/// needed.
class TokenUnavailableException implements Exception {
  const TokenUnavailableException(this.statusCode);

  /// What the server answered, if it did: 0 when it could not be reached.
  final int? statusCode;

  @override
  String toString() => 'TokenUnavailableException($statusCode)';
}

sealed class RequestResult<T> {}

class RequestSuccess<T> extends RequestResult<T> {
  final T data;

  /// A signed-in user temporarily got a public answer. Its bookmark flags
  /// must not overwrite the account's saved preview.
  final bool guestFallback;

  RequestSuccess(this.data, {this.guestFallback = false});
}

class RequestFail extends RequestResult<Never> {
  final Response? response;
  late final ServerFail? serverFail;

  RequestFail(this.response) {
    final body = response?.bodyString;
    // A 304, or a gateway's error, comes with nothing in it.
    if (body != null && body.isNotEmpty) {
      try {
        serverFail = ServerFail.fromJson(json.decode(body));
      } catch (e, s) {
        serverFail = null;
        unawaited(reportError('Invalid API error (${e.runtimeType})', s));
      }
    } else {
      serverFail = null;
    }
  }
}

class EmptyBody {}
