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
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';

class ApiClient extends GetConnect {
  ApiClient({this._background = false, User? Function()? currentFirebaseUser})
    : _currentUser = currentFirebaseUser ?? _firebaseUser;

  static User? _firebaseUser() => FirebaseAuth.instance.currentUser;
  final User? Function() _currentUser;
  final bool _background;
  final _requestSessionKey = Object();
  int _generation = 0;
  int _loginAttempt = 0;
  (String?, int) get _session => (_currentUser()?.uid, _generation);
  String? _loginUid;
  Future<RequestResult<LoginResult>>? _loginFuture;
  String? _tokenUid;
  String? _token;

  // GetConnect recreates the request on a 401. Keep both attempts bound to
  // the account that initiated the operation, including anonymous requests.
  String? _requestUid() {
    final session = Zone.current[_requestSessionKey] as (String?, int)?;
    if (session != _session) throw _SessionChanged();
    return session?.$1;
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
      final path = request.url.path;
      final isAuthPath = path.contains('/v1/auth/');
      if (isAuthPath) return request;

      final uid = _requestUid();
      final deviceRequest = path.contains('/v1/users/device/');
      // An account's first request, such as a list reloading the moment it
      // signs in, starts that account's login: sent anonymous, it would get
      // a guest's answer, such as postings without their bookmarks. So does
      // the next one after a login that could not finish.
      if (uid != null &&
          uid != _tokenUid &&
          (deviceRequest || _loginUid != uid)) {
        await loginAndRefreshToken();
      } else if (_loginUid == uid) {
        await _loginFuture;
      }
      _requestUid();
      if (deviceRequest &&
          (uid == null || uid != _tokenUid || _token == null)) {
        throw _SessionChanged();
      }
      request.headers.remove('Authorization');
      if (uid != null && uid == _tokenUid && _token != null) {
        request.headers['Authorization'] = 'Bearer $_token';
      }
      return request;
    });

    httpClient.addAuthenticator<void>((request) async {
      if (!request.url.path.contains('/v1/auth/') && _requestUid() != null) {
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

  RequestResult<T> _wrap<T>(Response rp, T Function(Response rp)? map) {
    if (rp.isOk || rp.statusCode == 201 || rp.statusCode == 204) {
      try {
        if (T == EmptyBody) {
          return RequestSuccess<T>(EmptyBody() as T);
        }

        return RequestSuccess<T>(map!(rp));
      } catch (e, s) {
        if (kDebugMode) rethrow;

        FirebaseCrashlytics.instance.recordError(e, s, fatal: false);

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
  }) async {
    try {
      final session = _session;
      // GetConnect's own limit ends where the answer begins, and would wait
      // without end for the rest of one that stalls.
      final rp = await runZoned(
        reqFn,
        zoneValues: {_requestSessionKey: session},
      ).timeout(httpClient.timeout * 4);
      if (_session != session) return RequestFail(null);
      if (rp.statusCode == null) return _unanswered(rp.statusText);
      return _wrap<T>(rp, map);
    } on _SessionChanged {
      return RequestFail(null);
    } on TimeoutException catch (e) {
      return _unanswered('$e');
    } catch (e, s) {
      if (kDebugMode) rethrow;
      FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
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
    }
  }

  /// Deletes what [path] names. What is gone already counts as deleted: it
  /// went on another device, or the answer to an earlier try was lost.
  Future<RequestResult<bool>> _delete(String path) async {
    final result = await _send(
      () => delete(path),
      map: (rp) => rp.statusCode == HttpStatus.noContent,
    );
    return result is RequestFail &&
            result.response?.statusCode == HttpStatus.notFound
        ? RequestSuccess(true)
        : result;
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
          // Alarms about volunteer programs come only to apps that open them.
          'includeVolunteer': 'true',
        },
      ),
      map: (rp) {
        List<AppNotification> list = [];

        var body = rp.body;
        if (body is! Map) return list;

        var rawList = body['content'];
        for (Map data in rawList) {
          list.add(AppNotification.fromJson(Map<String, dynamic>.from(data)));
        }

        return list;
      },
    );
  }

  /// 알람 하나 읽음 처리 (/alarms/{alarmId}/read) - 푸시를 눌러 열었을 때
  Future<RequestResult<bool>> readNotification(int alarmId) async {
    return await _send(
      () async => await patch('/v1/alarms/$alarmId/read', null),
      map: (rp) => rp.statusCode == HttpStatus.noContent,
    );
  }

  /// 알람 모두 읽음 처리 (/alarms/read-all)
  Future<RequestResult<bool>> readAllNotification() async {
    return await _send(
      () async => await patch('/v1/alarms/read-all', null),
      map: (rp) {
        if (rp.statusCode == HttpStatus.noContent) return true;
        return false;
      },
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
    if (_tokenUid != uid) {
      _tokenUid = null;
      _token = null;
    }
    if (_loginUid == uid && _loginFuture != null) return _loginFuture!;
    _loginUid = uid;
    final attempt = ++_loginAttempt;
    return _loginFuture = _login(firebaseUser, attempt).whenComplete(() {
      if (_loginAttempt == attempt) _loginFuture = null;
    });
  }

  Future<RequestResult<LoginResult>> _login(User? user, int attempt) async {
    if (user == null) return RequestFail(null);
    String? fbToken;
    try {
      fbToken = await user.getIdToken().timeout(const Duration(seconds: 15));
    } catch (ex, st) {
      FirebaseCrashlytics.instance.recordError(ex, st);
    }

    bool active() =>
        _currentUser()?.uid == user.uid && _loginAttempt == attempt;
    if (!active()) return RequestFail(null);
    if (fbToken == null) {
      _loginUid = null;
      return RequestFail(null);
    }
    final result = await _send<LoginResult>(
      () => post('/v1/auth/social', fbToken),
      map: (rp) => LoginResult.fromJson(json.decode(rp.bodyString!)),
    );
    if (!active()) return RequestFail(null);
    if (result is RequestSuccess<LoginResult>) {
      _tokenUid = user.uid;
      _token = result.data.accessToken;
      final auth = Get.find<AuthService>();
      auth.appUser = result.data.user;
      await auth.syncAnalyticsUserId();
    } else if (!_turnsAccountDown(result)) {
      _loginUid = null;
    }
    return result;
  }

  /// Whether the server refused the account, rather than could not answer for
  /// now.
  static bool _turnsAccountDown(RequestResult<LoginResult> result) =>
      result is RequestFail &&
      (result.response?.statusCode == HttpStatus.unauthorized ||
          result.response?.statusCode == HttpStatus.forbidden);

  // ---------- User ----------

  /// 현재 사용자 정보 조회 (/users/me) - GET
  Future<RequestResult<AppUser>> getCurrentUser() async {
    final uid = _currentUser()?.uid;
    final result = await _send<AppUser>(
      () async => await get('/v1/users/me'),
      map: (rp) => AppUser.fromJson(json.decode(rp.bodyString!)),
    );
    await _applyCurrentUser(result, uid);
    return result;
  }

  Future<RequestResult<AppUser>> updateUserSettings(
    AlarmSettings alarmSettings,
  ) async {
    final uid = _currentUser()?.uid;
    final result = await _send<AppUser>(
      () async => await patch('/v1/users/settings', {
        // Kept for compatibility with the settings API; device saves are manual.
        'autoAddBookmarkToCalendar': false,
        'alarmSettings': alarmSettings.toJson(),
      }),
      map: (rp) => AppUser.fromJson(json.decode(rp.bodyString!)),
    );
    await _applyCurrentUser(result, uid);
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
      map: (_) => true,
    );
  }

  /// 현재 사용자 닉네임 수정 (/users/nickname) - PATCH
  Future<RequestResult<bool>> updateCurrentUserNickname(String nickname) async {
    return _send(
      () async => await patch(
        '/v1/users/nickname',
        jsonEncode({'nickname': nickname.trim()}),
      ),
      map: (_) => true,
    );
  }

  /// 회원탈퇴 (/users) - DELETE
  Future<RequestResult<void>> withdrawUser() async {
    return _send(() async => await delete('/v1/users'), map: (_) => true);
  }

  /// 알림 - 사용자 기기 등록 (/users/device/{token}) - PATCH
  Future<RequestResult<void>> registerDevice(String token) {
    return _send(
      () => patch('/v1/users/device/${Uri.encodeComponent(token)}', {}),
      map: (_) => true,
    );
  }

  /// 알림 - 사용자 기기 삭제 (/users/device/{token}) - DELETE
  Future<RequestResult<void>> unregisterDevice(String token) {
    return _send(
      () => delete('/v1/users/device/${Uri.encodeComponent(token)}'),
      map: (_) => true,
    );
  }

  // ---------- Event ----------

  /// 행사 목록 조회 (/v2/events) - GET
  Future<RequestResult<EventsResponse>> getEvents({
    String? cursor,
    bool finished = false,
    bool bookmarked = false,
    int size = 10,
    String field = 'CREATED_AT',
    EventTypeQuery types = EventTypeQuery.all,
    int? hostId,
    String? searchKeyword,
    bool recruitingOnly = false,
    DateTime? eventDateFrom,
    DateTime? eventDateTo,
    DateTime? recruitmentDateFrom,
    DateTime? recruitmentDateTo,
  }) async {
    final query = Uri(
      queryParameters: {
        'bookmarked': bookmarked.toString(),
        'size': size.toString(),
        'field': field,
        if (recruitingOnly)
          'status': 'RECRUITING'
        else
          'statusGroup': finished ? 'FINISHED' : 'ACTIVE',
        if (cursor != null) 'cursor': cursor,
        if (types.codes.isNotEmpty) types.parameter: types.codes,
        if (hostId != null) 'hostId': hostId.toString(),
        if (searchKeyword != null) 'searchKeyword': searchKeyword,
        if (eventDateFrom != null)
          'eventDateFrom': AppUtils.formatIsoDate(eventDateFrom),
        if (eventDateTo != null)
          'eventDateTo': AppUtils.formatIsoDate(eventDateTo),
        if (recruitmentDateFrom != null)
          'recruitmentDateFrom': AppUtils.formatIsoDate(recruitmentDateFrom),
        if (recruitmentDateTo != null)
          'recruitmentDateTo': AppUtils.formatIsoDate(recruitmentDateTo),
      },
    ).query;

    return await getEventsByUrl('/v2/events?$query');
  }

  Future<RequestResult<EventsResponse>> getEventsByUrl(String url) async {
    return _send(
      () async => await get(url),
      map: (rp) {
        String bodyString = rp.bodyString!;
        EventsResponse rep = EventsResponse.fromJson(json.decode(bodyString));
        rep = rep.copyWith(reqUrl: rp.request?.url.toString());

        return rep;
      },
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
      map: (rp) => EventDetail.fromJson(
        json.decode(rp.bodyString!) as Map<String, dynamic>,
      ),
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
      map: (rp) {
        List<Event> events = [];
        for (Map ele in json.decode(rp.bodyString!)) {
          events.add(Event.fromJson(ele as Map<String, dynamic>));
        }

        return events;
      },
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
      map: (rp) => JobPostingsResponse.fromJson(json.decode(rp.bodyString!)),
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
      map: (rp) => [
        for (final item in json.decode(rp.bodyString!) as List)
          JobPosting.fromJson(item as Map<String, dynamic>),
      ],
    );
  }

  Future<RequestResult<JobPosting>> getJobPostingDetail(
    int jobPostingId,
  ) async {
    return _send(
      () async => await get('/v1/job-postings/$jobPostingId'),
      map: (rp) => JobPosting.fromJson(json.decode(rp.bodyString!)),
    );
  }

  Future<RequestResult<bool>> toggleJobBookmark(int jobPostingId) async {
    return _send(
      () async => await post('/v1/job-bookmarks/$jobPostingId', null),
      map: (rp) => json.decode(rp.bodyString!)['isBookmarked'] as bool,
    );
  }

  // ---------- Volunteer ----------

  /// 봉사 피드 (/v1/volunteers) - GET
  ///
  /// [categories] 가 비면 서버가 간호·의료 현장·건강 캠페인만 준다. 검색어는
  /// 2~50자일 때만 보낸다. 청소년만 받는 봉사와 숨긴 카드는 오지 않는다.
  Future<RequestResult<VolunteerProgramPage>> getVolunteers({
    String? cursor,
    int size = 20,
    VolunteerSortingType sort = VolunteerSortingType.deadline,
    Iterable<VolunteerCategory> categories = const [],
    VolunteerEligibility eligibility = VolunteerEligibility.all,
    Iterable<WorkRegion> regions = const [],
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
      map: (rp) => VolunteerProgramPage.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!) as Map),
      ),
    );
  }

  /// 봉사 상세 (/v1/volunteers/{programId}) - GET. 마감한 카드도 준다.
  Future<RequestResult<VolunteerProgramDetail>> getVolunteerDetail(
    int programId,
  ) {
    return _send(
      () async => await get('/v1/volunteers/$programId'),
      map: (rp) => VolunteerProgramDetail.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!) as Map),
      ),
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
      map: (rp) => [
        for (final item in json.decode(rp.bodyString!) as List)
          if (item is Map)
            VolunteerOrganization.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }

  /// 봉사 기관 상세 (/v1/volunteers/organizations/{organizationId}) - GET
  Future<RequestResult<VolunteerOrganizationDetail>> getVolunteerOrganization(
    int organizationId,
  ) {
    return _send(
      () async => await get('/v1/volunteers/organizations/$organizationId'),
      map: (rp) => VolunteerOrganizationDetail.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!) as Map),
      ),
    );
  }

  /// 봉사 북마크 토글 (/v1/volunteer-bookmarks/{programId}) - POST
  ///
  /// DU-IT 행사로 올라온 봉사도 행사 북마크가 아니라 이 북마크를 쓴다.
  Future<RequestResult<bool>> toggleVolunteerBookmark(int programId) {
    return _send(
      () async => await post('/v1/volunteer-bookmarks/$programId', null),
      map: (rp) => json.decode(rp.bodyString!)['isBookmarked'] as bool,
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
      map: (rp) => VolunteerProgramPage.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!) as Map),
      ),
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
        final body = rp.bodyString == null
            ? rp.body
            : json.decode(rp.bodyString!);
        if (body is! List) return <NotificationSubscription>[];

        // The server also keeps kinds this app does not offer, made on the
        // web; they are left as they are rather than failing the list.
        return [
          for (final item in body.whereType<Map>())
            if (NotificationSubscriptionType.fromServerValue(
                  item['type']?.toString(),
                ) !=
                null)
              NotificationSubscription.fromJson(
                Map<String, dynamic>.from(item),
              ),
        ];
      },
    );
  }

  Future<RequestResult<NotificationSubscription>> createSubscription(
    NotificationSubscriptionDraft draft,
  ) async {
    return _send(
      () async => await post('/v1/subscriptions', draft.toCreateJson()),
      map: (rp) => NotificationSubscription.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!)),
      ),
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
      map: (rp) => CompanyPage.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!) as Map),
      ),
    );
  }

  /// 회사 상세 (/v1/companies/{companyId}) - GET
  Future<RequestResult<Company>> getCompanyDetail(int companyId) {
    return _send(
      () async => await get('/v1/companies/$companyId'),
      map: (rp) => Company.fromJson(
        Map<String, dynamic>.from(json.decode(rp.bodyString!) as Map),
      ),
    );
  }

  /// 북마크한 회사 (/v1/companies/bookmarked) - GET, 최근에 북마크한 순
  Future<RequestResult<List<Company>>> getBookmarkedCompanies() {
    return _send(
      () async => await get('/v1/companies/bookmarked'),
      map: (rp) {
        final body = rp.bodyString == null
            ? rp.body
            : json.decode(rp.bodyString!);
        if (body is! List) return <Company>[];

        return [
          for (final item in body)
            if (item is Map) Company.fromJson(Map<String, dynamic>.from(item)),
        ];
      },
    );
  }

  /// 회사 북마크 토글 (/v1/company-bookmarks/{companyId}) - POST
  Future<RequestResult<bool>> toggleCompanyBookmark(int companyId) {
    return _send(
      () async => await post('/v1/company-bookmarks/$companyId', null),
      map: (rp) => json.decode(rp.bodyString!)['isBookmarked'] as bool,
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
      map: (rp) => json.decode(rp.bodyString!)['isBookmarked'] as bool,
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
    if (text == null || text.isEmpty) return null;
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
    map: (rp) => AssistantHistoryPage.fromJson(_jsonBody(rp)),
  );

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
    map: (_) => true,
  );

  /// AI 비서 기억 목록 (/assistant/memories) - GET
  Future<RequestResult<AssistantMemories>> getAssistantMemories() => _send(
    () => get('/v1/assistant/memories'),
    map: (rp) => AssistantMemories.fromJson(_jsonBody(rp)),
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
        AssistantMemory.fromJson(_jsonBody(rp)) ??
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
        AssistantMemory.fromJson(_jsonBody(rp)) ??
        (throw const FormatException('memory')),
  );

  /// AI 비서 기억 지우기 (/assistant/memories/{memoryId}) - DELETE (204)
  Future<RequestResult<bool>> deleteAssistantMemory(int memoryId) =>
      _send(() => delete('/v1/assistant/memories/$memoryId'), map: (_) => true);

  /// AI 비서 기억 모두 지우기 (/assistant/memories) - DELETE (204)
  Future<RequestResult<bool>> deleteAllAssistantMemories() =>
      _send(() => delete('/v1/assistant/memories'), map: (_) => true);

  /// AI 비서 기억 켜기·끄기 (/assistant/memories/settings) - PUT (204)
  Future<RequestResult<bool>> setAssistantMemoryEnabled(bool enabled) => _send(
    () => put('/v1/assistant/memories/settings', {'enabled': enabled}),
    map: (_) => true,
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
      map: (rp) => asInt(asJsonMap(_jsonBody(rp))?['revision']) ?? 0,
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

/// Not an [Exception], which GetConnect would answer for as if the server
/// could not be reached.
class _SessionChanged extends Error {}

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

  RequestSuccess(this.data);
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
        if (kDebugMode) print(e);
        serverFail = null;
        FirebaseCrashlytics.instance.recordError(e, s, fatal: false);
      }
    } else {
      serverFail = null;
    }
  }
}

class EmptyBody {}
