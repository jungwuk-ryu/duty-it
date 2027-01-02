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
  /// What stands under the duties where there are weeks of them.
  var under = DuitUnderDuties.nothing
  /// The calendar's, for them to lie on.
  var paper: DuitWidgetPaper?
  var hidesNames = false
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
    let entries = [-28, 0, 28].flatMap { ahead in
      [
        ("치과", 5, 5, .neutral), ("제주 여행", 10, 11, .neutral), ("학술대회", 18, 18, .event),
      ].map { (name: String, first: Int, last: Int, tone: DuitUnderTone) in
        DuitUnderEntry(
          first: DuitWidgetDay.midnight(sunday, plus: ahead + first),
          last: DuitWidgetDay.midnight(sunday, plus: ahead + last), tone: tone, names: [name],
          spoken: name)
      }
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
              title: "오늘 밤 나이트", detail: "23:00 – 07:00", label: "시작까지", to: start,
              lock: DuitDutyLock(
                line: "N 시작까지", title: "오늘 밤 나이트", text: "시작까지", note: "23:00 시작",
                counts: true))
          ],
          notes: [:])),
      under: .entries(entries))
  }
}

extension DuitDutyEntry {
  /// What the app says of the next duty now, or why there is nothing to say.
  var card: DuitDutyCard {
    switch source {
    case .file(let file): return file.card(at: date)
    case .sealed: return .sealed
    case .unopened: return .unopened
    }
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
        ? .sample(at: now)
        : DuitDutyEntry(
          date: now, source: .file(file), under: under, paper: paper,
          hidesNames: store.settings.hidesNames))
  }

  private var under: DuitUnderDuties { DuitUnderDuties(json: store.json(.underDuty)) }
  private var paper: DuitWidgetPaper? { DuitWidgetPaper(json: store.json(.paper)) }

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
    case .accessoryInline, .accessoryRectangular: changes = file.cards.map(\.from)
    case .accessoryCircular: changes = file.ringChanges
    default: changes = []
    }
    let page = store.read(DuitDutyPage.self, .dutyPage)
    let under = self.under
    let paper = self.paper
    let hidesNames = store.settings.hidesNames
    let entries = DuitWidgetDay.moments(from: now, days: Self.days, changes: changes).map {
      DuitDutyEntry(
        date: $0, source: .file(file), under: under, paper: paper, hidesNames: hidesNames,
        offset: page?.offset(at: $0) ?? 0)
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
  @Environment(\.self) private var environment

  let entry: DuitDutyEntry

  private var file: DuitDutyFile? {
    if case .file(let file) = entry.source { return file }
    return nil
  }

  private var card: DuitDutyCard { entry.card }

  private var hidesNames: Bool { entry.hidesNames || environment.duitIsOffHomeScreen }

  /// The calendar's paper in the month of [day], where a widget has colours of
  /// its own and something behind it.
  private func paper(on day: Date) -> DuitPaperLook? {
    guard environment.widgetRenderingMode == .fullColor,
      environment.showsWidgetContainerBackground
    else { return nil }
    return entry.paper?.look(on: day, isDark: environment.colorScheme == .dark)
  }

  var body: some View {
    switch family {
    case .accessoryInline: DuitDutyInline(card: card, now: entry.date)
    case .accessoryCircular: DuitDutyCircular(ring: file?.ring(at: entry.date))
    case .accessoryRectangular:
      DuitDutyNext(card: card, shift: file?.shift(at: entry.date), now: entry.date)
    case .systemSmall: DuitDutySmall(card: card, now: entry.date)
    case .systemMedium:
      DuitDutyWeeks(
        file: file, card: card, now: entry.date, under: entry.under, hidesNames: hidesNames
      )
      .duitPaper(paper(on: entry.date))
    default:
      let month = file?.month(at: entry.date, offset: entry.offset)
      let look = paper(on: month?.first ?? entry.date)
      let ground = { (size: CGSize) -> DuitPaperGround? in
        guard let month, look?.picture != nil else { return nil }
        return .under(
          weeks: month.weeks.count, width: size.width,
          height: size.height - DuitDutyMonthView.weeksTop)
      }
      DuitDutyMonthView(
        month: month, card: card, now: entry.date, under: entry.under, hidesNames: hidesNames,
        ground: ground
      )
      .duitPaper(look, ground: ground)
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

  @Environment(\.duitInk) private var ink

  let file: DuitDutyFile?
  let card: DuitDutyCard
  let now: Date
  let under: DuitUnderDuties
  let hidesNames: Bool

  private var weeks: [[DuitDutyCell]] { file?.weeks(at: now, count: 2) ?? [] }

  /// The friend whose duties stand under mine in these weeks.
  private var friend: DuitUnderFriend? {
    guard case .friend(let friend) = under, under.isOn(weeks.joined().map(\.day)) else {
      return nil
    }
    return friend
  }

  var body: some View {
    if let file, weeks.joined().contains(where: { $0.duty != nil }) {
      VStack(spacing: 4) {
        HStack(spacing: 8) {
          Text(file.weeksTitle(at: now, count: 2)).font(.system(size: 15, weight: .heavy))
            .foregroundStyle(ink.text)
          Spacer(minLength: 0)
          Text(
            friend.map { hidesNames ? $0.plainTitle : $0.title } ?? file.nextFree(at: now)
          )
          .font(.system(size: 12.5, weight: .semibold)).duitMuted(ink)
          .minimumScaleFactor(0.8).privacySensitive(friend != nil)
        }
        .lineLimit(1).padding(.horizontal, 3)
        DuitDutyGrid(
          weeks: weeks, now: now, under: under, hidesNames: hidesNames, source: Self.source)
      }
      .padding(.horizontal, 12).padding(.top, 13).padding(.bottom, 8)
      .widgetURL(DuitDutyFile.link.from(Self.source))
    } else {
      DuitDutyNotice(card: card, source: Self.source)
    }
  }
}

private struct DuitDutyMonthView: View {
  private static let source = "duty_large"

  /// The weeks begin here, under the heading and the names of the days.
  static let weeksTop: CGFloat = 68

  @Environment(\.duitInk) private var ink

  let month: DuitDutyMonth?
  let card: DuitDutyCard
  let now: Date
  let under: DuitUnderDuties
  let hidesNames: Bool
  /// What shows under the weeks of the scene they lie on.
  let ground: (CGSize) -> DuitPaperGround?

  var body: some View {
    if let month {
      GeometryReader { space in
        page(month)
          .padding(
            .bottom, ground(space.size).map { $0.height(in: space.size.width) } ?? 9)
      }
    } else {
      DuitDutyNotice(card: card, source: Self.source)
    }
  }

  private func page(_ month: DuitDutyMonth) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 6) {
        Text(month.title).font(.system(size: 20, weight: .heavy))
          .foregroundStyle(ink.text)
        Spacer(minLength: 0)
        Text(month.note).font(.system(size: 13, weight: .semibold)).duitMuted(ink)
        turn(to: month.offset - 1, "chevron.left", "이전 달", isOn: month.hasPrevious)
        turn(to: month.offset + 1, "chevron.right", "다음 달", isOn: month.hasNext)
      }
      .lineLimit(1).frame(height: 30).padding(.leading, 3).padding(.bottom, 7)
      weekdays.frame(height: 14).padding(.bottom, 4)
      if month.isEmpty {
        // The dates give way to the words in the middle of them.
        DuitDutyGrid(weeks: month.weeks, now: now, source: Self.source)
          .mask {
            LinearGradient(
              stops: [(0, 0.45), (0.3, 0), (0.7, 0), (1, 0.45)].map {
                .init(color: .black.opacity($0.1), location: $0.0)
              },
              startPoint: .top, endPoint: .bottom)
          }
          .overlay { empty(month) }
      } else {
        DuitDutyGrid(
          weeks: month.weeks, now: now, under: under, isMonth: true, hidesNames: hidesNames,
          source: Self.source)
      }
    }
    .padding(.horizontal, 13).padding(.top, 13)
    .widgetURL(DuitDutyFile.link.from(Self.source))
  }

  private func turn(to offset: Int, _ image: String, _ name: String, isOn: Bool) -> some View {
    Button(intent: DuitDutyMonthIntent(offset: offset)) {
      Image(systemName: image).font(.system(size: 13, weight: .heavy))
        .foregroundStyle(ink.text)
        .frame(width: 30, height: 30)
        .modifier(DuitDutyButtonFill(color: ink.button, radius: 11))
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
            index == 0 ? ink.sunday : index == 6 ? ink.saturday : ink.muted
          )
          .frame(maxWidth: .infinity)
      }
    }
    .accessibilityHidden(true)
  }

  private func empty(_ month: DuitDutyMonth) -> some View {
    VStack(spacing: 10) {
      Text("\(month.title) 근무표 없음").font(.system(size: 15, weight: .bold))
        .foregroundStyle(ink.text)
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
  let now: Date
  var under = DuitUnderDuties.nothing
  /// Only its own days have names under them, not those beside it.
  var isMonth = false
  var hidesNames = false
  let source: String

  /// The duties get the room of what is not there.
  private var shown: DuitUnderDuties {
    let days = weeks.joined().filter { !isMonth || !$0.isFaded }.map(\.day)
    return under.isOn(days) ? under : .nothing
  }

  var body: some View {
    GeometryReader { space in
      let height = space.size.height / CGFloat(max(weeks.count, 1))
      let under = shown
      VStack(spacing: 0) {
        ForEach(weeks, id: \.first?.day) { week in
          DuitDutyRow(
            cells: week, height: height, today: DuitWidgetDay.midnight(now, plus: 0),
            under: under, isMonth: isMonth, hidesNames: hidesNames, source: source)
        }
      }
    }
  }
}

private struct DuitDutyRow: View {
  @Environment(\.duitInk) private var ink

  let cells: [DuitDutyCell]
  let height: CGFloat
  let today: Date
  let under: DuitUnderDuties
  let isMonth: Bool
  let hidesNames: Bool
  let source: String

  private var room: DuitDutyRoom {
    var isUnder = true
    if case .nothing = under { isUnder = false }
    return DuitDutyRoom(height: height, isUnder: isUnder)
  }

  /// Which days have names under them.
  private var columns: ClosedRange<Int> {
    let own = cells.indices.filter { !isMonth || !cells[$0].isFaded }
    return (own.first ?? 0)...(own.last ?? 0)
  }

  /// Where each bar starts, and how many days it covers.
  private var bars: [(start: Int, count: Int)] {
    cells.indices.filter { cells[$0].duty != nil && !cells[$0].joinsPrevious }.map { start in
      var end = start
      while end < cells.count - 1, cells[end].joinsNext { end += 1 }
      return (start, end - start + 1)
    }
  }

  var body: some View {
    let room = self.room
    GeometryReader { space in
      let width = space.size.width / CGFloat(max(cells.count, 1))
      ZStack(alignment: .topLeading) {
        ForEach(bars, id: \.start) { bar in
          if let duty = cells[bar.start].duty {
            DuitDutyFill(duty: duty)
              .padding(.horizontal, 1.5)
              .frame(width: width * CGFloat(bar.count), height: room.bar)
              .duitFaded(cells[bar.start..<bar.start + bar.count].map(\.isFaded))
              .offset(x: width * CGFloat(bar.start), y: room.date + 1)
          }
        }
        DuitUnderLines(
          under: under, cells: cells, columns: columns, today: today, room: room, width: width,
          height: height, hidesNames: hidesNames
        )
        .accessibilityHidden(true)
        HStack(spacing: 0) {
          ForEach(cells, id: \.day) { cell in
            Link(destination: DuitDutyFile.link(to: cell.day).from(source)) { day(cell, room) }
              .accessibilityLabel(
                [cell.spoken, isMonth && cell.isFaded ? "" : spoken(under: cell.day)]
                  .filter { !$0.isEmpty }.joined(separator: ", "))
          }
        }
      }
    }
    .frame(height: height)
  }

  private func spoken(under day: Date) -> String {
    under.spoken(on: day, hidesNames: hidesNames)
  }

  private func day(_ cell: DuitDutyCell, _ room: DuitDutyRoom) -> some View {
    VStack(spacing: 1) {
      Text("\(cell.number)")
        .font(.system(size: room.date < 16 ? 11 : room.date < 19 ? 11.5 : 13, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(
          cell.isToday
            ? .white
            : cell.isRed ? ink.sunday : cell.isSaturday ? ink.saturday : ink.text
        )
        .frame(minWidth: 21).frame(height: room.date)
        .background {
          if cell.isToday { DuitDutyToday() }
        }
        .opacity(cell.isFaded ? 0.4 : 1)
      ZStack {
        if let duty = cell.duty {
          DuitDutyLetter(letter: duty.letter, size: room.bar * 0.6)
            .foregroundStyle(DuitDutyTone.of(duty).ink)
            .opacity(cell.isFaded ? 0.5 : 1)
        }
      }
      .frame(height: room.bar)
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
  @Environment(\.duitInk) private var ink

  let duty: DuitDutyDay

  var body: some View {
    let (kind, tone) = (duty.kind, DuitDutyTone.of(duty))
    if kind == .unknown {
      Capsule().strokeBorder(
        mode == .accented ? Color.white.opacity(0.6) : ink.outline,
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
    .description("다음 근무까지 남은 시간과 근무표")
    .supportedFamilies(families)
    .contentMarginsDisabled()
  }
}
