import AppIntents
import Foundation
import UserNotifications

// MARK: - Speech

/// How Siri reads lists aloud when there is no screen to show them on.
enum DuitSpeech {
  static let spokenItems = 3

  /// The first few items, numbered: `첫 번째, …. 두 번째, ….`
  static func list<Item>(_ items: [Item], line: (Item) -> String) -> String {
    let ordinals = ["첫 번째", "두 번째", "세 번째", "네 번째", "다섯 번째"]
    return items.prefix(min(spokenItems, ordinals.count)).enumerated()
      .map { index, item in "\(ordinals[index]), \(line(item))." }
      .joined(separator: " ")
  }

  static func join(_ parts: String...) -> String {
    parts.filter { !$0.isEmpty }.joined(separator: " ")
  }
}

// MARK: - App

/// Opens one of the app's screens.
@available(iOS 17.0, *)
struct OpenSectionIntent: AppIntent {
  static let title: LocalizedStringResource = "듀잇 화면 열기"
  static let description: IntentDescription? = IntentDescription(
    "듀잇 앱의 행사, 채용, 북마크, 캘린더, 알림, 설정 화면을 엽니다.",
    categoryName: "앱",
    searchKeywords: ["열기", "화면", "북마크", "캘린더", "알림", "설정"])
  static let openAppWhenRun = true

  @Parameter(title: "화면", requestValueDialog: "어떤 화면을 열까요?")
  var section: AppSection

  static var parameterSummary: some ParameterSummary {
    Summary("듀잇 \(\.$section) 화면 열기")
  }

  init() {}

  init(section: AppSection) {
    self.section = section
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    DuitSiriBridge.shared.open(.section(section.rawValue))
    return .result()
  }
}

/// Shows the app's own search results, as typing in its search bar does:
/// on the job tab when that is open, else on the event tab.
@available(iOS 17.2, *)
struct SearchInAppIntent: ShowInAppSearchResultsIntent {
  static let title: LocalizedStringResource = "듀잇에서 검색"
  static let description: IntentDescription? = IntentDescription(
    "듀잇 앱을 열고 행사나 채용공고를 검색합니다. 채용 탭을 보고 있으면 채용공고를, 아니면 행사를 검색해요.",
    categoryName: "앱",
    searchKeywords: ["검색", "찾기", "행사", "채용공고"])
  static let searchScopes: [StringSearchScope] = [.general]

  @Parameter(title: "검색어", requestValueDialog: "무엇을 검색할까요?")
  var criteria: StringSearchCriteria

  static var parameterSummary: some ParameterSummary {
    Summary("듀잇에서 \(\.$criteria) 검색")
  }

  init() {}

  @MainActor
  func perform() async throws -> some IntentResult {
    DuitSiriBridge.shared.open(.search(nil, criteria.term))
    return .result()
  }
}

// MARK: - Alarms

/// Reads out the alarms the account has not read, without marking them read.
@available(iOS 17.0, *)
struct RecentNotificationsIntent: AppIntent {
  static let title: LocalizedStringResource = "새 알림 확인"
  static let description: IntentDescription? = IntentDescription(
    "듀잇에서 받은 알림 가운데 읽지 않은 알림을 알려 줍니다. 알림을 읽음으로 바꾸지는 않아요.",
    categoryName: "알림",
    searchKeywords: ["알림", "새 소식", "읽지 않은 알림", "모집 마감 알림"],
    resultValueName: "읽지 않은 알림 수")
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "최대 개수", default: 5, inclusiveRange: (1, 20))
  var limit: Int

  static var parameterSummary: some ParameterSummary {
    Summary("읽지 않은 알림 확인") {
      \.$limit
    }
  }

  func perform() async throws
    -> some IntentResult & ReturnsValue<Int> & ProvidesDialog & ShowsSnippetView
  {
    let pageSize = 30
    let alarms = try await DuitServer.shared.alarms(size: pageSize)
    let unread = alarms.filter { !$0.isRead }
    let now = Date()

    // A full page may be all there is, or only the first of many.
    let count = unread.count >= pageSize ? "\(pageSize)개 이상" : "\(unread.count)개"
    let found = unread.isEmpty ? "읽지 않은 알림이 없어요." : "읽지 않은 알림이 \(count) 있어요."
    let spoken = DuitSpeech.list(unread) { "\($0.kindLabel), \(quoted($0.title))" }
    // With nothing unread, the latest alarms are still worth a look.
    let shown = Array((unread.isEmpty ? alarms : unread).prefix(limit))
    return .result(
      value: unread.count,
      dialog: IntentDialog(full: "\(DuitSpeech.join(found, spoken))", supporting: "\(found)"),
      view: DuitListSnippet(alarms: shown, emptyText: "받은 알림이 없어요.", now: now))
  }
}

/// Adds a keyword alarm, as the alarm condition settings do.
@available(iOS 17.0, *)
struct AddKeywordAlertIntent: AppIntent {
  static let title: LocalizedStringResource = "키워드 알림 추가"
  static let description: IntentDescription? = IntentDescription(
    "키워드가 들어간 새 행사나 채용공고가 올라오면 알림을 받도록 맞춤 알림 조건을 추가합니다.",
    categoryName: "알림",
    searchKeywords: ["키워드 알림", "맞춤 알림", "알림 조건", "구독"])
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "키워드", requestValueDialog: "어떤 키워드로 알림을 받을까요?")
  var keyword: String

  @Parameter(title: "대상", default: .events)
  var target: ContentKind

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$target)에 \(\.$keyword) 키워드 알림 추가")
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let clean = DuitKeyword.clean(keyword)
    guard !DuitKeyword.words(clean).isEmpty else { throw DuitSiriError.keywordEmpty }
    guard clean.count <= DuitKeyword.maxLength else { throw DuitSiriError.keywordTooLong }

    let type = target == .events ? "EVENT_KEYWORD" : "JOB_KEYWORD"
    let what = target == .events ? "행사" : "채용공고"
    let identity = DuitKeyword.identity(clean)
    let server = DuitServer.shared
    // Spacing, case and punctuation make no new condition, as in the app.
    let existing = try await server.subscriptions().first {
      $0.type == type && $0.keyword.map(DuitKeyword.identity) == identity
    }
    if let existing {
      let saved = existing.keyword ?? clean
      return .result(dialog: "이미 \(quoted(saved)) 키워드로 새 \(what) 알림을 받고 있어요.")
    }
    try await server.createKeywordSubscription(type: type, keyword: clean)

    let settings = await UNUserNotificationCenter.current().notificationSettings()
    let pushes: [UNAuthorizationStatus] = [.authorized, .provisional, .ephemeral]
    let note =
      pushes.contains(settings.authorizationStatus)
      ? "" : " 푸시 알림을 받으려면 기기 알림 설정을 확인해 주세요."
    return .result(
      dialog: "\(quoted(clean)) 키워드가 들어간 새 \(what)\(KoreanParticle.subject(what)) 올라오면 알려 드릴게요.\(note)")
  }
}
