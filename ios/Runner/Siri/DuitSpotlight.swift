import AppIntents
import CoreSpotlight
import Foundation

/// Keeps the account's bookmarks in Spotlight, which is also where Siri
/// looks for what someone has saved. It holds one account's bookmarks only,
/// and none once no one is signed in.
///
/// Work begun for one account checks `DuitAccount.generation` right before
/// it writes, so that nothing it loaded lands after the account changed.
@available(iOS 18.0, *)
actor DuitSpotlight {
  static let shared = DuitSpotlight()

  private enum Key {
    /// A hash of the account whose bookmarks are indexed.
    static let owner = "duit.siri.spotlightOwner"
    static let refreshedAt = "duit.siri.spotlightRefreshedAt"
  }

  private static let refreshInterval: TimeInterval = 6 * 60 * 60

  private var isRefreshing = false
  private var refreshAgain = false
  /// The latest change to each item, so that a slower, older change to it
  /// gives way, as when a bookmark is turned on and off again quickly.
  private var latestChanges: [String: Int] = [:]
  private var changeCount = 0

  private var defaults: UserDefaults { .standard }
  private var index: CSSearchableIndex { .default() }

  // MARK: Account

  /// The account changed: its bookmarks leave Spotlight at once, then the
  /// new account's come in.
  func accountChanged() async {
    latestChanges.removeAll()
    await removeAll()
    await refresh(olderThan: 0)
  }

  /// At launch, without the network: another account's bookmarks go, as
  /// when the app was signed out while it was not running.
  func dropOtherAccount() async {
    guard let indexed = defaults.string(forKey: Key.owner) else { return }
    if indexed != DuitAccount.ownerKey(await DuitAccount.currentUID()) {
      await removeAll()
    }
  }

  // MARK: Refresh

  /// Indexes the bookmarks again, unless that was done in the last hours.
  func refresh() async {
    await refresh(olderThan: Self.refreshInterval)
  }

  /// Spotlight lost what it had (iOS 27): the bookmark lists bring all of it
  /// back in two requests. Asks that come in a burst share one refresh.
  func reindex() async {
    await refresh(olderThan: 60)
  }

  private func refresh(olderThan maxAge: TimeInterval) async {
    guard !isRefreshing else {
      // What is loading may be for the account before.
      if maxAge == 0 { refreshAgain = true }
      return
    }
    isRefreshing = true
    defer { isRefreshing = false }
    var maxAge = maxAge
    repeat {
      refreshAgain = false
      await refreshOnce(olderThan: maxAge)
      maxAge = 0
    } while refreshAgain
  }

  private func refreshOnce(olderThan maxAge: TimeInterval) async {
    let generation = DuitAccount.generation
    let uid = await DuitAccount.currentUID()
    let owner = DuitAccount.ownerKey(uid)
    let indexedOwner = defaults.string(forKey: Key.owner)
    if indexedOwner != nil, indexedOwner != owner {
      await removeAll()
    }
    guard uid != nil, let owner else { return }
    if indexedOwner == owner,
      let refreshedAt = defaults.object(forKey: Key.refreshedAt) as? Date,
      Date().timeIntervalSince(refreshedAt) < maxAge
    {
      return
    }

    let isCurrent = { DuitAccount.generation == generation }
    do {
      let server = DuitServer.shared
      async let events = server.events(
        .init(bookmarked: true, field: EventSort.startSoon.field, size: 50))
      async let postings = server.jobPostings(
        .init(bookmarked: true, field: JobSort.closingSoon.field, size: 50))
      let (bookmarkedEvents, bookmarkedPostings) = try await (events, postings)
      let open = bookmarkedPostings.filter { !$0.isClosed() }

      // Signed out or switched while loading: that account's turn is over.
      guard isCurrent() else { return }
      try await index.deleteAppEntities(ofType: EventEntity.self)
      try await index.deleteAppEntities(ofType: JobPostingEntity.self)
      guard isCurrent() else { return }
      if !bookmarkedEvents.isEmpty {
        try await index.indexAppEntities(bookmarkedEvents.map(EventEntity.init))
      }
      guard isCurrent() else { return }
      if !open.isEmpty {
        try await index.indexAppEntities(open.map(JobPostingEntity.init))
      }
      guard isCurrent() else { return }
      defaults.set(owner, forKey: Key.owner)
      defaults.set(Date(), forKey: Key.refreshedAt)
    } catch {
      // Spotlight keeps what it had; the next activation tries again.
    }
  }

  // MARK: Changes

  /// Siri read or changed an event: Spotlight keeps it while it is
  /// bookmarked and not over.
  func eventChanged(_ event: DuitEvent) async {
    let change = beginChange("event", event.id)
    guard await isCurrentOwner(), isLatest(change) else { return }
    if event.isBookmarked, !event.isFinished() {
      try? await index.indexAppEntities([EventEntity(event)])
    } else {
      try? await index.deleteAppEntities(identifiedBy: [event.id], ofType: EventEntity.self)
    }
  }

  func jobPostingChanged(_ posting: DuitJobPosting) async {
    let change = beginChange("job", posting.id)
    guard await isCurrentOwner(), isLatest(change) else { return }
    if posting.isBookmarked, !posting.isClosed() {
      try? await index.indexAppEntities([JobPostingEntity(posting)])
    } else {
      try? await index.deleteAppEntities(identifiedBy: [posting.id], ofType: JobPostingEntity.self)
    }
  }

  /// The app changed a bookmark; only its ID and state are known.
  func eventBookmarkChanged(id: Int, isBookmarked: Bool) async {
    let change = beginChange("event", id)
    guard await isCurrentOwner() else { return }
    guard isBookmarked else {
      guard isLatest(change) else { return }
      try? await index.deleteAppEntities(identifiedBy: [id], ofType: EventEntity.self)
      return
    }
    guard var event = try? await DuitEntityStore.shared.events(ids: [id]).first,
      await isCurrentOwner(), isLatest(change)
    else { return }
    event.isBookmarked = true
    guard !event.isFinished() else { return }
    try? await index.indexAppEntities([EventEntity(event)])
  }

  func jobPostingBookmarkChanged(id: Int, isBookmarked: Bool) async {
    let change = beginChange("job", id)
    guard await isCurrentOwner() else { return }
    guard isBookmarked else {
      guard isLatest(change) else { return }
      try? await index.deleteAppEntities(identifiedBy: [id], ofType: JobPostingEntity.self)
      return
    }
    guard var posting = try? await DuitEntityStore.shared.jobPostings(ids: [id]).first,
      await isCurrentOwner(), isLatest(change)
    else { return }
    posting.isBookmarked = true
    guard !posting.isClosed() else { return }
    try? await index.indexAppEntities([JobPostingEntity(posting)])
  }

  private func beginChange(_ kind: String, _ id: Int) -> (key: String, number: Int, generation: Int)
  {
    changeCount += 1
    let key = "\(kind):\(id)"
    latestChanges[key] = changeCount
    return (key, changeCount, DuitAccount.generation)
  }

  /// Whether no newer change to the item, and no account change, came in
  /// meanwhile. Checked right before writing, with no wait in between.
  private func isLatest(_ change: (key: String, number: Int, generation: Int)) -> Bool {
    latestChanges[change.key] == change.number && DuitAccount.generation == change.generation
  }

  /// Whether the index holds the signed-in account's bookmarks. Until it
  /// does, the next full refresh brings it up to date instead.
  private func isCurrentOwner() async -> Bool {
    guard let indexed = defaults.string(forKey: Key.owner) else { return false }
    return indexed == DuitAccount.ownerKey(await DuitAccount.currentUID())
  }

  private func removeAll() async {
    defaults.removeObject(forKey: Key.owner)
    defaults.removeObject(forKey: Key.refreshedAt)
    try? await index.deleteAppEntities(ofType: EventEntity.self)
    try? await index.deleteAppEntities(ofType: JobPostingEntity.self)
  }
}
