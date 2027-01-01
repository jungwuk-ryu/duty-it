import Foundation

/// One date of a bookmark: the Dart `WidgetDate`.
struct DuitWidgetDate: Hashable, Sendable {
  enum Kind: String, Sendable { case opens, closes, starts }

  let kind: Kind
  let at: Date
  /// When an event that runs from [at] is over.
  let until: Date?

  private static func nextMidnight(_ date: Date) -> Date {
    let calendar = DuitTime.calendar
    return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) ?? date
  }

  /// Midnight, or the minute before it, stands for the whole day.
  private static func passes(_ date: Date) -> Date {
    DuitFormat.isWholeDay(date) ? nextMidnight(date) : date
  }

  /// When this date is behind us.
  var passesAt: Date { Self.passes(at) }

  /// When an event is over: at the end of its day if it names no end.
  var endsAt: Date {
    guard let until, until >= at else { return Self.nextMidnight(at) }
    return Self.passes(until)
  }

  init(kind: Kind, at: Date, until: Date? = nil) {
    self.kind = kind
    self.at = at
    self.until = until
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json),
      let kind = DuitJSON.string(object["kind"]).flatMap(Kind.init(rawValue:)),
      let at = DuitTime.parse(object["at"])
    else { return nil }
    self.init(kind: kind, at: at, until: DuitTime.parse(object["until"]))
  }
}

/// The date of a bookmark to show now: the Dart `WidgetNextDate`.
struct DuitNextDate: Hashable, Sendable {
  let date: DuitWidgetDate
  let daysLeft: Int
  /// The event has started and is not over.
  let isOngoing: Bool

  /// The time the widget names: when an event under way ends, else the date.
  private var named: Date {
    guard isOngoing else { return date.at }
    guard let until = date.until, until >= date.at else {
      return DuitTime.calendar.startOfDay(for: date.at)
    }
    return until
  }

  /// "12.18 금".
  var dayText: String { DuitWidgetDay.day(named) }

  /// "18:00", or nothing for a date that stands for the whole day.
  var timeText: String { DuitFormat.isWholeDay(named) ? "" : DuitFormat.clock(named) }

  /// Whole days until an event under way ends.
  func daysToEnd(now: Date) -> Int { DuitFormat.daysUntil(named, now: now) }
}

enum DuitWidgetDay {
  private static let weekdays = ["일", "월", "화", "수", "목", "금", "토"]

  static func weekday(_ date: Date) -> String {
    weekdays[DuitTime.calendar.component(.weekday, from: date) - 1]
  }

  /// "12.18".
  static func short(_ date: Date) -> String {
    let parts = DuitTime.calendar.dateComponents([.month, .day], from: date)
    return "\(parts.month ?? 0).\(parts.day ?? 0)"
  }

  /// "12.18 금".
  static func day(_ date: Date) -> String { "\(short(date)) \(weekday(date))" }

  /// "오늘", "내일" or "D-5".
  static func relative(_ daysLeft: Int) -> String {
    switch daysLeft {
    case ...0: return "오늘"
    case 1: return "내일"
    default: return "D-\(daysLeft)"
    }
  }

  static func midnight(_ date: Date, plus days: Int) -> Date {
    let calendar = DuitTime.calendar
    return calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date)) ?? date
  }

  /// Now, each of the next [days] midnights, and those of [changes] between.
  static func moments(from now: Date, days: Int, changes: [Date] = []) -> [Date] {
    let end = midnight(now, plus: days)
    let midnights = (1...days).map { midnight(now, plus: $0) }
    return [now] + Set(midnights + changes).filter { $0 > now && $0 <= end }.sorted()
  }
}

/// A bookmark as the app leaves it: the Dart `WidgetScheduleItem`.
struct DuitScheduleItem: Hashable, Sendable {
  let isEvent: Bool
  let id: Int
  let title: String
  /// Empty for a posting open until it hires.
  let dates: [DuitWidgetDate]

  init(isEvent: Bool, id: Int, title: String, dates: [DuitWidgetDate]) {
    self.isEvent = isEvent
    self.id = id
    self.title = title
    self.dates = dates
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let id = DuitJSON.int(object["id"]), id > 0,
      let kind = DuitJSON.string(object["kind"]), kind == "event" || kind == "job"
    else { return nil }
    self.init(
      isEvent: kind == "event", id: id, title: DuitJSON.string(object["title"]) ?? "",
      dates: DuitJSON.list(object["dates"]).compactMap { DuitWidgetDate(json: $0) })
  }

  /// The next of its dates, else the event under way; nil once all passed.
  func next(now: Date) -> DuitNextDate? {
    let upcoming = dates.filter { now < $0.passesAt }.min { $0.passesAt < $1.passesAt }
    if let upcoming {
      return DuitNextDate(
        date: upcoming, daysLeft: DuitFormat.daysUntil(upcoming.at, now: now), isOngoing: false)
    }
    guard let ongoing = dates.first(where: { $0.kind == .starts && now < $0.endsAt }) else {
      return nil
    }
    return DuitNextDate(
      date: ongoing, daysLeft: DuitFormat.daysUntil(ongoing.at, now: now), isOngoing: true)
  }
}

/// A bookmark and the date to show for it.
struct DuitDatedItem: Hashable, Sendable {
  let item: DuitScheduleItem
  let next: DuitNextDate
}

/// The bookmarks the app left for the schedule widget.
struct DuitScheduleFile: Sendable {
  static let maxItems = 30

  var savedAt: Date
  var isSignedIn: Bool
  var hasPast: Bool
  /// More bookmarks than [maxItems] were left out.
  var isCut: Bool
  var items: [DuitScheduleItem]

  init(savedAt: Date, isSignedIn: Bool, hasPast: Bool, isCut: Bool, items: [DuitScheduleItem]) {
    self.savedAt = savedAt
    self.isSignedIn = isSignedIn
    self.hasPast = hasPast
    self.isCut = isCut
    self.items = items
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object),
      let savedAt = DuitTime.parse(object["savedAt"]), let items = object["items"] as? [Any],
      items.count <= Self.maxItems
    else { return nil }
    let signedIn = DuitWidgetFormat.flag(object["isSignedIn"])
    // A signed-out file must never render old bookmarks.
    if !items.isEmpty && (object["version"] != nil || object["isSignedIn"] != nil)
      && signedIn != true
    { return nil }
    self.init(
      savedAt: savedAt,
      isSignedIn: signedIn ?? false,
      hasPast: DuitJSON.bool(object["hasPast"]) ?? false,
      isCut: DuitJSON.bool(object["isCut"]) ?? false,
      items: items.compactMap { DuitScheduleItem(json: $0) })
  }

  /// Those with a date at [now]: dates to come, then events under way.
  func dated(now: Date) -> [DuitDatedItem] {
    let all = items.compactMap { item in
      item.next(now: now).map { DuitDatedItem(item: item, next: $0) }
    }
    func sorted(_ items: [DuitDatedItem], by time: (DuitDatedItem) -> Date) -> [DuitDatedItem] {
      items.sorted { a, b in
        let (first, second) = (time(a), time(b))
        return first == second ? a.item.id < b.item.id : first < second
      }
    }
    return sorted(all.filter { !$0.next.isOngoing }) { $0.next.date.passesAt }
      + sorted(all.filter { $0.next.isOngoing }) { $0.next.date.endsAt }
  }

  /// Postings open until they hire.
  var undated: [DuitScheduleItem] { items.filter { $0.dates.isEmpty } }

  /// When each date passes, and what the widget shows changes.
  var changes: [Date] {
    items.flatMap(\.dates).flatMap { $0.kind == .starts ? [$0.passesAt, $0.endsAt] : [$0.passesAt] }
  }
}

// MARK: - This week's events

/// An event people look at a lot, for someone with no date of their own.
struct DuitWeekEvent: Codable, Hashable, Sendable {
  let id: Int
  let title: String
  let startAt: Date
  let recruitmentEndAt: Date?

  init?(json: Any?) {
    guard let event = DuitEvent(json: json), let startAt = event.startAt else { return nil }
    id = event.id
    title = DuitWidgetText.eventTitle(event.title, host: event.hostName)
    self.startAt = startAt
    recruitmentEndAt = event.recruitmentEndAt
  }
}

struct DuitWeekEvents: Codable, Sendable {
  var loadedAt: Date
  /// Most viewed first.
  var events: [DuitWeekEvent]

  /// From today to this Sunday; from Friday on that leaves too few, so to
  /// the Sunday after.
  static func lastDay(now: Date) -> (day: Date, isThisWeek: Bool) {
    let weekday = DuitTime.calendar.component(.weekday, from: now)  // Sunday is 1.
    let toSunday = weekday == 1 ? 0 : 8 - weekday
    let isThisWeek = toSunday > 2
    return (DuitWidgetDay.midnight(now, plus: isThisWeek ? toSunday : toSunday + 7), isThisWeek)
  }

  static func heading(now: Date) -> String {
    lastDay(now: now).isThisWeek ? "이번 주 간호 행사" : "다가오는 간호 행사"
  }

  /// Those still to start that people can still sign up for.
  func upcoming(now: Date) -> [DuitDatedItem] {
    let end = DuitWidgetDay.midnight(Self.lastDay(now: now).day, plus: 1)
    return events.compactMap { event in
      if let closes = event.recruitmentEndAt,
        now >= DuitWidgetDate(kind: .closes, at: closes).passesAt
      {
        return nil
      }
      guard event.startAt < end else { return nil }
      let item = DuitScheduleItem(
        isEvent: true, id: event.id, title: event.title,
        dates: [DuitWidgetDate(kind: .starts, at: event.startAt)])
      guard let next = item.next(now: now), !next.isOngoing else { return nil }
      return DuitDatedItem(item: item, next: next)
    }
  }

  func isFresh(now: Date) -> Bool {
    loadedAt <= now && DuitFormat.daysUntil(loadedAt, now: now) == 0
  }

  /// When each of them can no longer be shown.
  var changes: [Date] {
    events.flatMap { event in
      [event.startAt, event.recruitmentEndAt].compactMap { $0 }.map {
        DuitWidgetDate(kind: .starts, at: $0).passesAt
      }
    }
  }
}

// MARK: - What to show

/// What the schedule widget shows at one moment. The Android widget makes
/// the same choices.
struct DuitScheduleFace: Hashable, Sendable {
  enum Lead: Hashable, Sendable {
    /// Bookmarks with dates.
    case bookmarks
    /// This week's events, for someone with no bookmark.
    case events
    /// A sentence, then this week's events if there are any.
    case notice(title: String, text: String)
  }

  var lead: Lead
  var header: String
  /// What heads the small size when it has room for an event alone.
  var eventHeader = ""
  /// Beside the header: how many, or how old.
  var note: String
  var rows: [Row]
  /// Postings with no deadline, which have no row of their own.
  var undated = 0
  /// Opens the app where the header says.
  var link: URL

  struct Row: Hashable, Sendable {
    let id: Int
    let isEvent: Bool
    let title: String
    let daysLeft: Int
    let isOngoing: Bool
    /// "D-5", "내일", or "진행 중".
    let day: String
    /// "채용 마감 · 12.17 목", without the time.
    let shortText: String
    /// The same with its time, where there is room.
    let text: String
    /// What the date is of, saying nothing about looking for a job.
    let plainKind: String
    /// "12.17 목".
    let date: String
    let isDeadline: Bool

    /// Near enough to stand out.
    var isSoon: Bool { !isOngoing && daysLeft <= 3 }
    var isDueToday: Bool { isDeadline && !isOngoing && daysLeft <= 0 }

    var link: URL {
      URL(string: "dutyit://\(isEvent ? "events" : "jobs")/\(id)")!
    }
  }

  static let bookmarksLink = URL(string: "dutyit://calendar?bookmarks=1")!
  static let everythingLink = URL(string: "dutyit://calendar?bookmarks=0")!
  static let undatedLink = URL(string: "dutyit://bookmarks")!
  static let homeLink = URL(string: "dutyit://home")!

  /// Nothing has come from the app yet.
  static let unopened = DuitScheduleFace(
    lead: .notice(title: "앱을 한 번 열면 일정이 보여요", text: "북마크한 행사와 공고의 날짜를 세어 드려요"),
    header: "내 일정", note: "", rows: [], link: homeLink)

  /// The phone has not been unlocked since it started.
  static let sealed = DuitScheduleFace(
    lead: .notice(title: "잠금을 풀면 일정이 보여요", text: ""),
    header: "내 일정", note: "", rows: [], link: homeLink)

  static let maxRows = 3

  static func of(
    _ file: DuitScheduleFile, events: DuitWeekEvents?, hidesNames: Bool, now: Date
  ) -> DuitScheduleFace {
    let dated = file.dated(now: now)
    let undated = file.undated.count
    if !dated.isEmpty {
      let total = dated.count + undated
      let count = file.isCut && total >= DuitScheduleFile.maxItems ? "\(total)+" : "\(total)건"
      let age = -DuitFormat.daysUntil(file.savedAt, now: now)
      return DuitScheduleFace(
        lead: .bookmarks, header: "내 일정",
        note: age >= 3 ? "\(age)일 전 기준" : count,
        rows: dated.prefix(maxRows).map { row($0, hidesName: hidesNames, now: now) },
        undated: undated, link: bookmarksLink)
    }

    let week = events?.upcoming(now: now) ?? []
    func eventRows(_ count: Int, kind: String? = nil) -> [Row] {
      week.prefix(count).map { row($0, kind: kind, hidesName: false, now: now) }
    }
    let heading = DuitWeekEvents.heading(now: now)
    let shortHeading = heading.replacingOccurrences(of: " 간호", with: "")
    if undated > 0 {
      return DuitScheduleFace(
        lead: .notice(title: "마감일 없는 공고 \(undated)건", text: "아직 열려 있는지 확인하기"),
        header: "내 일정", note: "\(undated)건",
        rows: eventRows(maxRows - 1, kind: shortHeading), undated: undated, link: undatedLink)
    }
    let hasPast = file.hasPast || !file.items.isEmpty
    if hasPast {
      let pick = week.isEmpty ? "새 행사와 공고를 북마크해 보세요" : "\(shortHeading)에서 많이 본 것을 골라 봤어요"
      return DuitScheduleFace(
        lead: .notice(title: "지난 일정만 남았어요", text: pick),
        header: "내 일정", eventHeader: heading, note: "",
        rows: eventRows(maxRows - 1, kind: shortHeading), link: everythingLink)
    }
    if week.isEmpty {
      return DuitScheduleFace(
        lead: .notice(
          title: "북마크한 일정이 여기에 보여요",
          text: file.isSignedIn ? "행사와 공고의 날짜를 세어 드려요" : "로그인하고 행사와 공고를 북마크해 보세요"),
        header: "내 일정", note: "", rows: [], link: homeLink)
    }
    return DuitScheduleFace(
      lead: .events, header: heading, note: "많이 본 순", rows: eventRows(maxRows),
      link: everythingLink)
  }

  private static func row(
    _ dated: DuitDatedItem, kind: String? = nil, hidesName: Bool, now: Date
  ) -> Row {
    let (item, next) = (dated.item, dated.next)
    let plainKind: String
    switch next.date.kind {
    case .opens: plainKind = "모집 시작"
    case .closes: plainKind = "마감"
    case .starts: plainKind = "행사"
    }
    let fullKind = next.date.kind == .closes ? (item.isEvent ? "모집 마감" : "채용 마감") : plainKind
    let label = kind ?? (hidesName ? plainKind : fullKind)
    var when = next.dayText
    if next.isOngoing { when = next.daysToEnd(now: now) == 0 ? "오늘까지" : "\(next.dayText)까지" }
    let time = next.isOngoing || next.timeText.isEmpty ? "" : " \(next.timeText)"
    return Row(
      id: item.id, isEvent: item.isEvent,
      title: hidesName ? "이름을 가린 \(plainKind == "모집 시작" ? "모집" : plainKind)" : item.title,
      daysLeft: next.daysLeft, isOngoing: next.isOngoing,
      day: next.isOngoing ? "진행 중" : DuitWidgetDay.relative(next.daysLeft),
      shortText: "\(label) · \(when)", text: "\(label) · \(when)\(time)",
      plainKind: plainKind, date: next.dayText, isDeadline: next.date.kind == .closes)
  }
}
