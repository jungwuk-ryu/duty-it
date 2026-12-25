import AppIntents
import SwiftUI
import UIKit

// Interactive snippets: from iOS 26, Siri's cards and lists carry buttons
// that bookmark an event or posting, or open it in the app. Siri runs a
// snippet intent each time it shows the card, and again after a button's
// intent finishes, so the card always shows the account's current state.

// MARK: - Event snippets

/// The card for one event.
@available(iOS 26.0, *)
struct EventCardSnippetIntent: SnippetIntent {
  static let title: LocalizedStringResource = "행사 카드"

  @Parameter(title: "행사")
  var event: EventEntity

  /// What Siri just did with it, if anything.
  @Parameter(title: "상태")
  var status: String?

  init() {}

  init(event: EventEntity, status: String? = nil) {
    self.event = event
    self.status = status
  }

  @MainActor
  func perform() async throws -> some IntentResult & ShowsSnippetView {
    let item = await DuitSnippetData.events([event])[0]
    let record = item.record
    let showsBookmark = DuitSnippetData.showsBookmarks() && item.isCurrent
    return .result(
      view: DuitCardSnippet(event: record, status: status).withFooter {
        DuitCardActions(
          isBookmarked: showsBookmark ? record.isBookmarked : nil,
          bookmark: EventBookmarkButtonIntent(eventID: record.id, isBookmarked: !record.isBookmarked),
          open: OpenEventIntent(target: EventEntity(record)),
          notice: DuitSnippetNotice.text(.event(record.id)))
      })
  }
}

/// A list of events, each one opened by a tap.
@available(iOS 26.0, *)
struct EventListSnippetIntent: SnippetIntent {
  static let title: LocalizedStringResource = "행사 목록"

  @Parameter(title: "행사")
  var events: [EventEntity]

  @Parameter(title: "결과가 없을 때 문구")
  var emptyText: String

  init() {}

  init(events: [EventEntity], emptyText: String) {
    self.events = events
    self.emptyText = emptyText
  }

  @MainActor
  func perform() async throws -> some IntentResult & ShowsSnippetView {
    let shown = Array(events.prefix(DuitListSnippet.maxRows))
    let items = await DuitSnippetData.events(shown)
    let showsBookmarks = DuitSnippetData.showsBookmarks()
    let now = Date()
    return .result(
      view: DuitSnippetList(
        items: items, emptyText: emptyText, more: events.count - shown.count
      ) { item in
        let event = item.record
        DuitSnippetRow(
          row: DuitListSnippet.Row(event: event, now: now),
          open: OpenEventIntent(target: EventEntity(event)),
          isBookmarked: showsBookmarks && item.isCurrent ? event.isBookmarked : nil,
          bookmark: EventBookmarkButtonIntent(eventID: event.id, isBookmarked: !event.isBookmarked),
          notice: DuitSnippetNotice.text(.event(event.id)))
      })
  }
}

/// The bookmark button on event cards and lists. It says nothing: the
/// card shows the change, or why there is none.
@available(iOS 26.0, *)
struct EventBookmarkButtonIntent: AppIntent {
  static let title: LocalizedStringResource = "행사 북마크 버튼"
  static let isDiscoverable = false
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  // An ID, not an entity: Siri would look an entity up before perform(),
  // and a failure there would leave the card without a word.
  @Parameter(title: "행사 ID")
  var eventID: Int

  @Parameter(title: "북마크")
  var isBookmarked: Bool

  init() {}

  init(eventID: Int, isBookmarked: Bool) {
    self.eventID = eventID
    self.isBookmarked = isBookmarked
  }

  func perform() async throws -> some IntentResult {
    var failure: Error?
    do {
      _ = try await DuitBookmarks.setEvent(id: eventID, to: isBookmarked)
    } catch {
      failure = error
    }
    await DuitSnippetNotice.record(failure, for: .event(eventID))
    return .result()
  }
}

// MARK: - Job posting snippets

/// The card for one posting.
@available(iOS 26.0, *)
struct JobPostingCardSnippetIntent: SnippetIntent {
  static let title: LocalizedStringResource = "채용공고 카드"

  @Parameter(title: "채용공고")
  var jobPosting: JobPostingEntity

  init() {}

  init(jobPosting: JobPostingEntity) {
    self.jobPosting = jobPosting
  }

  @MainActor
  func perform() async throws -> some IntentResult & ShowsSnippetView {
    let item = await DuitSnippetData.jobPostings([jobPosting])[0]
    let record = item.record
    let showsBookmark = DuitSnippetData.showsBookmarks() && item.isCurrent
    return .result(
      view: DuitCardSnippet(jobPosting: record).withFooter {
        DuitCardActions(
          isBookmarked: showsBookmark ? record.isBookmarked : nil,
          bookmark: JobPostingBookmarkButtonIntent(
            jobPostingID: record.id, isBookmarked: !record.isBookmarked),
          open: OpenJobPostingIntent(target: JobPostingEntity(record)),
          notice: DuitSnippetNotice.text(.jobPosting(record.id)))
      })
  }
}

/// A list of postings, each one opened by a tap.
@available(iOS 26.0, *)
struct JobPostingListSnippetIntent: SnippetIntent {
  static let title: LocalizedStringResource = "채용공고 목록"

  @Parameter(title: "채용공고")
  var jobPostings: [JobPostingEntity]

  @Parameter(title: "결과가 없을 때 문구")
  var emptyText: String

  init() {}

  init(jobPostings: [JobPostingEntity], emptyText: String) {
    self.jobPostings = jobPostings
    self.emptyText = emptyText
  }

  @MainActor
  func perform() async throws -> some IntentResult & ShowsSnippetView {
    let shown = Array(jobPostings.prefix(DuitListSnippet.maxRows))
    let items = await DuitSnippetData.jobPostings(shown)
    let showsBookmarks = DuitSnippetData.showsBookmarks()
    let now = Date()
    return .result(
      view: DuitSnippetList(
        items: items, emptyText: emptyText, more: jobPostings.count - shown.count
      ) { item in
        let posting = item.record
        DuitSnippetRow(
          row: DuitListSnippet.Row(jobPosting: posting, now: now),
          open: OpenJobPostingIntent(target: JobPostingEntity(posting)),
          isBookmarked: showsBookmarks && item.isCurrent ? posting.isBookmarked : nil,
          bookmark: JobPostingBookmarkButtonIntent(
            jobPostingID: posting.id, isBookmarked: !posting.isBookmarked),
          notice: DuitSnippetNotice.text(.jobPosting(posting.id)))
      })
  }
}

/// The bookmark button on posting cards and lists.
@available(iOS 26.0, *)
struct JobPostingBookmarkButtonIntent: AppIntent {
  static let title: LocalizedStringResource = "채용공고 북마크 버튼"
  static let isDiscoverable = false
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "채용공고 ID")
  var jobPostingID: Int

  @Parameter(title: "북마크")
  var isBookmarked: Bool

  init() {}

  init(jobPostingID: Int, isBookmarked: Bool) {
    self.jobPostingID = jobPostingID
    self.isBookmarked = isBookmarked
  }

  func perform() async throws -> some IntentResult {
    var failure: Error?
    do {
      _ = try await DuitBookmarks.setJobPosting(id: jobPostingID, to: isBookmarked)
    } catch {
      failure = error
    }
    await DuitSnippetNotice.record(failure, for: .jobPosting(jobPostingID))
    return .result()
  }
}

// MARK: - Data

/// A record a snippet shows, and whether it is Siri's copy for the account
/// signed in now. Only such a copy tells the account's bookmark.
struct DuitSnippetItem<Record: Identifiable & Sendable>: Identifiable, Sendable {
  let record: Record
  let isCurrent: Bool
  var id: Record.ID { record.id }
}

@available(iOS 26.0, *)
enum DuitSnippetData {
  /// Siri's latest copies, which a bookmark button updates, in the given
  /// order. One Siri cannot load again keeps the copy it was given, which
  /// may have been read for another account.
  static func events(_ entities: [EventEntity]) async -> [DuitSnippetItem<DuitEvent>] {
    let latest = (try? await DuitEntityStore.shared.events(ids: entities.map(\.id))) ?? []
    return items(entities.map(\.record), latest: latest)
  }

  static func jobPostings(_ entities: [JobPostingEntity]) async
    -> [DuitSnippetItem<DuitJobPosting>]
  {
    let latest = (try? await DuitEntityStore.shared.jobPostings(ids: entities.map(\.id))) ?? []
    return items(entities.map(\.record), latest: latest)
  }

  static func items<Record: Identifiable & Sendable>(_ given: [Record], latest: [Record])
    -> [DuitSnippetItem<Record>]
  {
    let byID = Dictionary(latest.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return given.map { record in
      if let current = byID[record.id] {
        DuitSnippetItem(record: current, isCurrent: true)
      } else {
        DuitSnippetItem(record: record, isCurrent: false)
      }
    }
  }

  /// Bookmark buttons are for a signed-in account, and stay off a locked
  /// screen, where their state would tell anyone what it bookmarked. iOS
  /// counts the device locked a few seconds after its screen locks.
  @MainActor
  static func showsBookmarks() -> Bool {
    DuitAccount.currentUser() != nil && UIApplication.shared.isProtectedDataAvailable
  }
}

/// Why a card's button changed nothing. Siri shows no error for a
/// snippet's buttons, so the card says it for a little while.
@available(iOS 26.0, *)
@MainActor
enum DuitSnippetNotice {
  enum Item: Hashable {
    case event(Int)
    case jobPosting(Int)
  }

  private static let shownFor: TimeInterval = 30
  private static var notices: [Item: (text: String, at: Date)] = [:]

  /// Keeps what went wrong with a button's work, or forgets it.
  static func record(_ error: Error?, for item: Item) {
    switch error {
    case nil, is CancellationError: notices[item] = nil
    case let error?: notices[item] = (text(for: error), Date())
    }
  }

  static func text(_ item: Item) -> String? {
    guard let notice = notices[item] else { return nil }
    guard Date().timeIntervalSince(notice.at) < shownFor else {
      notices[item] = nil
      return nil
    }
    return notice.text
  }

  /// Siri's own messages ask to say it again; a button asks to tap.
  static func text(for error: Error) -> String {
    let fallback = "북마크를 바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요."
    guard let error = error as? DuitSiriError else { return fallback }
    switch error {
    case .signInRequired: return "듀잇 앱에서 로그인하면 북마크할 수 있어요."
    case .offline: return "인터넷에 연결되어 있지 않아 북마크를 바꾸지 못했어요."
    case .server(let message): return message
    case .eventNotFound, .jobPostingNotFound: return String(localized: error.localizedStringResource)
    default: return fallback
    }
  }
}

extension DuitEvent: Identifiable {}

extension DuitJobPosting: Identifiable {}

// MARK: - Views

/// Words and symbols for a bookmark button.
enum DuitBookmarkLabel {
  static func state(_ isBookmarked: Bool) -> String {
    isBookmarked ? "북마크됨" : "북마크"
  }

  /// What a tap does, as the app's calendar says it.
  static func action(_ isBookmarked: Bool) -> String {
    isBookmarked ? "북마크 해제" : "북마크 저장"
  }

  static func symbol(_ isBookmarked: Bool) -> String {
    isBookmarked ? "bookmark.fill" : "bookmark"
  }
}

/// The buttons under a card, and why the last tap changed nothing.
@available(iOS 26.0, *)
struct DuitCardActions<Bookmark: AppIntent, Open: AppIntent>: View {
  /// The bookmark's state, or nil to leave its button out.
  let isBookmarked: Bool?
  let bookmark: Bookmark
  let open: Open
  let notice: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let notice {
        DuitNoticeLabel(text: notice)
      }
      HStack(spacing: 8) {
        if let isBookmarked {
          Button(intent: bookmark) {
            Label(
              DuitBookmarkLabel.state(isBookmarked),
              systemImage: DuitBookmarkLabel.symbol(isBookmarked))
          }
          .accessibilityLabel(DuitBookmarkLabel.action(isBookmarked))
        }
        Button(intent: open) {
          Label("앱에서 보기", systemImage: "arrow.up.forward.app")
            .frame(maxWidth: .infinity)
        }
      }
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .buttonStyle(.bordered)
      .tint(DuitBrand.red)
      .font(.subheadline.weight(.semibold))
    }
    .padding(.top, 4)
  }
}

@available(iOS 26.0, *)
struct DuitNoticeLabel: View {
  let text: String

  var body: some View {
    Label(text, systemImage: "exclamationmark.circle")
      .font(.caption)
      .foregroundStyle(DuitBrand.red)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A list row that opens its item, with a bookmark button beside it.
@available(iOS 26.0, *)
struct DuitSnippetRow<Open: AppIntent, Bookmark: AppIntent>: View {
  let row: DuitListSnippet.Row
  let open: Open
  /// The bookmark's state, or nil to leave its button out.
  let isBookmarked: Bool?
  let bookmark: Bookmark
  let notice: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      buttons
      if let notice {
        DuitNoticeLabel(text: notice)
      }
    }
  }

  private var buttons: some View {
    HStack(spacing: 4) {
      Button(intent: open) {
        DuitRowLabel(row: row)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityHint("듀잇 앱에서 열어요.")
      if let isBookmarked {
        Button(intent: bookmark) {
          Image(systemName: DuitBookmarkLabel.symbol(isBookmarked))
            .font(.body.weight(.semibold))
            .foregroundStyle(DuitBrand.red)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DuitBookmarkLabel.action(isBookmarked))
      }
    }
  }
}
