import Foundation

/// Loads what the app cannot have left for its widgets: this week's events
/// and the new postings. Both are the same for everyone, so no request says
/// who is asking.
actor DuitWidgetLoader {
  static let shared = DuitWidgetLoader()

  private let store = DuitWidgetStore.shared
  private let session: URLSession = {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 12
    configuration.timeoutIntervalForResource = 20
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.httpAdditionalHeaders = [
      "User-Agent": "Duit-Widget/1.0 (ios)", "Accept": "application/json",
    ]
    return URLSession(configuration: configuration)
  }()

  /// Several widgets may ask for the same at once.
  private var postingLoads: [String: Task<DuitPostingsResult?, Never>] = [:]
  private var eventLoad: Task<DuitWeekEvents?, Never>?

  private func get(_ path: String, _ query: [(String, String)]) async -> [String: Any]? {
    guard let server = store.settings.server, var parts = URLComponents(string: server + path) else {
      return nil
    }
    parts.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
    guard let url = parts.url, let (bytes, response) = try? await session.bytes(from: url),
      (response as? HTTPURLResponse)?.statusCode == 200
    else { return nil }
    // Count the actual response, including chunked and decompressed data.
    var data = Data()
    do {
      for try await byte in bytes {
        guard data.count < DuitWidgetFormat.maxBytes else {
          bytes.task.cancel()
          return nil
        }
        data.append(byte)
      }
    } catch { return nil }
    return DuitWidgetFormat.page(data)
  }

  // MARK: Events

  private static let eventDays = 17

  /// This week's events, loaded once a day; those of an earlier day if that
  /// fails.
  func weekEvents(now: Date) async -> DuitWeekEvents? {
    let kept = store.read(DuitWeekEvents.self, .events)
    if let kept, kept.isFresh(now: now) { return kept }
    if let eventLoad { return await eventLoad.value ?? kept }
    let load = Task { await loadEvents(now: now) }
    eventLoad = load
    defer { eventLoad = nil }
    return await load.value ?? kept
  }

  private func loadEvents(now: Date) async -> DuitWeekEvents? {
    func day(_ date: Date) -> String {
      let parts = DuitTime.calendar.dateComponents([.year, .month, .day], from: date)
      return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    let page = await get(
      "/v2/events",
      [
        ("bookmarked", "false"), ("size", "\(DuitWidgetFormat.pageSize)"), ("field", "VIEW_COUNT"),
        ("statusGroup", "ACTIVE"), ("eventDateFrom", day(now)),
        ("eventDateTo", day(DuitWidgetDay.midnight(now, plus: Self.eventDays))),
      ])
    guard let page else { return nil }
    let events = DuitJSON.list(page).compactMap { DuitWeekEvent(json: $0) }
      .filter { now < $0.startAt }
    let loaded = DuitWeekEvents(loadedAt: now, events: events)
    try? store.write(loaded, .events)
    return loaded
  }

  // MARK: Postings

  private static let maxPages = 2
  private static let maxKept = 12

  /// What [conditions] find, loaded if the last of the day's times to load
  /// has passed since. Nil only if nothing has ever loaded.
  func postings(
    _ conditions: DuitJobConditions, seen: [DuitJobsSeen], offset: Int, now: Date
  ) async -> DuitPostingsResult? {
    let key = conditions.key
    var results = store.read([String: DuitPostingsResult].self, .postings) ?? [:]
    let kept = results[key]
    let isFresh = kept.map {
      $0.loadedAt <= now && $0.loadedAt >= DuitPostingSlots.last(before: now, offset: offset)
    } ?? false
    if let kept, isFresh {
      guard kept.closing.isEmpty,
        kept.new(since: kept.since(seen, conditions).at, now: now).isEmpty
      else { return kept }
    }

    if let load = postingLoads[key] { return await load.value ?? kept }
    let load = Task {
      await loadPostings(conditions, kept: kept, isFresh: isFresh, seen: seen, now: now)
    }
    postingLoads[key] = load
    defer { postingLoads[key] = nil }
    guard let loaded = await load.value else { return kept }
    // Another widget may have saved its own meanwhile.
    results = store.read([String: DuitPostingsResult].self, .postings) ?? [:]
    results[key] = loaded
    if results.count > Self.maxKept {
      for old in results.sorted(by: { $0.value.loadedAt > $1.value.loadedAt }).dropFirst(
        Self.maxKept)
      {
        results[old.key] = nil
      }
    }
    try? store.write(results, .postings)
    return loaded
  }

  private func loadPostings(
    _ conditions: DuitJobConditions, kept: DuitPostingsResult?, isFresh: Bool,
    seen: [DuitJobsSeen], now: Date
  ) async -> DuitPostingsResult? {
    var result =
      kept
      ?? DuitPostingsResult(
        loadedAt: now,
        baseline: DuitWidgetDay.midnight(now, plus: -DuitPostingsResult.baselineDays),
        latest: [], closing: [])
    if !isFresh {
      guard let latest = await loadLatest(conditions, since: result.since(seen, conditions).at, now: now)
      else { return nil }
      result.loadedAt = now
      result.latest = latest
      result.closing = []
    }
    // With nothing new, the widget shows what closes next instead.
    if result.new(since: result.since(seen, conditions).at, now: now).isEmpty {
      guard let page = await get("/v1/job-postings", query(conditions, field: "EXPIRES_AT"))
      else { return nil }
      result.closing = Array(
        read(page, conditions, now: now)
          .filter { $0.deadline != nil }
          .sorted { ($0.deadline!, $0.id) < ($1.deadline!, $1.id) }
          .prefix(10))
    }
    return result
  }

  private func loadLatest(_ conditions: DuitJobConditions, since: Date, now: Date) async
    -> [DuitWidgetPosting]?
  {
    var postings: [DuitWidgetPosting] = []
    var cursor: String?
    for _ in 0..<Self.maxPages {
      var query = query(conditions, field: "CREATED_AT")
      if let cursor { query.append(("cursor", cursor)) }
      guard let page = await get("/v1/job-postings", query) else { return nil }
      postings += read(page, conditions, now: now)
      // The list goes by the day a posting went up. One that went up more
      // than a week before [since] cannot be new.
      let info = DuitJSON.object(page["pageInfo"])
      let oldest = DuitTime.parse(
        DuitJSON.object(DuitJSON.list(page).last)?["postedAt"])
      cursor = DuitJSON.string(info?["nextCursor"])
      guard DuitJSON.bool(info?["hasNext"]) == true, cursor != nil,
        let oldest, oldest >= DuitWidgetDay.midnight(since, plus: -7)
      else { break }
    }
    // Enough to count past the most it shows, and a few more for when none
    // of these is new any longer.
    var others = DuitPostingsFace.maxRows
    var news = DuitPostingsFace.maxCount + 1
    return postings.filter { posting in
      if posting.isNew(since: since) {
        news -= 1
        return news >= 0
      }
      others -= 1
      return others >= 0
    }
  }

  private func query(_ conditions: DuitJobConditions, field: String) -> [(String, String)] {
    [("bookmarked", "false"), ("size", "\(DuitWidgetFormat.pageSize)"), ("field", field)]
      + DuitRegions.inOrder(conditions.regions).map { ("workRegions", $0) }
  }

  private func read(_ page: [String: Any]?, _ conditions: DuitJobConditions, now: Date)
    -> [DuitWidgetPosting]
  {
    DuitJSON.list(page).compactMap { DuitWidgetPosting(json: $0, now: now) }
      .filter { conditions.facilities.contains($0.facility) }
  }
}
