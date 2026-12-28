import AppIntents
import SwiftUI
import WidgetKit

struct DuitDutyEntry: TimelineEntry {
  enum Source: Sendable {
    case file(DuitDutyFile)
    /// The phone has not been unlocked since it started.
    case sealed
    /// Nothing has come from the app yet.
    case unopened
  }

  let date: Date
  let source: Source
  /// Which month the large size is turned to.
  var offset = 0

  /// For the widget gallery, before there is a roster to show.
  static func sample(at now: Date) -> DuitDutyEntry {
    let calendar = DuitTime.calendar
    let sunday = DuitWidgetDay.midnight(now, plus: 1 - calendar.component(.weekday, from: now))
    let duties: [Character: (String, DuitDutyKind)] = [
      "D": ("데이", .day), "E": ("이브닝", .evening), "N": ("나이트", .night), "O": ("오프", .off),
    ]
    let pattern = Array("ODDEEOO" + "NNNOODD" + "DEEOONN" + "OODDDEO")
    let today = DuitWidgetDay.midnight(now, plus: 0)
    let days = (-42..<56).compactMap { index -> DuitDutyDay? in
      let letter = pattern[(index % pattern.count + pattern.count) % pattern.count]
      guard let duty = duties[letter] else { return nil }
      let day = DuitWidgetDay.midnight(sunday, plus: index)
      return DuitDutyDay(
        day: day, letter: String(letter), name: duty.0, kind: duty.1,
        isFree: duty.1 == .off && pattern[(index + 27 + 28 * 2) % 28] != "N")
    }
    let start = now.addingTimeInterval(3 * 3600 + 20 * 60)
    let next = DuitDutyDay(
      day: today, letter: "N", name: "나이트", kind: .night, start: start,
      end: start.addingTimeInterval(8 * 3600))
    return DuitDutyEntry(
      date: now,
      source: .file(
        DuitDutyFile(
          days: days.filter { $0.day != today } + [next],
          cards: [
            DuitDutyCard(
              title: "오늘 밤 나이트", detail: "23:00 – 07:00", label: "시작까지", line: "나이트 시작까지",
              to: start)
          ],
          notes: [:])))
  }
}

struct DuitDutyProvider: TimelineProvider {
  /// A timeline reaches this far, so that the widget stays right even if
  /// nothing wakes it for a week.
  private static let days = 7

  private let store = DuitWidgetStore.shared

  func placeholder(in context: Context) -> DuitDutyEntry { .sample(at: Date()) }

  func getSnapshot(in context: Context, completion: @escaping @Sendable (DuitDutyEntry) -> Void) {
    let now = Date()
    guard let file = DuitDutyFile(json: store.json(.duty)) else {
      return completion(context.isPreview ? .sample(at: now) : unread(at: now))
    }
    let isWorthALook = file.days.values.contains(where: \.isEntered) && !file.card(at: now).isEmpty
    completion(
      context.isPreview && !isWorthALook
        ? .sample(at: now) : DuitDutyEntry(date: now, source: .file(file)))
  }

  func getTimeline(
    in context: Context, completion: @escaping @Sendable (Timeline<DuitDutyEntry>) -> Void
  ) {
    let now = Date()
    guard let file = DuitDutyFile(json: store.json(.duty)) else {
      // The app reloads the widget when it opens; unlocking does not.
      let entry = unread(at: now)
      var wait: TimeInterval = 12 * 3600
      if case .sealed = entry.source { wait = 15 * 60 }
      return completion(
        Timeline(entries: [entry], policy: .after(now.addingTimeInterval(wait))))
    }
    // Grids change with the day alone. The others are cheap to draw often.
    let changes: [Date]
    switch context.family {
    case .systemSmall:
      changes = file.cards.map(\.from) + DuitDutySky.changes(from: now, days: Self.days)
    case .accessoryInline: changes = file.cards.map(\.from)
    case .accessoryCircular: changes = file.ringChanges
    default: changes = []
    }
    let page = store.read(DuitDutyPage.self, .dutyPage)
    let entries = DuitWidgetDay.moments(from: now, days: Self.days, changes: changes).map {
      DuitDutyEntry(date: $0, source: .file(file), offset: page?.offset(at: $0) ?? 0)
    }
    completion(
      Timeline(
        entries: entries, policy: .after(DuitWidgetDay.midnight(now, plus: Self.days))))
  }

  /// Why there is nothing from the app to show.
  private func unread(at now: Date) -> DuitDutyEntry {
    if case .sealed = store.content(.duty) { return DuitDutyEntry(date: now, source: .sealed) }
    return DuitDutyEntry(date: now, source: .unopened)
  }
}

/// Turns the large size to the month before or after. It comes back to this
/// month at midnight.
struct DuitDutyMonthIntent: AppIntent {
  static let title: LocalizedStringResource = "근무표 달 넘기기"
  static let isDiscoverable = false

  @Parameter(title: "달")
  var offset: Int

  init() {}
  init(offset: Int) { self.offset = offset }

  func perform() async throws -> some IntentResult {
    try DuitWidgetStore.shared.write(DuitDutyPage(offset: offset, day: Date()), .dutyPage)
    return .result()
  }
}

// MARK: - Views

struct DuitDutyView: View {
  @Environment(\.widgetFamily) private var family

  let entry: DuitDutyEntry

  private var file: DuitDutyFile? {
    if case .file(let file) = entry.source { return file }
    return nil
  }

  private var card: DuitDutyCard {
    switch entry.source {
    case .file(let file): return file.card(at: entry.date)
    case .sealed: return .sealed
    case .unopened: return .unopened
    }
  }

  var body: some View {
    switch family {
    case .accessoryInline: DuitDutyInline(card: card, now: entry.date)
    case .accessoryCircular: DuitDutyCircular(ring: file?.ring(at: entry.date))
    case .accessoryRectangular: DuitDutyRectangular(week: file?.week(at: entry.date), card: card)
    case .systemSmall: DuitDutySmall(card: card, now: entry.date)
    case .systemMedium: DuitDutyWeeks(file: file, card: card, now: entry.date)
    default: DuitDutyMonthView(file: file, card: card, now: entry.date, offset: entry.offset)
    }
  }
}

private struct DuitDutySmall: View {
  @Environment(\.widgetRenderingMode) private var mode
  @Environment(\.showsWidgetContainerBackground) private var hasBackground

  let card: DuitDutyCard
  let now: Date

  private var sky: DuitDutySky { .at(now) }

  /// Without the sky behind them, letters are on black or on the wallpaper.
  private var ink: Color {
    mode == .fullColor && hasBackground && sky.isLight ? Color(duit: 0x0F1A33) : .white
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(card.title).duitFont(17, .heavy).tracking(-0.4)
        .lineLimit(card.to == nil ? 2 : 1).minimumScaleFactor(0.75).widgetAccentable()
      Text(card.detail).duitFont(13, .semibold).monospacedDigit().opacity(0.86)
        .lineLimit(card.to == nil ? 2 : 1).minimumScaleFactor(0.75).padding(.top, 2)
      if let to = card.to {
        DuitCountdown(to: to, now: now).font(.system(size: 25, weight: .heavy)).tracking(-0.8)
          .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).padding(.top, 10)
        Text(card.label).duitFont(12, .semibold).opacity(0.86).lineLimit(1).padding(.top, 1)
      }
      Spacer(minLength: 0)
    }
    .foregroundStyle(ink)
    .padding(15)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .dynamicTypeSize(.medium ... .xLarge)
    .accessibilityElement(children: .combine)
    .widgetURL((card.isEmpty ? DuitDutyFile.addLink : DuitDutyFile.link).from("duty_small"))
    .containerBackground(for: .widget) { DuitDutySkyView(sky: sky) }
  }
}

/// This week and the next.
private struct DuitDutyWeeks: View {
  private static let source = "duty_medium"

  let file: DuitDutyFile?
  let card: DuitDutyCard
  let now: Date

  private var weeks: [[DuitDutyCell]] { file?.weeks(at: now, count: 2) ?? [] }

  var body: some View {
    Group {
      if let file, weeks.joined().contains(where: { $0.duty != nil }) {
        VStack(spacing: 4) {
          HStack(spacing: 8) {
            Text(file.weeksTitle(at: now, count: 2)).font(.system(size: 15, weight: .heavy))
              .foregroundStyle(DuitWidgetColor.text)
            Spacer(minLength: 0)
            Text(file.nextFree(at: now)).font(.system(size: 12.5, weight: .semibold)).duitMuted()
          }
          .lineLimit(1).padding(.horizontal, 3)
          DuitDutyGrid(weeks: weeks, source: Self.source)
        }
        .padding(.horizontal, 12).padding(.top, 13).padding(.bottom, 8)
        .widgetURL(DuitDutyFile.link.from(Self.source))
      } else {
        DuitDutyNotice(card: card, source: Self.source)
      }
    }
    .containerBackground(DuitWidgetColor.surface, for: .widget)
  }
}

private struct DuitDutyMonthView: View {
  private static let source = "duty_large"

  let file: DuitDutyFile?
  let card: DuitDutyCard
  let now: Date
  let offset: Int

  var body: some View {
    Group {
      if let file {
        month(file.month(at: now, offset: offset))
      } else {
        DuitDutyNotice(card: card, source: Self.source)
      }
    }
    .containerBackground(DuitWidgetColor.surface, for: .widget)
  }

  private func month(_ month: DuitDutyMonth) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 6) {
        Text(month.title).font(.system(size: 20, weight: .heavy))
          .foregroundStyle(DuitWidgetColor.text)
        Spacer(minLength: 0)
        Text(month.note).font(.system(size: 13, weight: .semibold)).duitMuted()
        turn(to: month.offset - 1, "chevron.left", "이전 달", isOn: month.hasPrevious)
        turn(to: month.offset + 1, "chevron.right", "다음 달", isOn: month.hasNext)
      }
      .lineLimit(1).padding(.leading, 3).padding(.bottom, 7)
      weekdays.padding(.bottom, 4)
      if month.isEmpty {
        // The dates give way to the words in the middle of them.
        DuitDutyGrid(weeks: month.weeks, source: Self.source)
          .mask {
            LinearGradient(
              stops: [(0, 0.45), (0.3, 0), (0.7, 0), (1, 0.45)].map {
                .init(color: .black.opacity($0.1), location: $0.0)
              },
              startPoint: .top, endPoint: .bottom)
          }
          .overlay { empty(month) }
      } else {
        DuitDutyGrid(weeks: month.weeks, source: Self.source)
      }
    }
    .padding(.horizontal, 13).padding(.top, 13).padding(.bottom, 9)
    .widgetURL(DuitDutyFile.link.from(Self.source))
  }

  private func turn(to offset: Int, _ image: String, _ name: String, isOn: Bool) -> some View {
    Button(intent: DuitDutyMonthIntent(offset: offset)) {
      Image(systemName: image).font(.system(size: 13, weight: .heavy))
        .foregroundStyle(DuitWidgetColor.text)
        .frame(width: 30, height: 30)
        .modifier(DuitDutyButtonFill(color: DuitDutyColor.button, radius: 11))
        .contentShape(.rect)
    }
    .buttonStyle(.plain).disabled(!isOn).opacity(isOn ? 1 : 0.35)
    .accessibilityLabel(name)
  }

  private var weekdays: some View {
    HStack(spacing: 0) {
      ForEach(Array("일월화수목금토".enumerated()), id: \.offset) { index, name in
        Text(String(name)).font(.system(size: 11, weight: .bold))
          .foregroundStyle(
            index == 0
              ? DuitDutyColor.sunday
              : index == 6 ? DuitDutyColor.saturday : DuitWidgetColor.muted
          )
          .frame(maxWidth: .infinity)
      }
    }
    .accessibilityHidden(true)
  }

  private func empty(_ month: DuitDutyMonth) -> some View {
    VStack(spacing: 10) {
      Text("\(month.title) 근무표가 아직 없어요").font(.system(size: 15, weight: .bold))
        .foregroundStyle(DuitWidgetColor.text)
      Link(destination: DuitDutyFile.link(to: month.first, adds: true).from(Self.source)) {
        Text("근무표 넣기").font(.system(size: 14, weight: .bold))
          .foregroundStyle(.white).padding(.horizontal, 18).frame(height: 40)
          .modifier(DuitDutyButtonFill(color: DuitDutyColor.today, radius: 14))
      }
    }
  }
}

/// A sentence where there is no roster to draw.
private struct DuitDutyNotice: View {
  let card: DuitDutyCard
  let source: String

  var body: some View {
    DuitWidgetNotice(header: "내 근무", title: card.title, text: card.detail)
      .widgetURL((card.isEmpty ? DuitDutyFile.addLink : DuitDutyFile.link).from(source))
  }
}

/// Weeks of days with their duties, each day leading to itself in the app.
private struct DuitDutyGrid: View {
  let weeks: [[DuitDutyCell]]
  let source: String

  var body: some View {
    GeometryReader { space in
      let height = space.size.height / CGFloat(max(weeks.count, 1))
      VStack(spacing: 0) {
        ForEach(weeks, id: \.first?.day) { week in
          DuitDutyRow(cells: week, height: height, source: source)
        }
      }
    }
  }
}

private struct DuitDutyRow: View {
  let cells: [DuitDutyCell]
  let height: CGFloat
  let source: String

  private var dateHeight: CGFloat { height < 50 ? 14 : height < 70 ? 16 : 19 }
  private var barHeight: CGFloat { min(30, max(17, height * 0.43)) }

  /// Where each bar starts, and how many days it covers.
  private var bars: [(start: Int, count: Int)] {
    cells.indices.filter { cells[$0].duty != nil && !cells[$0].joinsPrevious }.map { start in
      var end = start
      while end < cells.count - 1, cells[end].joinsNext { end += 1 }
      return (start, end - start + 1)
    }
  }

  var body: some View {
    GeometryReader { space in
      let width = space.size.width / CGFloat(max(cells.count, 1))
      ZStack(alignment: .topLeading) {
        ForEach(bars, id: \.start) { bar in
          DuitDutyFill(kind: cells[bar.start].duty?.kind ?? .unknown)
            .frame(width: width * CGFloat(bar.count) - 3, height: barHeight)
            .opacity(cells[bar.start].isFaded ? 0.4 : 1)
            .offset(x: width * CGFloat(bar.start) + 1.5, y: dateHeight + 1)
        }
        HStack(spacing: 0) {
          ForEach(cells, id: \.day) { cell in
            Link(destination: DuitDutyFile.link(to: cell.day).from(source)) { day(cell) }
              .accessibilityLabel(cell.spoken)
          }
        }
      }
    }
    .frame(height: height)
  }

  private func day(_ cell: DuitDutyCell) -> some View {
    VStack(spacing: 1) {
      Text("\(cell.number)")
        .font(.system(size: dateHeight < 16 ? 11 : dateHeight < 19 ? 11.5 : 13, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(
          cell.isToday
            ? .white
            : cell.isRed
              ? DuitDutyColor.sunday
              : cell.isSaturday ? DuitDutyColor.saturday : DuitWidgetColor.text
        )
        .frame(minWidth: 21).frame(height: dateHeight)
        .background {
          if cell.isToday { DuitDutyToday() }
        }
        .opacity(cell.isFaded ? 0.4 : 1)
      ZStack {
        if let duty = cell.duty {
          DuitDutyLetter(letter: duty.letter, size: barHeight * 0.6)
            .foregroundStyle(DuitDutyTone.of(duty.kind).ink)
            .opacity(cell.isFaded ? 0.5 : 1)
        }
      }
      .frame(height: barHeight)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity)
    .contentShape(.rect)
  }
}

/// The mark on today's date.
private struct DuitDutyToday: View {
  @Environment(\.widgetRenderingMode) private var mode

  var body: some View {
    if mode == .accented {
      Capsule().strokeBorder(.white, lineWidth: 1.2)
    } else {
      Capsule().fill(DuitDutyColor.today)
    }
  }
}

/// How a duty is filled in: in dashes for a letter nobody explained.
private struct DuitDutyFill: View {
  @Environment(\.widgetRenderingMode) private var mode

  let kind: DuitDutyKind

  var body: some View {
    let tone = DuitDutyTone.of(kind)
    if kind == .unknown {
      Capsule().strokeBorder(
        mode == .accented ? Color.white.opacity(0.6) : DuitDutyColor.outline,
        style: StrokeStyle(lineWidth: 1.3, dash: [4, 3]))
    } else if mode == .accented {
      // Without colours, how full a bar is tells one duty from another.
      Capsule().fill(.white.opacity(tone.tint))
        .overlay {
          if kind == .off || kind == .leave {
            Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1)
          }
        }
    } else {
      Capsule().fill(
        LinearGradient(colors: [tone.top, tone.bottom], startPoint: .top, endPoint: .bottom))
    }
  }
}

// MARK: Lock screen

private struct DuitDutyInline: View {
  let card: DuitDutyCard
  let now: Date

  var body: some View {
    Group {
      if let to = card.to {
        Text("\(card.line) \(DuitCountdown(to: to, now: now).text)")
          .environment(\.locale, Locale(identifier: "ko_KR"))
      } else {
        Text(card.title)
      }
    }
    .widgetURL((card.isEmpty ? DuitDutyFile.addLink : DuitDutyFile.link).from("duty_lock"))
  }
}

private struct DuitDutyCircular: View {
  let ring: DuitDutyRing?

  var body: some View {
    Group {
      if let ring {
        if let span = ring.span {
          ProgressView(timerInterval: span, countsDown: false) {
            EmptyView()
          } currentValueLabel: {
            words(ring)
          }
          .progressViewStyle(.circular)
        } else {
          ZStack {
            AccessoryWidgetBackground()
            words(ring)
          }
        }
      } else {
        ZStack {
          AccessoryWidgetBackground()
          Image(systemName: "calendar").font(.system(size: 22, weight: .semibold))
            .accessibilityLabel("내 근무")
        }
      }
    }
    .widgetURL(DuitDutyFile.link.from("duty_lock"))
    .containerBackground(.clear, for: .widget)
  }

  private func words(_ ring: DuitDutyRing) -> some View {
    VStack(spacing: -1) {
      DuitDutyLetter(letter: ring.letter, size: 21).widgetAccentable()
      Text(ring.note).font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
        .lineLimit(1).minimumScaleFactor(0.7)
    }
    .padding(.horizontal, 5)
    .accessibilityElement(children: .combine)
  }
}

/// Seven days from today, each with its letter.
private struct DuitDutyRectangular: View {
  let week: [DuitDutyCell]?
  let card: DuitDutyCard

  var body: some View {
    Group {
      if let week, week.contains(where: { $0.duty != nil }) {
        HStack(spacing: 0) {
          ForEach(week, id: \.day) { cell in
            VStack(spacing: 4) {
              Text("\(cell.number)").font(.system(size: 11, weight: .semibold)).monospacedDigit()
              DuitDutyLockTile(duty: cell.duty)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(cell.spoken)
          }
        }
      } else {
        VStack(alignment: .leading, spacing: 1) {
          Text("내 근무").font(.headline).widgetAccentable()
          Text(card.title).font(.subheadline)
        }
        .lineLimit(2).minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .widgetURL((card.isEmpty ? DuitDutyFile.addLink : DuitDutyFile.link).from("duty_lock"))
    .containerBackground(.clear, for: .widget)
  }
}

private struct DuitDutyLockTile: View {
  let duty: DuitDutyDay?

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
    ZStack {
      switch duty?.kind {
      case nil: EmptyView()
      case .night: shape.fill(.white)
      case .off, .leave, .unknown: shape.strokeBorder(.white.opacity(0.55), lineWidth: 1.3)
      default: shape.fill(.white.opacity(0.22))
      }
      if let duty {
        DuitDutyLetter(letter: duty.letter, size: 13)
          .foregroundStyle(duty.kind == .night ? .black : .white)
      } else {
        Text("·").font(.system(size: 13, weight: .heavy))
      }
    }
    .frame(height: 23).frame(maxWidth: 20).padding(.horizontal, 1.2)
  }
}

extension DuitDutyCell {
  fileprivate var spoken: String {
    [
      "\(DuitFormat.shortDay(day)) \(DuitWidgetDay.weekday(day))요일", isToday ? "오늘" : nil,
      duty?.name ?? "근무 없음",
    ].compactMap { $0 }.joined(separator: ", ")
  }
}

struct DuitDutyWidget: Widget {
  private var families: [WidgetFamily] {
    let families: [WidgetFamily] = [
      .systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular,
      .accessoryInline,
    ]
    if #available(iOS 27.0, *) { return families + [.systemExtraLargePortrait] }
    return families
  }

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: DuitWidgetKind.duty, provider: DuitDutyProvider()) {
      DuitDutyView(entry: $0)
    }
    .configurationDisplayName("내 근무")
    .description("다음 근무까지 남은 시간과 근무표를 앱을 열지 않고 봐요.")
    .supportedFamilies(families)
    .contentMarginsDisabled()
  }
}
