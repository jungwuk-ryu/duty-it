import AppIntents
import Foundation

// MARK: - Open

/// Opens an event's page in the app, as an app link would.
@available(iOS 17.0, *)
struct OpenEventIntent: OpenIntent {
  static let title: LocalizedStringResource = "행사 열기"
  static let description: IntentDescription? = IntentDescription(
    "듀잇 앱에서 행사의 상세 화면을 엽니다.",
    categoryName: "행사",
    searchKeywords: ["행사", "학술대회", "세미나", "보수교육", "상세"])

  @Parameter(title: "행사", requestValueDialog: "어떤 행사를 열까요?")
  var target: EventEntity

  init() {}

  init(target: EventEntity) {
    self.target = target
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    DuitSiriBridge.shared.open(.event(target.id))
    return .result()
  }
}

// MARK: - Find

/// Finds events that have not finished, as the event list filters them.
@available(iOS 17.0, *)
struct SearchEventsIntent: AppIntent {
  static let title: LocalizedStringResource = "행사 찾기"
  static let description: IntentDescription? = IntentDescription(
    "듀잇에 올라온 간호 행사(학술대회, 세미나, 보수교육, 공모전 등) 가운데 끝나지 않은 행사를 키워드, 유형, 날짜로 찾습니다.",
    categoryName: "행사",
    searchKeywords: ["행사", "학술대회", "세미나", "보수교육", "공모전", "검색"],
    resultValueName: "행사")

  @Parameter(title: "키워드", description: "행사명이나 주최 기관에 들어간 말")
  var keyword: String?

  @Parameter(title: "유형")
  var category: EventCategory?

  @Parameter(title: "시작 날짜", description: "이날부터 열리는 행사를 찾습니다.", kind: .date)
  var from: Date?

  @Parameter(title: "끝 날짜", description: "이날까지 열리는 행사를 찾습니다.", kind: .date)
  var to: Date?

  @Parameter(title: "모집 중인 행사만", default: false)
  var recruitingOnly: Bool

  @Parameter(title: "정렬", default: .startSoon)
  var sort: EventSort

  @Parameter(title: "최대 개수", default: 5, inclusiveRange: (1, 20))
  var limit: Int

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$category) 행사를 \(\.$keyword)(으)로 찾기") {
      \.$from
      \.$to
      \.$recruitingOnly
      \.$sort
      \.$limit
    }
  }

  // From iOS 26 the list has buttons; older systems show it as a picture.
  func perform() async throws -> some IntentResult & ReturnsValue<[EventEntity]> & ProvidesDialog {
    var query = DuitServer.EventQuery()
    query.keyword = keyword
    query.types = category.map { [$0.rawValue] } ?? []
    query.from = from
    query.to = to
    query.recruitingOnly = recruitingOnly
    query.field = sort.field
    query.size = limit
    let events = await DuitEntityStore.shared.remember(try await DuitServer.shared.events(query))

    let now = Date()
    // "기타 행사" says nothing, so only a named type is spoken.
    let kind =
      category.flatMap {
        $0 == .etc ? nil : "\($0.type.label.replacingOccurrences(of: "/", with: "·")) "
      } ?? ""
    let found =
      events.isEmpty
      ? "조건에 맞는 \(kind)행사를 찾지 못했어요." : "\(kind)행사 \(events.count)개를 찾았어요."
    let spoken = DuitSpeech.list(events) { "\(quoted($0.title)), \($0.statusText(now: now))" }
    let value = events.map(EventEntity.init)
    let dialog = IntentDialog(full: "\(DuitSpeech.join(found, spoken))", supporting: "\(found)")
    let emptyText = "조건에 맞는 행사가 없어요."
    if #available(iOS 26.0, *) {
      return .result(
        value: value, dialog: dialog,
        snippetIntent: EventListSnippetIntent(events: value, emptyText: emptyText))
    }
    return .result(
      value: value, dialog: dialog,
      view: DuitListSnippet(events: events, emptyText: emptyText, now: now))
  }
}

/// Events whose applications close soonest.
@available(iOS 17.0, *)
struct ClosingSoonEventsIntent: AppIntent {
  static let title: LocalizedStringResource = "모집 마감 임박 행사"
  static let description: IntentDescription? = IntentDescription(
    "지금 신청할 수 있는 행사를 모집 마감이 가까운 순서로 알려 줍니다.",
    categoryName: "행사",
    searchKeywords: ["마감", "마감 임박", "모집", "신청", "행사"],
    resultValueName: "행사")

  @Parameter(title: "유형")
  var category: EventCategory?

  @Parameter(title: "최대 개수", default: 5, inclusiveRange: (1, 20))
  var limit: Int

  static var parameterSummary: some ParameterSummary {
    Summary("모집 마감이 가까운 \(\.$category) 행사") {
      \.$limit
    }
  }

  // From iOS 26 the list has buttons; older systems show it as a picture.
  func perform() async throws -> some IntentResult & ReturnsValue<[EventEntity]> & ProvidesDialog {
    var query = DuitServer.EventQuery()
    query.types = category.map { [$0.rawValue] } ?? []
    query.recruitingOnly = true
    query.field = EventSort.closingSoon.field
    query.size = limit
    let events = await DuitEntityStore.shared.remember(try await DuitServer.shared.events(query))

    let now = Date()
    let found =
      events.isEmpty
      ? "지금 모집 중인 행사가 없어요."
      : "모집 마감이 가까운 행사 \(events.count)개예요."
    let spoken = DuitSpeech.list(events) { "\(quoted($0.title)), \($0.statusText(now: now))" }
    let value = events.map(EventEntity.init)
    let dialog = IntentDialog(full: "\(DuitSpeech.join(found, spoken))", supporting: "\(found)")
    let emptyText = "지금 모집 중인 행사가 없어요."
    if #available(iOS 26.0, *) {
      return .result(
        value: value, dialog: dialog,
        snippetIntent: EventListSnippetIntent(events: value, emptyText: emptyText))
    }
    return .result(
      value: value, dialog: dialog,
      view: DuitListSnippet(events: events, emptyText: emptyText, now: now))
  }
}

/// The account's bookmarked events that have not finished, soonest first.
@available(iOS 17.0, *)
struct UpcomingBookmarkedEventsIntent: AppIntent {
  static let title: LocalizedStringResource = "다가오는 북마크 행사"
  static let description: IntentDescription? = IntentDescription(
    "북마크한 행사 가운데 끝나지 않은 행사를 날짜순으로 알려 줍니다.",
    categoryName: "북마크",
    searchKeywords: ["내 일정", "북마크", "저장한 행사", "다가오는 행사", "일정"],
    resultValueName: "행사")
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "최대 개수", default: 5, inclusiveRange: (1, 20))
  var limit: Int

  static var parameterSummary: some ParameterSummary {
    Summary("다가오는 북마크 행사") {
      \.$limit
    }
  }

  // From iOS 26 the list has buttons; older systems show it as a picture.
  func perform() async throws -> some IntentResult & ReturnsValue<[EventEntity]> & ProvidesDialog {
    var query = DuitServer.EventQuery()
    query.bookmarked = true
    query.field = EventSort.startSoon.field
    query.size = limit
    let events = await DuitEntityStore.shared.remember(try await DuitServer.shared.events(query))

    let now = Date()
    let found =
      events.isEmpty
      ? "다가오는 북마크 행사가 없어요."
      : "다가오는 북마크 행사 \(events.count)개예요."
    let spoken = DuitSpeech.list(events) {
      "\(quoted($0.title)), \($0.periodText(now: now) ?? $0.statusText(now: now))"
    }
    let value = events.map(EventEntity.init)
    let dialog = IntentDialog(full: "\(DuitSpeech.join(found, spoken))", supporting: "\(found)")
    let emptyText = "다가오는 북마크 행사가 없어요."
    if #available(iOS 26.0, *) {
      return .result(
        value: value, dialog: dialog,
        snippetIntent: EventListSnippetIntent(events: value, emptyText: emptyText))
    }
    return .result(
      value: value, dialog: dialog,
      view: DuitListSnippet(events: events, emptyText: emptyText, now: now))
  }
}

/// What people ask about an event: when, who, and until when to apply.
@available(iOS 17.0, *)
struct EventDetailsIntent: AppIntent {
  static let title: LocalizedStringResource = "행사 정보 확인"
  static let description: IntentDescription? = IntentDescription(
    "행사의 일시, 모집 기간, 주최 기관을 알려 줍니다.",
    categoryName: "행사",
    searchKeywords: ["행사 정보", "언제", "일시", "모집 기간", "주최"],
    resultValueName: "행사")

  @Parameter(title: "행사", requestValueDialog: "어떤 행사를 알려 드릴까요?")
  var event: EventEntity

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$event) 정보 확인")
  }

  func perform() async throws -> some IntentResult & ReturnsValue<EventEntity> & ProvidesDialog {
    guard let record = try await DuitEntityStore.shared.events(ids: [event.id]).first else {
      throw DuitSiriError.eventNotFound
    }
    let now = Date()
    var facts: [String] = []
    if let period = record.periodText(now: now) { facts.append("일시는 \(period)") }
    if let end = record.recruitmentEndAt {
      facts.append("모집 마감은 \(DuitFormat.dayAndTime(end, now: now))")
    }
    if !record.hostName.isEmpty { facts.append("주최는 \(record.hostName)") }
    let answer =
      facts.isEmpty
      ? "행사는 \(record.statusText(now: now))" : "행사의 \(facts.joined(separator: ", "))"
    let spoken = "\(quoted(record.title)) \(answer)\(KoreanParticle.copula(answer))."
    let value = EventEntity(record)
    let dialog = IntentDialog(full: "\(spoken)", supporting: "\(record.statusText(now: now))")
    if #available(iOS 26.0, *) {
      return .result(
        value: value, dialog: dialog, snippetIntent: EventCardSnippetIntent(event: value))
    }
    return .result(value: value, dialog: dialog, view: DuitCardSnippet(event: record, now: now))
  }
}

// MARK: - Change

/// Bookmarks an event, or takes the bookmark off, for the signed-in account.
@available(iOS 17.0, *)
struct BookmarkEventIntent: AppIntent {
  static let title: LocalizedStringResource = "행사 북마크"
  static let description: IntentDescription? = IntentDescription(
    "행사를 북마크하거나 북마크를 해제합니다. 북마크한 행사는 일정과 알림으로 챙길 수 있어요.",
    categoryName: "북마크",
    searchKeywords: ["북마크", "저장", "관심 행사", "찜"])
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "행사", requestValueDialog: "어떤 행사를 북마크할까요?")
  var event: EventEntity

  @Parameter(
    title: "북마크", default: true,
    displayName: Bool.IntentDisplayName(true: "추가", false: "해제"))
  var isBookmarked: Bool

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$event) 북마크 \(\.$isBookmarked)")
  }

  init() {}

  init(event: EventEntity, isBookmarked: Bool) {
    self.event = event
    self.isBookmarked = isBookmarked
  }

  func perform() async throws -> some IntentResult & ReturnsValue<EventEntity> & ProvidesDialog {
    let (record, changed) = try await DuitBookmarks.setEvent(id: event.id, to: isBookmarked)
    let title = quoted(record.title)
    let dialog: IntentDialog =
      switch (changed, record.isBookmarked) {
      case (false, true): "\(title) 행사는 이미 북마크되어 있어요."
      case (false, false): "\(title) 행사는 북마크되어 있지 않아요."
      case (true, true): "\(title) 행사를 북마크했어요."
      case (true, false): "\(title) 행사의 북마크를 해제했어요."
      }
    let value = EventEntity(record)
    // From iOS 26 the card can take the bookmark back off.
    if #available(iOS 26.0, *) {
      return .result(
        value: value, dialog: dialog, snippetIntent: EventCardSnippetIntent(event: value))
    }
    return .result(value: value, dialog: dialog)
  }
}

/// Puts an event in the device calendar, as the event page's menu does.
@available(iOS 17.0, *)
struct AddEventToCalendarIntent: AppIntent, ForegroundContinuableIntent {
  static let title: LocalizedStringResource = "행사를 캘린더에 추가"
  static let description: IntentDescription? = IntentDescription(
    "행사 일정을 기기 캘린더에 추가합니다. 이미 추가한 행사는 다시 추가하지 않아요.",
    categoryName: "캘린더",
    searchKeywords: ["캘린더", "일정 추가", "달력", "일정 등록"])
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @available(iOS 26.0, *)
  static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

  @Parameter(title: "행사", requestValueDialog: "어떤 행사를 캘린더에 추가할까요?")
  var event: EventEntity

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$event) 캘린더에 추가")
  }

  init() {}

  init(event: EventEntity) {
    self.event = event
  }

  func perform() async throws -> some IntentResult & ProvidesDialog {
    guard let record = try await DuitEntityStore.shared.events(ids: [event.id]).first else {
      throw DuitSiriError.eventNotFound
    }
    guard record.startAt != nil else { throw DuitSiriError.eventHasNoSchedule }
    try await ensureCalendarAccess()

    let saved = try DuitCalendar.add(record)
    let title = quoted(record.title)
    if !saved.alreadyAdded {
      await DuitSiriBridge.shared.calendarRegistrationsChanged()
    }
    let when = record.periodText().map { " (\($0))" } ?? ""
    let dialog: IntentDialog =
      saved.alreadyAdded
      ? "\(title) 행사는 이미 \(saved.calendarTitle) 캘린더에 있어요."
      : "\(title) 행사를 \(saved.calendarTitle) 캘린더에 추가했어요.\(when)"
    let status = saved.alreadyAdded ? "이미 추가됨" : "캘린더에 추가함"
    if #available(iOS 26.0, *) {
      return .result(
        dialog: dialog,
        snippetIntent: EventCardSnippetIntent(event: EventEntity(record), status: status))
    }
    return .result(dialog: dialog, view: DuitCardSnippet(event: record, status: status))
  }

  /// Asks for full calendar access, which the app's calendar needs too. The
  /// question only shows in the app, so Siri hands over to it first.
  private func ensureCalendarAccess() async throws {
    switch DuitCalendar.access {
    case .granted:
      return
    case .denied:
      throw DuitSiriError.calendarAccessDenied
    case .askable:
      let dialog: IntentDialog = "캘린더 접근을 허용하려면 듀잇을 열어야 해요."
      let granted: Bool
      if #available(iOS 26.0, *) {
        try await continueInForeground(dialog, alwaysConfirm: false)
        granted = try await DuitCalendar.requestFullAccess()
      } else {
        granted = try await requestToContinueInForeground(dialog) {
          try await DuitCalendar.requestFullAccess()
        }
      }
      guard granted else { throw DuitSiriError.calendarAccessDenied }
    }
  }
}
