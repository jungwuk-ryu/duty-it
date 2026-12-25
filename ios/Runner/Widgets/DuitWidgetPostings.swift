import Foundation

/// Which postings a widget follows.
struct DuitJobConditions: Codable, Hashable, Sendable {
  /// Empty for the whole country.
  var regions: Set<String>
  /// Never empty.
  var facilities: Set<DuitFacility>

  init(regions: Set<String>, facilities: Set<DuitFacility>) {
    self.regions = regions
    self.facilities = facilities.isEmpty ? [.hospital] : facilities
  }

  private var orderedFacilities: [DuitFacility] {
    DuitFacility.allCases.filter(facilities.contains)
  }

  var key: String { "\(DuitRegions.join(regions))|\(facilityCodes)" }
  private var facilityCodes: String { orderedFacilities.map(\.rawValue).joined(separator: ",") }

  /// The one kind of employer it follows, if it is one.
  var facilityLabel: String? { facilities.count == 1 ? orderedFacilities[0].label : nil }
  var regionLabel: String { DuitRegions.label(regions) }

  func link(closing: Bool) -> URL {
    var parts = URLComponents()
    parts.scheme = "dutyit"
    parts.host = "jobs"
    parts.queryItems = [
      URLQueryItem(name: "region", value: DuitRegions.join(regions)),
      URLQueryItem(name: "facility", value: facilityCodes),
      URLQueryItem(name: "sort", value: closing ? "closing" : "latest"),
    ]
    return parts.url!
  }
}

/// A posting as the widgets keep it.
struct DuitWidgetPosting: Codable, Hashable, Sendable {
  let id: Int
  let title: String
  let organization: String
  let place: String
  let facility: DuitFacility
  /// Nil for a posting that names no last day.
  let deadline: Date?
  /// What it says instead, as "채용 시까지". Older versions did not keep it.
  let openEnd: String?
  let postedAt: Date?
  let createdAt: Date?

  /// Nil for a posting that is closed already.
  init?(json: Any?, now: Date) {
    guard let object = DuitJSON.object(json), let posting = DuitJobPosting(json: json),
      !posting.isClosed(now: now)
    else { return nil }
    let industry = DuitJSON.string(DuitJSON.object(object["company"])?["indTpCdNm"]) ?? ""
    id = posting.id
    title = DuitWidgetText.cleanTitle(posting.title, owner: posting.companyName)
    organization = DuitWidgetText.organization(posting.companyName)
    place = DuitWidgetText.place(posting.location)
    facility = DuitFacility.of(
      company: posting.companyName, title: posting.title, industry: industry)
    if let day = posting.deadlineDate(now: now) {
      // The server's date may have the time the source's lacks.
      let expiry = posting.expiresAt
      deadline =
        expiry.map { DuitTime.calendar.isDate($0, inSameDayAs: day) } == true ? expiry : day
    } else {
      deadline = nil
    }
    switch posting.deadline(now: now) {
    case .onHire: openEnd = "채용 시까지"
    case .ongoing: openEnd = "상시 채용"
    case .text(let text): openEnd = text
    case .on, .closed: openEnd = nil
    }
    postedAt = posting.postedAt
    createdAt = DuitTime.parse(object["createdAt"])
  }

  /// A source's older postings all arrive on the day it is first collected;
  /// only what went up within a week of arriving is news.
  private static let newsDays = 7

  func isNew(since: Date) -> Bool {
    guard let createdAt, createdAt > since else { return false }
    guard let postedAt else { return true }
    return DuitFormat.daysUntil(createdAt, now: postedAt) <= Self.newsDays
  }

  func isOpen(now: Date) -> Bool {
    deadline.map { now < DuitWidgetDate(kind: .closes, at: $0).passesAt } ?? true
  }
}

/// What one set of conditions last found.
struct DuitPostingsResult: Codable, Sendable {
  var loadedAt: Date
  /// What counts as new before the list is first seen: from three days
  /// before the widget came up.
  var baseline: Date
  /// Newest first, as the job list has them.
  var latest: [DuitWidgetPosting]
  /// By deadline, nearest first.
  var closing: [DuitWidgetPosting]

  static let baselineDays = 3
}

extension DuitPostingsResult {
  /// Since when postings are new to someone with [seen], and whether that
  /// is when they last saw the list.
  func since(_ seen: [DuitJobsSeen], _ conditions: DuitJobConditions) -> (at: Date, wasSeen: Bool) {
    guard let last = seen.filter({ $0.covers(conditions) }).map(\.at).max(), last > baseline else {
      return (baseline, false)
    }
    return (last, true)
  }

  func new(since: Date, now: Date) -> [DuitWidgetPosting] {
    latest.filter { $0.isOpen(now: now) && $0.isNew(since: since) }
  }
}

// MARK: - When to load

/// When the new-postings widget asks the server: in the morning, and on
/// weekdays soon after the server has collected postings at noon, three and
/// six, each phone a little apart from the next.
enum DuitPostingSlots {
  private static let spread = 20 * 60

  private static func slots(on day: Date, offset: Int) -> [Date] {
    let calendar = DuitTime.calendar
    let start = calendar.startOfDay(for: day)
    let isWeekend = [1, 7].contains(calendar.component(.weekday, from: day))
    let minutes = isWeekend ? [8 * 60] : [7 * 60 + 10, 12 * 60 + 5, 15 * 60 + 5, 18 * 60 + 5]
    return minutes.map { start.addingTimeInterval(TimeInterval($0 * 60 + offset % spread)) }
  }

  static func next(after now: Date, offset: Int) -> Date {
    (0...1).lazy.flatMap { slots(on: DuitWidgetDay.midnight(now, plus: $0), offset: offset) }
      .first { $0 > now } ?? now.addingTimeInterval(6 * 3600)
  }

  static func last(before now: Date, offset: Int) -> Date {
    [-1, 0].flatMap { slots(on: DuitWidgetDay.midnight(now, plus: $0), offset: offset) }
      .last { $0 <= now } ?? now
  }
}

// MARK: - What to show

/// What the new-postings widget shows at one moment.
struct DuitPostingsFace: Hashable, Sendable {
  enum Lead: Hashable, Sendable {
    /// New postings, and how many; "30+" past thirty.
    case new(count: String)
    /// No new one, so those that close next.
    case closing
    case notice(title: String, text: String)
  }

  struct Row: Hashable, Sendable {
    let id: Int
    let title: String
    /// Where, for the small size: the workplace's name.
    let name: String
    let place: String
    /// "12.31까지", or "채용 시까지" for one without a last day.
    let until: String
    let daysLeft: Int?
    let date: String

    var day: String { daysLeft.map(DuitWidgetDay.relative) ?? "" }
    var isSoon: Bool { daysLeft.map { $0 <= 3 } ?? false }
    var link: URL { URL(string: "dutyit://jobs/\(id)")! }
  }

  var lead: Lead
  /// "수도권 병원·의원 새 공고".
  var header: String
  /// The same where there is less room, without the region.
  var shortHeader: String
  var region: String
  /// "일요일에 본 뒤", or how old it is.
  var note: String
  var rows: [Row]
  /// The new posting that closes first, and how many more there are.
  var nearest = ""
  var link: URL

  static let maxRows = 3
  static let maxCount = 30

  static func of(
    _ result: DuitPostingsResult, conditions: DuitJobConditions, seen: [DuitJobsSeen],
    hidesNames: Bool, now: Date
  ) -> DuitPostingsFace {
    let since = result.since(seen, conditions)
    let region = conditions.regionLabel
    let age = -DuitFormat.daysUntil(result.loadedAt, now: now)
    let kind = conditions.facilityLabel.map { "\($0) " } ?? ""

    let new = result.new(since: since.at, now: now)
    if !new.isEmpty {
      let rows = new.map { row($0, hidesName: hidesNames, now: now) }
      let nearest = rows.min { ($0.daysLeft ?? .max) < ($1.daysLeft ?? .max) }!
      return DuitPostingsFace(
        lead: .new(count: new.count > maxCount ? "\(maxCount)+" : "\(new.count)"),
        header: "\(region) \(kind)새 공고", shortHeader: "\(kind)새 공고", region: region,
        note: age >= 2 ? "\(age)일 전 기준" : sinceText(since.at, wasSeen: since.wasSeen, now: now),
        rows: Array(rows.prefix(maxRows)),
        nearest: summary(nearest.name, of: new.count),
        link: conditions.link(closing: false))
    }

    let closing = result.closing.filter { $0.deadline != nil && $0.isOpen(now: now) }
    if closing.isEmpty {
      let latest = result.latest.filter { $0.isOpen(now: now) }
      guard !latest.isEmpty else {
        return notice(
          conditions, title: "이 조건에 열린 공고가 없어요", text: "위젯을 길게 눌러 지역을 바꿔 보세요")
      }
      return DuitPostingsFace(
        lead: .closing, header: "\(region) \(kind)공고", shortHeader: "\(kind)공고", region: region,
        note: "새 공고 없음",
        rows: latest.prefix(maxRows).map { row($0, hidesName: hidesNames, now: now) },
        link: conditions.link(closing: false))
    }
    return DuitPostingsFace(
      lead: .closing, header: "마감이 가까운 \(region) \(kind.isEmpty ? "공고" : kind)"
        .trimmingCharacters(in: .whitespaces),
      shortHeader: "마감이 가까운 공고", region: region,
      note: age >= 2 ? "\(age)일 전 기준" : "새 공고 없음",
      rows: closing.prefix(maxRows).map { row($0, hidesName: hidesNames, now: now) },
      link: conditions.link(closing: true))
  }

  static func notice(_ conditions: DuitJobConditions?, title: String, text: String)
    -> DuitPostingsFace
  {
    let kind = conditions?.facilityLabel.map { "\($0) " } ?? ""
    let region = conditions?.regionLabel ?? ""
    return DuitPostingsFace(
      lead: .notice(title: title, text: text),
      header: region.isEmpty ? "새 공고" : "\(region) \(kind)새 공고",
      shortHeader: "\(kind)새 공고", region: region, note: "", rows: [],
      link: conditions?.link(closing: false) ?? DuitScheduleFace.homeLink)
  }

  private static func summary(_ name: String, of count: Int) -> String {
    if count == 1 { return name }
    // Past the most it counts, how many more there are is not known.
    return count > maxCount ? "\(name) 등" : "\(name) 외 \(count - 1)건"
  }

  /// "일요일에 본 뒤": since when they are new.
  static func sinceText(_ since: Date, wasSeen: Bool, now: Date) -> String {
    let days = -DuitFormat.daysUntil(since, now: now)
    guard wasSeen else { return "\(DuitWidgetDay.short(since))부터" }
    switch days {
    case ...0: return "오늘 본 뒤"
    case 1: return "어제 본 뒤"
    case 2...6: return "\(DuitWidgetDay.weekday(since))요일에 본 뒤"
    default: return "\(DuitWidgetDay.short(since)) 이후"
    }
  }

  private static func row(_ posting: DuitWidgetPosting, hidesName: Bool, now: Date) -> Row {
    let plain = [posting.place, posting.facility.label].filter { !$0.isEmpty }
      .joined(separator: " ")
    let name = posting.organization.isEmpty ? posting.title : posting.organization
    return Row(
      id: posting.id, title: hidesName ? plain : posting.title,
      name: hidesName ? plain : name,
      place: hidesName
        ? "" : [posting.organization, posting.place].filter { !$0.isEmpty }.joined(separator: " · "),
      until: posting.deadline.map { "\(DuitWidgetDay.short($0))까지" } ?? posting.openEnd ?? "",
      daysLeft: posting.deadline.map { DuitFormat.daysUntil($0, now: now) },
      date: posting.deadline.map(DuitWidgetDay.day) ?? "")
  }
}
