import CryptoKit
import FirebaseAuth
import Flutter
import Foundation

// MARK: - Environment

/// What Siri shares with the Flutter app: its server, its links, and the
/// Korean time its API speaks.
enum DuitEnvironment {
  /// The server of the Flutter app's bundled `.env`, without a trailing slash.
  static let serverBase: String? = {
    let key = FlutterDartProject.lookupKey(forAsset: ".env")
    guard let path = Bundle.main.path(forResource: key, ofType: nil),
      let text = try? String(contentsOfFile: path, encoding: .utf8),
      let value = dotEnvValue(named: "server", in: text)
    else { return nil }
    return normalizedBase(value)
  }()

  /// Matches the Flutter app's `Duit-Client` agent, marked as Siri's.
  static let userAgent: String = {
    #if DEBUG
      let mode = "debug"
    #else
      let mode = "release"
    #endif
    return "Duit-Client/1.0.0 (flutter; ios; siri; \(mode))"
  }()

  /// The link the app shares for an event. It opens the event in the app.
  static func eventShareURL(_ id: Int) -> URL {
    URL(string: "https://www.dutyit.net/visitEvent/\(id)?openIn=app")!
  }

  static func dotEnvValue(named name: String, in text: String) -> String? {
    for rawLine in text.components(separatedBy: .newlines) {
      var line = rawLine.trimmingCharacters(in: .whitespaces)
      if line.isEmpty || line.hasPrefix("#") { continue }
      if line.hasPrefix("export ") {
        line = String(line.dropFirst("export ".count)).trimmingCharacters(in: .whitespaces)
      }
      guard let separator = line.firstIndex(of: "="),
        line[..<separator].trimmingCharacters(in: .whitespaces) == name
      else { continue }
      var value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
      if value.count >= 2, let quote = value.first, quote == value.last, quote == "\"" || quote == "'" {
        value = String(value.dropFirst().dropLast())
      } else if let comment = value.range(of: " #") {
        value = value[..<comment.lowerBound].trimmingCharacters(in: .whitespaces)
      }
      return value
    }
    return nil
  }

  static func normalizedBase(_ value: String) -> String? {
    var base = value.trimmingCharacters(in: .whitespacesAndNewlines)
    while base.hasSuffix("/") { base.removeLast() }
    guard let url = URL(string: base), url.host != nil,
      let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http"
    else { return nil }
    return base
  }
}

extension DuitEvent {
  var shareURL: URL { DuitEnvironment.eventShareURL(id) }
}

// MARK: - Account

/// The Firebase account the Flutter app signed in with. Both share one
/// Firebase instance, so signing out in the app signs Siri out too.
enum DuitAccount {
  @MainActor
  static func currentUser() -> User? {
    guard AppDelegate.prepareFirebase() else { return nil }
    return Auth.auth().currentUser
  }

  static func currentUID() async -> String? {
    await MainActor.run { currentUser()?.uid }
  }

  /// Counts account changes since launch, so that work begun for one
  /// account can tell, before it shows or keeps anything, that the account
  /// is gone.
  static var generation: Int {
    generationLock.lock()
    defer { generationLock.unlock() }
    return generationValue
  }

  /// The app signed in, out, or into another account.
  static func accountChanged() {
    generationLock.lock()
    generationValue += 1
    generationLock.unlock()
  }

  private static let generationLock = NSLock()
  nonisolated(unsafe) private static var generationValue = 0

  /// A private label for an account, stored next to the data kept for it so
  /// that one account never sees another's.
  static func ownerKey(_ uid: String?) -> String? {
    guard let uid else { return nil }
    return SHA256.hash(data: Data(uid.utf8)).map { String(format: "%02x", $0) }.joined()
  }
}

// MARK: - Errors

/// Why a Siri request did not finish, said as the app would say it.
@available(iOS 17.0, *)
enum DuitSiriError: Error, CustomLocalizedStringResourceConvertible {
  case signInRequired
  case accountChanged
  case notConfigured
  case offline
  case unavailable
  case notFound
  case server(String)
  case eventNotFound
  case jobPostingNotFound
  case eventHasNoSchedule
  case calendarAccessDenied
  case calendarUnavailable
  case keywordEmpty
  case keywordTooLong

  var localizedStringResource: LocalizedStringResource {
    switch self {
    case .signInRequired: return "듀잇 앱에서 로그인한 뒤 다시 말씀해 주세요."
    case .accountChanged: return "그사이 듀잇 계정이 바뀌었어요. 다시 말씀해 주세요."
    case .notConfigured: return "듀잇 서버 정보를 찾지 못했어요. 앱을 최신 버전으로 업데이트해 주세요."
    case .offline: return "인터넷에 연결되어 있지 않아요. 연결을 확인한 뒤 다시 시도해 주세요."
    case .unavailable: return "듀잇 서버에 연결하지 못했어요. 잠시 뒤 다시 시도해 주세요."
    case .notFound: return "요청한 정보를 찾지 못했어요."
    case .server(let message): return "\(message)"
    case .eventNotFound: return "행사를 찾지 못했어요. 삭제되었거나 아직 공개되지 않은 행사일 수 있어요."
    case .jobPostingNotFound: return "채용공고를 찾지 못했어요. 마감되었거나 내려간 공고일 수 있어요."
    case .eventHasNoSchedule: return "행사 일시가 없어 캘린더에 추가할 수 없어요."
    case .calendarAccessDenied:
      return "캘린더 접근이 허용되어 있지 않아요. 설정 > 앱 > 듀잇 > 캘린더에서 ‘전체 접근’을 허용해 주세요."
    case .calendarUnavailable: return "일정을 저장할 캘린더를 찾지 못했어요. 기기 캘린더 설정을 확인해 주세요."
    case .keywordEmpty: return "알림 받을 키워드에 글자나 숫자를 넣어 주세요."
    case .keywordTooLong: return "키워드는 50자 이내로 말씀해 주세요."
    }
  }
}

// MARK: - Server

/// The app server, reached the way the Flutter app's ApiClient reaches it.
/// Siri can run while the Flutter engine is not, so this side signs in on its
/// own: the Firebase ID token buys a server token, kept in memory only.
@available(iOS 17.0, *)
actor DuitServer {
  static let shared = DuitServer()

  /// Whether a request carries the signed-in account.
  enum Access {
    /// Public data, sent without the account.
    case guest
    /// Public data with the account's bookmarks when someone is signed in.
    case optional
    /// The account's own data.
    case required
  }

  private let session: URLSession
  private var token: (uid: String, value: String)?
  private var signIn: (uid: String, task: Task<String, Error>)?

  init(session: URLSession? = nil) {
    if let session {
      self.session = session
      return
    }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 10
    configuration.timeoutIntervalForResource = 20
    configuration.httpAdditionalHeaders = ["User-Agent": DuitEnvironment.userAgent]
    self.session = URLSession(configuration: configuration)
  }

  /// The decoded JSON body of a request, or nil for an empty one.
  func json(
    _ method: String = "GET", _ path: String, query: [(String, String)] = [],
    body: Data? = nil, access: Access = .optional
  ) async throws -> Any? {
    let data = try await send(method, path, query: query, body: body, access: access)
    if data.isEmpty { return nil }
    guard let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    else { throw DuitSiriError.unavailable }
    return object
  }

  /// Forgets the server token, as the app does when the account changes.
  func signOut() {
    token = nil
    signIn = nil
  }

  private func send(
    _ method: String, _ path: String, query: [(String, String)], body: Data?, access: Access
  ) async throws -> Data {
    guard let base = DuitEnvironment.serverBase else { throw DuitSiriError.notConfigured }
    let generation = DuitAccount.generation
    let uid = access == .guest ? nil : await DuitAccount.currentUID()
    if access == .required, uid == nil { throw DuitSiriError.signInRequired }

    var bearer: String?
    if let uid { bearer = try await token(for: uid, refresh: false, access: access) }
    if uid != nil, generation != DuitAccount.generation { throw DuitSiriError.accountChanged }

    var (data, response) = try await load(
      makeRequest(method, base: base, path: path, query: query, body: body, bearer: bearer))
    if response.statusCode == 401, let uid, bearer != nil {
      // The server token expired: sign in again once, as the app does.
      token = nil
      bearer = try await token(for: uid, refresh: true, access: access)
      guard generation == DuitAccount.generation else { throw DuitSiriError.accountChanged }
      (data, response) = try await load(
        makeRequest(method, base: base, path: path, query: query, body: body, bearer: bearer))
    }
    // An answer for the account before is not this account's, as in the app.
    if uid != nil, DuitAccount.generation != generation { throw DuitSiriError.accountChanged }

    switch response.statusCode {
    case 200..<300:
      return data
    case 401 where access != .guest:
      throw DuitSiriError.signInRequired
    case 403 where access != .guest && Self.serverMessage(data) == nil:
      // Refused without a reason: the server does not take the account.
      throw DuitSiriError.signInRequired
    case 404:
      throw DuitSiriError.notFound
    default:
      if let message = Self.serverMessage(data) { throw DuitSiriError.server(message) }
      throw DuitSiriError.unavailable
    }
  }

  /// The account's server token, or nil when a guest's answer will do, as it
  /// does in the app when signing in fails.
  private func token(for uid: String, refresh: Bool, access: Access) async throws -> String? {
    do {
      return try await accessToken(for: uid, refresh: refresh)
    } catch is CancellationError {
      throw CancellationError()
    } catch where access == .optional {
      return nil
    }
  }

  private func accessToken(for uid: String, refresh: Bool) async throws -> String {
    if !refresh, let token, token.uid == uid { return token.value }
    if let signIn, signIn.uid == uid { return try await signIn.task.value }
    let task = Task { try await self.requestToken(for: uid) }
    signIn = (uid, task)
    defer { if signIn?.uid == uid { signIn = nil } }
    let value = try await task.value
    token = (uid, value)
    return value
  }

  /// `POST /v1/auth/social` with the raw Firebase ID token, as the app sends it.
  private func requestToken(for uid: String) async throws -> String {
    guard let base = DuitEnvironment.serverBase else { throw DuitSiriError.notConfigured }
    guard let user = await DuitAccount.currentUser(), user.uid == uid else {
      throw DuitSiriError.signInRequired
    }
    let idToken: String
    do {
      idToken = try await user.getIDToken()
    } catch {
      let code = (error as NSError).code
      // AuthErrorCode.networkError: the account is fine, the connection is not.
      throw code == 17020 ? DuitSiriError.offline : DuitSiriError.signInRequired
    }
    let (data, response) = try await load(
      makeRequest(
        "POST", base: base, path: "/v1/auth/social", query: [], body: Data(idToken.utf8),
        bearer: nil))
    guard (200..<300).contains(response.statusCode) else {
      throw [401, 403].contains(response.statusCode)
        ? DuitSiriError.signInRequired : DuitSiriError.unavailable
    }
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let accessToken = DuitJSON.string(object["accessToken"])
    else { throw DuitSiriError.unavailable }
    return accessToken
  }

  private func makeRequest(
    _ method: String, base: String, path: String, query: [(String, String)], body: Data?,
    bearer: String?
  ) throws -> URLRequest {
    var address = base + path
    if !query.isEmpty {
      address += "?" + query.map { "\(Self.encode($0.0))=\(Self.encode($0.1))" }.joined(separator: "&")
    }
    guard let url = URL(string: address) else { throw DuitSiriError.notConfigured }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if method != "GET" {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = body ?? Data()
    }
    if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }
    return request
  }

  private func load(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
    do {
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse else { throw DuitSiriError.unavailable }
      return (data, http)
    } catch let error as URLError {
      switch error.code {
      case .cancelled: throw CancellationError()
      case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
        .internationalRoamingOff:
        throw DuitSiriError.offline
      default: throw DuitSiriError.unavailable
      }
    }
  }

  /// Unreserved characters stay; everything else, `+` included, is escaped.
  private static let queryCharacters = CharacterSet(
    charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

  static func encode(_ value: String) -> String {
    value.addingPercentEncoding(withAllowedCharacters: queryCharacters) ?? value
  }

  private static func serverMessage(_ data: Data) -> String? {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      return nil
    }
    return DuitJSON.string(object["message"])
  }
}

// MARK: - Endpoints

@available(iOS 17.0, *)
extension DuitServer {
  struct EventQuery {
    var keyword: String?
    var types: [String] = []
    var from: Date?
    var to: Date?
    var recruitingOnly = false
    var bookmarked = false
    /// The server's sort field: START_DATE, RECRUITMENT_DEADLINE, CREATED_AT or VIEW_COUNT.
    var field = "START_DATE"
    var size = 10
  }

  /// `GET /v2/events`: approved events that have not finished, unless
  /// [recruitingOnly] narrows them to those taking applications.
  func events(_ query: EventQuery) async throws -> [DuitEvent] {
    var items: [(String, String)] = [
      ("bookmarked", query.bookmarked ? "true" : "false"),
      ("size", String(query.size)),
      ("field", query.field),
      query.recruitingOnly ? ("status", "RECRUITING") : ("statusGroup", "ACTIVE"),
    ]
    items += query.types.map { ("types", $0) }
    if let keyword = query.keyword?.trimmingCharacters(in: .whitespacesAndNewlines),
      !keyword.isEmpty
    {
      items.append(("searchKeyword", keyword))
    }
    if let from = query.from { items.append(("eventDateFrom", DuitFormat.isoDate(from))) }
    if let to = query.to { items.append(("eventDateTo", DuitFormat.isoDate(to))) }
    let body = try await json(
      "GET", "/v2/events", query: items, access: query.bookmarked ? .required : .optional)
    if query.bookmarked {
      guard let page = DuitJSON.bookmarkPage(body, decode: DuitEvent.init(json:))
      else { throw DuitSiriError.unavailable }
      return page
    }
    return DuitJSON.list(body).compactMap(DuitEvent.init(json:))
  }

  /// `GET /v2/events/{id}`, or nil for an event that is gone or not approved.
  /// Ask with [access] `.required` when its bookmark must be the account's.
  func event(id: Int, access: Access = .optional) async throws -> DuitEvent? {
    do {
      let body = try await json("GET", "/v2/events/\(id)", access: access)
      guard let event = DuitEvent(json: body), event.id == id,
        access != .required || DuitJSON.bookmarkState(body, for: id) != nil
      else { throw DuitSiriError.unavailable }
      return event.status == "PENDING" ? nil : event
    } catch DuitSiriError.notFound {
      return nil
    }
  }

  /// `POST /v1/bookmarks/{id}` toggles; the answer is the state it left.
  func toggleEventBookmark(id: Int, account: Int) async throws -> Bool {
    guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
    let body = try await json("POST", "/v1/bookmarks/\(id)", access: .required)
    guard let state = DuitJSON.bookmarkState(body, for: id, toggleKey: "eventId") else {
      throw DuitSiriError.unavailable
    }
    return state
  }

  struct JobQuery {
    var keyword: String?
    var regions: [String] = []
    var employmentTypes: [String] = []
    var bookmarked = false
    /// CREATED_AT, EXPIRES_AT or SALARY.
    var field = "CREATED_AT"
    var size = 10
  }

  func jobPostings(_ query: JobQuery) async throws -> [DuitJobPosting] {
    var items: [(String, String)] = [
      ("bookmarked", query.bookmarked ? "true" : "false"),
      ("size", String(query.size)),
      ("field", query.field),
    ]
    items += query.regions.map { ("workRegions", $0) }
    items += query.employmentTypes.map { ("employmentTypes", $0) }
    if let keyword = query.keyword?.trimmingCharacters(in: .whitespacesAndNewlines),
      !keyword.isEmpty
    {
      items.append(("searchKeyword", keyword))
    }
    let body = try await json(
      "GET", "/v1/job-postings", query: items, access: query.bookmarked ? .required : .optional)
    if query.bookmarked {
      guard let page = DuitJSON.bookmarkPage(body, decode: DuitJobPosting.init(json:))
      else { throw DuitSiriError.unavailable }
      return page
    }
    return DuitJSON.list(body).compactMap(DuitJobPosting.init(json:))
  }

  func jobPosting(id: Int, access: Access = .optional) async throws -> DuitJobPosting? {
    do {
      let body = try await json("GET", "/v1/job-postings/\(id)", access: access)
      guard let posting = DuitJobPosting(json: body), posting.id == id,
        access != .required || DuitJSON.bookmarkState(body, for: id) != nil
      else { throw DuitSiriError.unavailable }
      return posting
    } catch DuitSiriError.notFound {
      return nil
    }
  }

  func toggleJobBookmark(id: Int, account: Int) async throws -> Bool {
    guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
    let body = try await json("POST", "/v1/job-bookmarks/\(id)", access: .required)
    guard let state = DuitJSON.bookmarkState(body, for: id, toggleKey: "jobPostingId") else {
      throw DuitSiriError.unavailable
    }
    return state
  }

  /// The newest alarms first, as the app's alarm list loads them. Reading
  /// them here does not mark them read.
  func alarms(size: Int) async throws -> [DuitAlarm] {
    let body = try await json(
      "GET", "/v2/alarms",
      query: [
        ("page", "0"), ("size", String(size)), ("sortDirection", "DESC"), ("field", "ID"),
        // Alarms about volunteer programs come only to those that ask.
        ("includeVolunteer", "true"),
      ],
      access: .required)
    return DuitJSON.list(body).compactMap(DuitAlarm.init(json:))
  }

  func subscriptions() async throws -> [DuitSubscription] {
    let body = try await json("GET", "/v1/subscriptions", access: .required)
    return ((body as? [Any]) ?? []).compactMap(DuitSubscription.init(json:))
  }

  /// `POST /v1/subscriptions` for a keyword alarm, as the alarm settings save one.
  func createKeywordSubscription(type: String, keyword: String) async throws {
    let payload = try JSONSerialization.data(withJSONObject: ["type": type, "keyword": keyword])
    _ = try await json("POST", "/v1/subscriptions", body: payload, access: .required)
  }
}
