import AppIntents
import CoreSpotlight
import CoreTransferable
import Foundation

// MARK: - Event

/// An event on Duit, as Siri, Shortcuts and Spotlight know it.
@available(iOS 17.0, *)
struct EventEntity: AppEntity {
  static let typeDisplayRepresentation = TypeDisplayRepresentation(
    name: "행사", synonyms: ["간호 행사", "학술대회", "세미나", "교육"])
  static let defaultQuery = EventEntityQuery()

  let id: Int

  @Property(title: "행사명")
  var title: String

  @Property(title: "행사 유형")
  var category: EventCategory

  @Property(title: "주최")
  var host: String

  @Property(title: "행사 시작")
  var startDate: Date?

  @Property(title: "행사 종료")
  var endDate: Date?

  @Property(title: "모집 시작")
  var recruitmentStartDate: Date?

  @Property(title: "모집 마감")
  var recruitmentEndDate: Date?

  @Property(title: "북마크함")
  var isBookmarked: Bool

  @Property(title: "링크")
  var link: URL

  let record: DuitEvent

  init(_ record: DuitEvent) {
    id = record.id
    self.record = record
    title = record.title
    category = EventCategory(record.type)
    host = record.hostName
    startDate = record.startAt
    endDate = record.endAt
    recruitmentStartDate = record.recruitmentStartAt
    recruitmentEndDate = record.recruitmentEndAt
    isBookmarked = record.isBookmarked
    link = record.shareURL
  }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(
      title: "\(record.title)",
      subtitle: "\(record.summaryLine())",
      image: record.thumbnail.map { DisplayRepresentation.Image(url: $0) }
        ?? DisplayRepresentation.Image(systemName: record.type.symbol))
  }

  /// The event in a line to share, with its link.
  var shareText: String {
    var lines = [record.title]
    if let period = record.periodText() { lines.append("일시: \(period)") }
    if !record.hostName.isEmpty { lines.append("주최: \(record.hostName)") }
    lines.append(record.shareURL.absoluteString)
    return lines.joined(separator: "\n")
  }
}

@available(iOS 17.0, *)
extension EventEntity: Transferable {
  static var transferRepresentation: some TransferRepresentation {
    ProxyRepresentation(exporting: \.link)
    ProxyRepresentation(exporting: \.shareText)
  }
}

/// Spotlight keeps the bookmarked events, which is also how Siri knows them
/// when asked about them by name.
@available(iOS 18.0, *)
extension EventEntity: IndexedEntity {
  var attributeSet: CSSearchableItemAttributeSet {
    let attributes = defaultAttributeSet
    attributes.title = record.title
    attributes.displayName = record.title
    // Spotlight keeps this for days: no 오늘 or 내일 in it.
    attributes.contentDescription = record.lastingLine()
    attributes.keywords = [record.typeLabel, record.hostName, "행사", "듀잇"].filter { !$0.isEmpty }
    attributes.startDate = record.startAt ?? record.recruitmentStartAt
    attributes.endDate = record.finishesAt
    attributes.dueDate = record.recruitmentEndAt
    attributes.organizations = record.hostName.isEmpty ? nil : [record.hostName]
    return attributes
  }
}

// The iOS 27 SDK comes with Swift 6.4. An older Xcode builds the app
// without what only iOS 27 offers.
#if compiler(>=6.4)
  /// An event is no one's own content to share or publish: bookmarking or
  /// saving it touches no one else, so Siri need not warn that it does.
  @available(iOS 27.0, *)
  extension EventEntity: OwnershipProvidingEntity {
    var ownership: EntityOwnership { [] }
  }
#endif

@available(iOS 17.0, *)
struct EventEntityQuery: EntityStringQuery {
  init() {}

  func entities(for identifiers: [Int]) async throws -> [EventEntity] {
    try await DuitEntityStore.shared.events(ids: identifiers).map(EventEntity.init)
  }

  func entities(matching string: String) async throws -> [EventEntity] {
    let keyword = string.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !keyword.isEmpty else { return try await suggestedEntities() }
    let events = try await DuitServer.shared.events(.init(keyword: keyword, size: 10))
    return await DuitEntityStore.shared.remember(events).map(EventEntity.init)
  }

  /// Events closing soon. Never the account's bookmarks: Siri can offer
  /// these on a locked phone.
  func suggestedEntities() async throws -> [EventEntity] {
    let closing = try await DuitServer.shared.events(
      .init(recruitingOnly: true, field: "RECRUITMENT_DEADLINE", size: 10))
    return await DuitEntityStore.shared.remember(closing).map(EventEntity.init)
  }
}

#if compiler(>=6.4)
  @available(iOS 27.0, *)
  extension EventEntityQuery: IndexedEntityQuery {
    // The bookmark lists bring back every indexed event in two requests.
    func reindexEntities(for identifiers: [Int], indexDescription: CSSearchableIndexDescription)
      async throws
    {
      await DuitSpotlight.shared.reindex()
    }

    func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws {
      await DuitSpotlight.shared.reindex()
    }
  }
#endif

// MARK: - Job posting

/// A nursing job posting on Duit.
@available(iOS 17.0, *)
struct JobPostingEntity: AppEntity {
  static let typeDisplayRepresentation = TypeDisplayRepresentation(
    name: "채용공고", synonyms: ["채용", "구인 공고", "간호사 채용"])
  static let defaultQuery = JobPostingEntityQuery()

  let id: Int

  @Property(title: "공고명")
  var title: String

  @Property(title: "기관")
  var company: String

  @Property(title: "근무지")
  var location: String

  @Property(title: "고용 형태")
  var employment: String?

  @Property(title: "경력")
  var career: String?

  @Property(title: "급여")
  var salary: String?

  @Property(title: "마감일")
  var deadline: Date?

  @Property(title: "마감")
  var deadlineText: String

  @Property(title: "등록일")
  var postedDate: Date?

  @Property(title: "북마크함")
  var isBookmarked: Bool

  @Property(title: "공고 원문")
  var link: URL?

  let record: DuitJobPosting

  init(_ record: DuitJobPosting) {
    id = record.id
    self.record = record
    title = record.title
    company = record.companyName
    location = record.location
    employment = record.employment
    career = record.career
    salary = record.salary
    deadline = record.deadlineDate()
    deadlineText = record.deadlineText()
    postedDate = record.postedAt
    isBookmarked = record.isBookmarked
    link = record.postingURL
  }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(
      title: "\(record.title)",
      subtitle: "\(record.summaryLine())",
      image: DisplayRepresentation.Image(systemName: "briefcase"))
  }

  var shareText: String {
    var lines = [record.title]
    if !record.companyName.isEmpty { lines.append("기관: \(record.companyName)") }
    if !record.location.isEmpty { lines.append("근무지: \(record.location)") }
    lines.append("마감: \(record.deadlineText())")
    if let link = record.postingURL { lines.append(link.absoluteString) }
    return lines.joined(separator: "\n")
  }
}

@available(iOS 17.0, *)
extension JobPostingEntity: Transferable {
  static var transferRepresentation: some TransferRepresentation {
    ProxyRepresentation(exporting: \.shareText)
  }
}

@available(iOS 18.0, *)
extension JobPostingEntity: IndexedEntity {
  var attributeSet: CSSearchableItemAttributeSet {
    let attributes = defaultAttributeSet
    attributes.title = record.title
    attributes.displayName = record.title
    // Spotlight keeps this for days: no 오늘 or 내일 in it.
    attributes.contentDescription = record.lastingLine()
    attributes.keywords =
      [record.companyName, record.location, record.employment ?? "", "채용", "듀잇"]
      .filter { !$0.isEmpty }
    attributes.dueDate = record.deadlineDate()
    attributes.organizations = record.companyName.isEmpty ? nil : [record.companyName]
    return attributes
  }
}

#if compiler(>=6.4)
  /// Nor is a posting, as with events.
  @available(iOS 27.0, *)
  extension JobPostingEntity: OwnershipProvidingEntity {
    var ownership: EntityOwnership { [] }
  }
#endif

@available(iOS 17.0, *)
struct JobPostingEntityQuery: EntityStringQuery {
  init() {}

  func entities(for identifiers: [Int]) async throws -> [JobPostingEntity] {
    try await DuitEntityStore.shared.jobPostings(ids: identifiers).map(JobPostingEntity.init)
  }

  func entities(matching string: String) async throws -> [JobPostingEntity] {
    let keyword = string.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !keyword.isEmpty else { return try await suggestedEntities() }
    let postings = try await DuitServer.shared.jobPostings(.init(keyword: keyword, size: 10))
    return await DuitEntityStore.shared.remember(postings).map(JobPostingEntity.init)
  }

  /// The newest postings. Never the account's bookmarks: Siri can offer
  /// these on a locked phone.
  func suggestedEntities() async throws -> [JobPostingEntity] {
    let latest = try await DuitServer.shared.jobPostings(.init(size: 10))
    return await DuitEntityStore.shared.remember(latest).map(JobPostingEntity.init)
  }
}

#if compiler(>=6.4)
  @available(iOS 27.0, *)
  extension JobPostingEntityQuery: IndexedEntityQuery {
    func reindexEntities(for identifiers: [Int], indexDescription: CSSearchableIndexDescription)
      async throws
    {
      await DuitSpotlight.shared.reindex()
    }

    func reindexAllEntities(indexDescription: CSSearchableIndexDescription) async throws {
      await DuitSpotlight.shared.reindex()
    }
  }
#endif

// MARK: - Store

/// What Siri recently read from the server, so that a follow-up such as
/// "bookmark the first one" does not load it again. It belongs to the
/// account that read it: bookmarks differ between accounts.
@available(iOS 17.0, *)
actor DuitEntityStore {
  static let shared = DuitEntityStore()

  private let lifetime: TimeInterval = 5 * 60
  /// The `DuitAccount.generation` the records belong to.
  private var generation: Int?
  private var events: [Int: (record: DuitEvent, savedAt: Date)] = [:]
  private var jobPostings: [Int: (record: DuitJobPosting, savedAt: Date)] = [:]

  @discardableResult
  func remember(_ records: [DuitEvent]) -> [DuitEvent] {
    claim()
    let now = Date()
    for record in records { events[record.id] = (record, now) }
    return records
  }

  @discardableResult
  func remember(_ records: [DuitJobPosting]) -> [DuitJobPosting] {
    claim()
    let now = Date()
    for record in records { jobPostings[record.id] = (record, now) }
    return records
  }

  /// The events with these IDs, in their order, without those that are gone.
  func events(ids: [Int]) async throws -> [DuitEvent] {
    claim()
    let account = DuitAccount.generation
    let now = Date()
    let missing = ids.filter { id in
      guard let saved = events[id] else { return true }
      return now.timeIntervalSince(saved.savedAt) > lifetime
    }
    if !missing.isEmpty {
      do {
        let (loaded, gone) = try await Self.load(Array(Set(missing))) {
          try await DuitServer.shared.event(id: $0)
        }
        // The account changed while loading: none of it is this account's.
        guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
        for record in loaded { events[record.id] = (record, Date()) }
        for id in gone { events[id] = nil }
      } catch where Self.mayKeepOlderCopies(error) && ids.contains(where: { events[$0] != nil }) {
        // An older copy is better than nothing when the server cannot answer.
      }
    }
    return ids.compactMap { events[$0]?.record }
  }

  func jobPostings(ids: [Int]) async throws -> [DuitJobPosting] {
    claim()
    let account = DuitAccount.generation
    let now = Date()
    let missing = ids.filter { id in
      guard let saved = jobPostings[id] else { return true }
      return now.timeIntervalSince(saved.savedAt) > lifetime
    }
    if !missing.isEmpty {
      do {
        let (loaded, gone) = try await Self.load(Array(Set(missing))) {
          try await DuitServer.shared.jobPosting(id: $0)
        }
        guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
        for record in loaded { jobPostings[record.id] = (record, Date()) }
        for id in gone { jobPostings[id] = nil }
      } catch where Self.mayKeepOlderCopies(error)
        && ids.contains(where: { jobPostings[$0] != nil })
      {
        // An older copy is better than nothing when the server cannot answer.
      }
    }
    return ids.compactMap { jobPostings[$0]?.record }
  }

  func setEventBookmark(id: Int, isBookmarked: Bool) {
    claim()
    guard var saved = events[id] else { return }
    saved.record.isBookmarked = isBookmarked
    events[id] = saved
  }

  func setJobBookmark(id: Int, isBookmarked: Bool) {
    claim()
    guard var saved = jobPostings[id] else { return }
    saved.record.isBookmarked = isBookmarked
    jobPostings[id] = saved
  }

  /// Drops a copy that may no longer be true, so the next read loads it.
  func forgetEvent(id: Int) {
    events[id] = nil
  }

  func forgetJobPosting(id: Int) {
    jobPostings[id] = nil
  }

  func clear() {
    events.removeAll()
    jobPostings.removeAll()
  }

  /// Drops what another account read.
  private func claim() {
    let current = DuitAccount.generation
    if current != generation {
      generation = current
      clear()
    }
  }

  /// Copies kept before the account changed, or the task was cancelled, are
  /// not worth more than the error.
  private static func mayKeepOlderCopies(_ error: Error) -> Bool {
    switch error {
    case is CancellationError, DuitSiriError.accountChanged: return false
    default: return true
    }
  }

  /// Loads a few records at a time, and tells which IDs are gone: deleted,
  /// or not public. One that fails to load is left out of both, but a
  /// failure of all of them is the caller's error.
  private static func load<Record: Sendable>(
    _ ids: [Int], _ fetch: @escaping @Sendable (Int) async throws -> Record?
  ) async throws -> (records: [Record], gone: [Int]) {
    var records: [Record] = []
    var gone: [Int] = []
    var lastError: Error?
    for chunk in stride(from: 0, to: ids.count, by: 4).map({ Array(ids[$0..<min($0 + 4, ids.count)]) }) {
      try Task.checkCancellation()
      await withTaskGroup(of: (Int, Result<Record?, Error>).self) { group in
        for id in chunk {
          group.addTask {
            do { return (id, .success(try await fetch(id))) } catch { return (id, .failure(error)) }
          }
        }
        for await (id, result) in group {
          switch result {
          case .success(let record?): records.append(record)
          case .success(nil): gone.append(id)
          case .failure(let error): lastError = error
          }
        }
      }
    }
    if records.isEmpty, gone.isEmpty, let lastError { throw lastError }
    return (records, gone)
  }
}

// MARK: - Bookmarks

/// Sets a bookmark for the signed-in account, from a Siri request or a
/// button on Siri's cards.
@available(iOS 17.0, *)
@MainActor
enum DuitBookmarks {
  // Two simultaneous Shortcuts must not both read "off" and then toggle twice.
  private static var pending = Set<String>()

  /// The event as it now is, and whether this changed its bookmark.
  static func setEvent(id: Int, to isBookmarked: Bool) async throws
    -> (event: DuitEvent, changed: Bool)
  {
    let key = "event:\(id)"
    guard pending.insert(key).inserted else { throw DuitSiriError.unavailable }
    defer { pending.remove(key) }
    let account = DuitAccount.generation
    let server = DuitServer.shared
    // The account's own state, not a copy: the server only toggles.
    guard var record = try await server.event(id: id, access: .required) else {
      throw DuitSiriError.eventNotFound
    }
    guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
    guard record.isBookmarked != isBookmarked else {
      // Siri's copy may be older: a card shows it next.
      await DuitEntityStore.shared.remember([record])
      return (record, false)
    }
    let state: Bool
    do {
      state = try await server.toggleEventBookmark(id: id, account: account)
      guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
      // A contradictory reply doesn't tell us whether a second POST is safe.
      guard state == isBookmarked else { throw DuitSiriError.unavailable }
    } catch {
      // The server may have toggled before the answer was lost.
      await DuitEntityStore.shared.forgetEvent(id: id)
      throw error
    }
    record.isBookmarked = state
    await DuitSiriSync.eventBookmarkChanged(record)
    return (record, true)
  }

  /// The posting as it now is, and whether this changed its bookmark.
  static func setJobPosting(id: Int, to isBookmarked: Bool) async throws
    -> (jobPosting: DuitJobPosting, changed: Bool)
  {
    let key = "job:\(id)"
    guard pending.insert(key).inserted else { throw DuitSiriError.unavailable }
    defer { pending.remove(key) }
    let account = DuitAccount.generation
    let server = DuitServer.shared
    guard var record = try await server.jobPosting(id: id, access: .required) else {
      throw DuitSiriError.jobPostingNotFound
    }
    guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
    guard record.isBookmarked != isBookmarked else {
      await DuitEntityStore.shared.remember([record])
      return (record, false)
    }
    let state: Bool
    do {
      state = try await server.toggleJobBookmark(id: id, account: account)
      guard account == DuitAccount.generation else { throw DuitSiriError.accountChanged }
      guard state == isBookmarked else { throw DuitSiriError.unavailable }
    } catch {
      await DuitEntityStore.shared.forgetJobPosting(id: id)
      throw error
    }
    record.isBookmarked = state
    await DuitSiriSync.jobBookmarkChanged(record)
    return (record, true)
  }
}
