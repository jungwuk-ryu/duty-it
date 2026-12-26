import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Settings

/// A region, or an area people commute within, for a widget to follow.
struct DuitRegionChoice: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "지역"
  static let defaultQuery = DuitRegionQuery()

  private static let nationwide = "ALL"

  /// The regions' codes.
  let id: String

  init(_ regions: Set<String>) {
    let codes = DuitRegions.join(regions)
    id = codes.isEmpty ? Self.nationwide : codes
  }

  init(id: String) { self.init(DuitRegions.parse(id)) }

  var regions: Set<String> { DuitRegions.parse(id) }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(DuitRegions.label(regions))")
  }
}

struct DuitRegionQuery: EntityQuery {
  /// What the app's job list is filtered by.
  private static var appRegions: Set<String> { DuitWidgetStore.shared.settings.jobRegions }

  func entities(for identifiers: [String]) async throws -> [DuitRegionChoice] {
    identifiers.map { DuitRegionChoice(id: $0) }
  }

  func suggestedEntities() async throws -> [DuitRegionChoice] {
    let own = Self.appRegions
    let listed = DuitRegions.choices
    return (listed.contains(own) ? listed : [own] + listed).map { DuitRegionChoice($0) }
  }

  func defaultResult() async -> DuitRegionChoice? { DuitRegionChoice(Self.appRegions) }
}

struct DuitNewJobsIntent: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "새 공고"
  static let description = IntentDescription("어떤 공고를 셀지 골라요.")
  static let isDiscoverable = false

  @Parameter(title: "지역")
  var region: DuitRegionChoice?

  @Parameter(title: "병원·의원", default: true)
  var hospitals: Bool

  @Parameter(title: "요양병원", default: false)
  var careHospitals: Bool

  @Parameter(title: "요양원·복지시설", default: false)
  var careFacilities: Bool

  /// Nothing switched on counts as hospitals.
  func conditions(_ settings: DuitWidgetSettings) -> DuitJobConditions {
    var facilities = Set<DuitFacility>()
    if hospitals { facilities.insert(.hospital) }
    if careHospitals { facilities.insert(.careHospital) }
    if careFacilities { facilities.insert(.careFacility) }
    return DuitJobConditions(
      regions: region?.regions ?? settings.jobRegions, facilities: facilities)
  }
}

// MARK: - Timeline

struct DuitNewJobsEntry: TimelineEntry {
  let date: Date
  let face: DuitPostingsFace
  let plainFace: DuitPostingsFace

  init(date: Date, face: DuitPostingsFace, plainFace: DuitPostingsFace? = nil) {
    self.date = date
    self.face = face
    self.plainFace = plainFace ?? face
  }

  /// For the widget gallery, before anything has loaded.
  static func sample(_ conditions: DuitJobConditions, at now: Date) -> DuitNewJobsEntry {
    func row(_ id: Int, _ title: String, _ name: String, _ place: String, days: Int) -> DuitPostingsFace.Row
    {
      let day = DuitWidgetDay.midnight(now, plus: days)
      return DuitPostingsFace.Row(
        id: id, title: title, name: name, place: "\(name) · \(place)",
        until: "\(DuitWidgetDay.short(day))까지", daysLeft: days, date: DuitWidgetDay.day(day))
    }
    let kind = conditions.facilityLabel.map { "\($0) " } ?? ""
    return DuitNewJobsEntry(
      date: now,
      face: DuitPostingsFace(
        lead: .new(count: "5"), header: "\(conditions.regionLabel) \(kind)새 공고",
        shortHeader: "\(kind)새 공고", region: conditions.regionLabel, note: "어제 본 뒤",
        rows: [
          row(1, "병동 간호사 모집", "무지개병원", "서울 종로구", days: 12),
          row(2, "수술실 경력 간호사 채용", "푸른숲병원", "경기 수원시", days: 8),
          row(3, "외래 간호사 모집", "햇살의원", "인천 남동구", days: 15),
        ],
        nearest: "푸른숲병원 외 4건", link: conditions.link(closing: false)))
  }
}

struct DuitNewJobsProvider: AppIntentTimelineProvider {
  private static let days = 3

  private let store = DuitWidgetStore.shared

  func placeholder(in context: Context) -> DuitNewJobsEntry {
    .sample(DuitJobConditions(regions: [], facilities: [.hospital]), at: Date())
  }

  func snapshot(for intent: DuitNewJobsIntent, in context: Context) async -> DuitNewJobsEntry {
    let now = Date()
    let settings = store.settings
    let conditions = intent.conditions(settings)
    let kept = store.read([String: DuitPostingsResult].self, .postings)?[conditions.key]
    guard let kept else { return .sample(conditions, at: now) }
    return entry(kept, conditions, settings, at: now)
  }

  func timeline(for intent: DuitNewJobsIntent, in context: Context) async -> Timeline<
    DuitNewJobsEntry
  > {
    let now = Date()
    switch store.content(.settings) {
    case .sealed:
      return notice("잠금을 풀면 새 공고가 보여요", "", nil, at: now, retryAfter: 15 * 60)
    case .missing:
      return notice(
        "앱을 한 번 열면 새 공고가 보여요", "지역과 기관 유형에 맞춰 세어 드려요", nil, at: now,
        retryAfter: 12 * 3600)
    case .found: break
    }

    let settings = store.settings
    let conditions = intent.conditions(settings)
    let offset = Self.offset
    let result = await DuitWidgetLoader.shared.postings(
      conditions, seen: store.seen, offset: offset, now: now)
    guard let result else {
      return notice(
        "새 공고를 불러오지 못했어요", "잠시 뒤에 다시 확인할게요", conditions, at: now, retryAfter: 30 * 60)
    }
    var next = DuitPostingSlots.next(after: now, offset: offset)
    if result.loadedAt < DuitPostingSlots.last(before: now, offset: offset) {
      next = min(next, now.addingTimeInterval(30 * 60))  // What it has is from before.
    }
    let closings = (result.latest + result.closing).compactMap(\.deadline).map {
      DuitWidgetDate(kind: .closes, at: $0).passesAt
    }
    // Name hiding may have changed while the postings were loading.
    let currentSettings = store.settings
    let entries = DuitWidgetDay.moments(from: now, days: Self.days, changes: closings).map {
      entry(result, conditions, currentSettings, at: $0)
    }
    return Timeline(entries: entries, policy: .after(next))
  }

  private func entry(
    _ result: DuitPostingsResult, _ conditions: DuitJobConditions, _ settings: DuitWidgetSettings,
    at date: Date
  ) -> DuitNewJobsEntry {
    let seen = store.seen
    return DuitNewJobsEntry(
      date: date,
      face: .of(result, conditions: conditions, seen: seen, hidesNames: settings.hidesNames, now: date),
      plainFace: .of(result, conditions: conditions, seen: seen, hidesNames: true, now: date))
  }

  private func notice(
    _ title: String, _ text: String, _ conditions: DuitJobConditions?, at now: Date,
    retryAfter: TimeInterval
  ) -> Timeline<DuitNewJobsEntry> {
    Timeline(
      entries: [DuitNewJobsEntry(date: now, face: .notice(conditions, title: title, text: text))],
      policy: .after(now.addingTimeInterval(retryAfter)))
  }

  /// How far after a round hour this phone asks, so that not all ask at
  /// once.
  private static let offset: Int = {
    let key = "postingOffset"
    let defaults = UserDefaults(suiteName: DuitWidgetStore.appGroup)
    if let kept = defaults?.object(forKey: key) as? Int { return kept }
    let picked = Int.random(in: 0..<1200)
    defaults?.set(picked, forKey: key)
    return picked
  }()
}

// MARK: - Views

struct DuitNewJobsView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.self) private var environment

  let entry: DuitNewJobsEntry

  var body: some View {
    let face = environment.duitIsOffHomeScreen ? entry.plainFace : entry.face
    Group {
      if case .notice(let title, let text) = face.lead {
        DuitWidgetNotice(
          header: family == .systemMedium ? face.header : face.shortHeader, title: title, text: text
        )
        .widgetURL(face.link.from("new_jobs_\(family == .systemMedium ? "medium" : "small")"))
      } else if family == .systemMedium {
        DuitNewJobsMedium(face: face)
      } else {
        DuitNewJobsSmall(face: face)
      }
    }
    .containerBackground(DuitWidgetColor.surface, for: .widget)
  }
}

private struct DuitNewJobsSmall: View {
  let face: DuitPostingsFace

  var body: some View {
    if case .new(let count) = face.lead {
      DuitWidgetSmall(
        header: face.shortHeader, figure: count, unit: "건", isAccented: true,
        caption: "\(face.region) · \(face.note)", title: face.nearest, ink: .normal,
        spoken: "\(face.region) \(face.shortHeader) \(count)건, \(face.note), \(face.nearest)"
      )
      .widgetURL(face.link.from("new_jobs_small"))
    } else if let row = face.rows.first {
      DuitWidgetSmall(
        header: face.shortHeader, figure: row.daysLeft == nil ? "열림" : row.day,
        isAccented: row.isSoon,
        caption: row.daysLeft == nil ? row.until : "채용 마감 · \(row.date)", title: row.name,
        ink: .normal,
        spoken: "\(face.region) \(face.shortHeader), \(row.name), \(row.spoken)"
      )
      .widgetURL(row.link.from("new_jobs_small"))
    }
  }
}

private struct DuitNewJobsMedium: View {
  private static let source = "new_jobs_medium"

  let face: DuitPostingsFace

  private var count: String {
    if case .new(let count) = face.lead { return count }
    return ""
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Link(destination: face.link.from(Self.source)) {
        DuitWidgetHeader(title: face.header, count: count, note: face.note, ink: .normal)
      }
      Spacer(minLength: 5).frame(maxHeight: 9)
      DuitWidgetRows(count: face.rows.count) { index in
        let row = face.rows[index]
        Link(destination: row.link.from(Self.source)) {
          DuitWidgetRow(
            day: count.isEmpty ? row.day : "", isSoon: row.isSoon, title: row.title,
            text: count.isEmpty && row.daysLeft != nil && !row.place.isEmpty
              ? row.place : [row.place, row.until].filter { !$0.isEmpty }.joined(separator: " · "),
            spoken: "\(row.title), \(row.place), \(row.spoken)")
        }
      }
      Spacer(minLength: 0)
    }
    .duitWidgetBody()
    .widgetURL(face.link.from(Self.source))
  }
}

extension DuitPostingsFace.Row {
  fileprivate var spoken: String {
    daysLeft.map { "\(until), \(DuitSpoken.day($0))" } ?? until
  }
}

struct DuitNewJobsWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: DuitWidgetKind.newJobs, intent: DuitNewJobsIntent.self, provider: DuitNewJobsProvider()
    ) {
      DuitNewJobsView(entry: $0)
    }
    .configurationDisplayName("새 공고")
    .description("채용 목록을 마지막으로 본 뒤 올라온 공고를 세어요.")
    .supportedFamilies([.systemSmall, .systemMedium])
    .contentMarginsDisabled()
    .duitKeptOnHomeScreen([.systemSmall, .systemMedium])
  }
}
