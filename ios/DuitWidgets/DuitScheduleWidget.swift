import SwiftUI
import WidgetKit

struct DuitScheduleEntry: TimelineEntry {
  let date: Date
  let face: DuitScheduleFace
  /// The same without names.
  let plainFace: DuitScheduleFace

  init(date: Date, face: DuitScheduleFace, plainFace: DuitScheduleFace? = nil) {
    self.date = date
    self.face = face
    self.plainFace = plainFace ?? face
  }

  init(_ file: DuitScheduleFile, events: DuitWeekEvents?, hidesNames: Bool, at date: Date) {
    self.init(
      date: date,
      face: .of(file, events: events, hidesNames: hidesNames, now: date),
      plainFace: .of(file, events: events, hidesNames: true, now: date))
  }

  /// For the widget gallery, before there is a bookmark to show.
  static func sample(at now: Date) -> DuitScheduleEntry {
    func item(_ id: Int, _ title: String, isEvent: Bool, days: Int, hour: Int = 0) -> DuitScheduleItem {
      let at = DuitWidgetDay.midnight(now, plus: days).addingTimeInterval(TimeInterval(hour * 3600))
      return DuitScheduleItem(
        isEvent: isEvent, id: id, title: title,
        dates: [DuitWidgetDate(kind: isEvent ? .starts : .closes, at: at)])
    }
    let file = DuitScheduleFile(
      savedAt: now, isSignedIn: true, hasPast: false, isCut: false,
      items: [
        item(1, "병동 간호사 모집", isEvent: false, days: 2),
        item(2, "간호학회 학술대회", isEvent: true, days: 5, hour: 14),
        item(3, "수술실 경력 간호사 모집", isEvent: false, days: 9),
      ])
    return DuitScheduleEntry(file, events: nil, hidesNames: false, at: now)
  }
}

struct DuitScheduleProvider: TimelineProvider {
  /// A timeline reaches this far, so that the days stay right even if
  /// nothing wakes the widget for a week.
  private static let days = 7

  private let store = DuitWidgetStore.shared

  func placeholder(in context: Context) -> DuitScheduleEntry { .sample(at: Date()) }

  func getSnapshot(in context: Context, completion: @escaping @Sendable (DuitScheduleEntry) -> Void)
  {
    let now = Date()
    if let file = DuitScheduleFile(json: store.json(.schedule)),
      !file.dated(now: now).isEmpty || !context.isPreview
    {
      let events = store.read(DuitWeekEvents.self, .events)
      completion(
        DuitScheduleEntry(file, events: events, hidesNames: store.settings.hidesNames, at: now))
    } else {
      completion(context.isPreview ? .sample(at: now) : unread(at: now))
    }
  }

  func getTimeline(
    in context: Context, completion: @escaping @Sendable (Timeline<DuitScheduleEntry>) -> Void
  ) {
    Task { completion(await timeline(now: Date())) }
  }

  /// Why there is nothing from the app to show.
  private func unread(at now: Date) -> DuitScheduleEntry {
    if case .sealed = store.content(.schedule) {
      return DuitScheduleEntry(date: now, face: .sealed)
    }
    return DuitScheduleEntry(date: now, face: .unopened)
  }

  private func timeline(now: Date) async -> Timeline<DuitScheduleEntry> {
    guard var file = DuitScheduleFile(json: store.json(.schedule)) else {
      // The app reloads the widget when it opens; unlocking does not.
      let entry = unread(at: now)
      let wait: TimeInterval = entry.face == .sealed ? 15 * 60 : 12 * 3600
      return Timeline(entries: [entry], policy: .after(now.addingTimeInterval(wait)))
    }

    var changes = file.changes
    var events: DuitWeekEvents?
    var next = DuitWidgetDay.midnight(now, plus: Self.days)
    let moments = DuitWidgetDay.moments(from: now, days: Self.days, changes: changes)
    // Someone with no date of their own sees what happens this week.
    if let runsOut = moments.first(where: { file.dated(now: $0).isEmpty }) {
      events = await DuitWidgetLoader.shared.weekEvents(now: now)
      // Signing out replaces the schedule while the network request is
      // pending. Never finish an older timeline with that account's items.
      guard let current = DuitScheduleFile(json: store.json(.schedule)) else {
        return Timeline(entries: [unread(at: now)], policy: .after(now.addingTimeInterval(900)))
      }
      file = current
      changes = current.changes + (events?.changes ?? [])
      let morning = DuitWidgetDay.midnight(now, plus: 1).addingTimeInterval(6 * 3600)
      if events?.isFresh(now: now) != true {
        next = now.addingTimeInterval(3600)
      } else {
        next = max(runsOut, morning)
      }
    }
    let hidesNames = store.settings.hidesNames
    let entries = DuitWidgetDay.moments(from: now, days: Self.days, changes: changes).map {
      DuitScheduleEntry(file, events: events, hidesNames: hidesNames, at: $0)
    }
    return Timeline(entries: entries, policy: .after(next))
  }
}

// MARK: - Views

struct DuitScheduleView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.self) private var environment

  let entry: DuitScheduleEntry

  private var face: DuitScheduleFace {
    environment.duitIsOffHomeScreen ? entry.plainFace : entry.face
  }

  var body: some View {
    switch family {
    case .accessoryCircular: DuitScheduleCircular(face: entry.plainFace)
    case .accessoryRectangular: DuitScheduleRectangular(face: entry.plainFace)
    case .systemMedium: DuitScheduleMedium(face: face)
    default: DuitScheduleSmall(face: face)
    }
  }
}

private struct DuitScheduleSmall: View {
  let face: DuitScheduleFace

  /// A notice about postings without a deadline stands alone; any other
  /// gives way to the event it goes with.
  private var row: DuitScheduleFace.Row? {
    if case .notice = face.lead, face.undated > 0 { return nil }
    return face.rows.first
  }

  private var isBookmark: Bool { face.lead == .bookmarks }
  private var isDue: Bool { isBookmark && row?.isDueToday == true }

  var body: some View {
    Group {
      if let row {
        DuitWidgetSmall(
          header: face.eventHeader.isEmpty ? face.header : face.eventHeader,
          note: isBookmark ? face.note : "",
          figure: row.day, isAccented: row.isSoon,
          caption: isBookmark ? row.shortText : "\(row.plainKind) · \(row.date)", title: row.title,
          hidesTitleWhenLocked: isBookmark, ink: isDue ? .due : .normal,
          spoken: "\(isBookmark ? "내 일정 \(face.note)" : face.header), \(row.spoken)")
      } else if case .notice(let title, let text) = face.lead {
        DuitWidgetNotice(header: face.header, title: title, text: text)
      }
    }
    .widgetURL((row?.link ?? face.link).from("schedule_small"))
    .containerBackground(isDue ? DuitWidgetColor.due : DuitWidgetColor.surface, for: .widget)
  }
}

private struct DuitScheduleMedium: View {
  private static let source = "schedule_medium"

  let face: DuitScheduleFace

  private var notice: (title: String, text: String)? {
    if case .notice(let title, let text) = face.lead { return (title, text) }
    return nil
  }

  /// Postings without a deadline take a row only where one is free.
  private var showsUndated: Bool {
    notice == nil && face.undated > 0 && face.rows.count < DuitScheduleFace.maxRows
  }

  var body: some View {
    Group {
      if let notice, face.rows.isEmpty {
        DuitWidgetNotice(header: face.header, title: notice.title, text: notice.text)
      } else {
        rows
      }
    }
    .widgetURL(face.link.from(Self.source))
    .containerBackground(DuitWidgetColor.surface, for: .widget)
  }

  private var rows: some View {
    VStack(alignment: .leading, spacing: 0) {
      Link(destination: face.link.from(Self.source)) {
        DuitWidgetHeader(title: face.header, note: face.note, ink: .normal)
      }
      Spacer(minLength: 5).frame(maxHeight: 9)
      if let notice {
        Link(destination: face.link.from(Self.source)) {
          DuitWidgetRow(
            title: notice.title, text: notice.text, hidesTitleWhenLocked: false,
            spoken: "\(notice.title), \(notice.text)")
        }
        .padding(.bottom, 3)
      }
      DuitWidgetRows(count: face.rows.count + (showsUndated ? 1 : 0)) { index in
        if index < face.rows.count {
          let row = face.rows[index]
          Link(destination: row.link.from(Self.source)) {
            DuitWidgetRow(
              day: row.day, isSoon: row.isSoon, title: row.title, text: row.text,
              hidesTitleWhenLocked: face.lead == .bookmarks, spoken: row.spoken)
          }
        } else {
          Link(destination: DuitScheduleFace.undatedLink.from(Self.source)) {
            DuitWidgetRow(
              title: "마감일 없는 공고 \(face.undated)건", text: "아직 열려 있는지 확인하기",
              hidesTitleWhenLocked: false, spoken: "마감일 없는 공고 \(face.undated)건, 아직 열려 있는지 확인하기")
          }
        }
      }
      Spacer(minLength: 0)
    }
    .duitWidgetBody()
  }
}

/// The lock screen shows no name, nor that anyone is looking for a job.
private struct DuitScheduleRectangular: View {
  let face: DuitScheduleFace

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      if face.lead == .bookmarks, let first = face.rows.first {
        Text("\(first.plainKind) \(first.day)").font(.headline).widgetAccentable()
        Text(first.isOngoing ? "\(first.date)까지" : first.date).font(.subheadline)
        if face.rows.count > 1 {
          let second = face.rows[1]
          Text("다음 \(second.isOngoing ? second.day : second.date) \(second.plainKind)")
            .font(.subheadline).foregroundStyle(.secondary)
        }
      } else {
        Text("내 일정").font(.headline).widgetAccentable()
        switch face {
        case .sealed: Text("잠금을 풀면 보여요").font(.subheadline)
        case .unopened: Text("앱을 한 번 열면 보여요").font(.subheadline)
        default: Text("다가오는 날짜가 없어요").font(.subheadline)
        }
      }
    }
    .lineLimit(1).minimumScaleFactor(0.75)
    .frame(maxWidth: .infinity, alignment: .leading)
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .widgetURL(face.lockLink)
    .containerBackground(.clear, for: .widget)
  }
}

private struct DuitScheduleCircular: View {
  let face: DuitScheduleFace

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      if face.lead == .bookmarks, let first = face.rows.first {
        VStack(spacing: -1) {
          Text(first.plainKind).font(.system(size: 11, weight: .medium))
          Text(first.day).font(.system(size: 17, weight: .heavy)).widgetAccentable()
        }
        .lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(first.plainKind) \(first.spokenDay)")
      } else {
        Image(systemName: "calendar").font(.system(size: 22, weight: .semibold))
          .accessibilityLabel("내 일정")
      }
    }
    .widgetURL(face.lockLink)
    .containerBackground(.clear, for: .widget)
  }
}

extension DuitScheduleFace {
  fileprivate var lockLink: URL {
    let shown = lead == .bookmarks ? rows.first?.link : nil
    return (shown ?? link).from("schedule_lock")
  }
}

extension DuitScheduleFace.Row {
  fileprivate var spokenDay: String { isOngoing ? "진행 중" : DuitSpoken.day(daysLeft) }
  fileprivate var spoken: String { "\(title), \(text), \(spokenDay)" }
}

struct DuitScheduleWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: DuitWidgetKind.schedule, provider: DuitScheduleProvider()) {
      DuitScheduleView(entry: $0)
    }
    .configurationDisplayName("내 일정")
    .description("북마크한 행사와 공고가 며칠 남았는지 보여요.")
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    .contentMarginsDisabled()
    .duitKeptOnHomeScreen([.systemSmall, .systemMedium])
  }
}
