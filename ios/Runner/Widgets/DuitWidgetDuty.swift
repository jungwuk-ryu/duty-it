import Foundation

/// What a duty is, as the app's `DutyKind` has it.
enum DuitDutyKind: String, Sendable {
  case day, evening, night, education, off, leave, call
  /// A letter nobody explained, or a kind newer than this widget.
  case unknown
}

/// A day of the roster, or a holiday with nothing entered.
struct DuitDutyDay: Hashable, Sendable {
  let day: Date
  /// What the ward writes for the duty; empty when nothing is entered.
  var letter = ""
  var name = ""
  var kind = DuitDutyKind.unknown
  /// The colours somebody gave it: its top, its bottom and its letter, each in
  /// the light and in the dark. Empty for those of its kind.
  var tone: [UInt32] = []
  /// The hours of a shift that has set ones.
  var start: Date?
  var end: Date?
  /// A day off to oneself: not one a night is slept away on.
  var isFree = false
  var isHoliday = false

  var isEntered: Bool { !letter.isEmpty }

  /// A day off that a night is slept away on.
  var isRecovery: Bool { (kind == .off || kind == .leave) && !isFree }

  init(
    day: Date, letter: String = "", name: String = "", kind: DuitDutyKind = .unknown,
    tone: [UInt32] = [],
    start: Date? = nil, end: Date? = nil, isFree: Bool = false, isHoliday: Bool = false
  ) {
    self.day = day
    self.letter = letter
    self.name = name
    self.kind = kind
    self.tone = tone
    self.start = start
    self.end = end
    self.isFree = isFree
    self.isHoliday = isHoliday
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let day = DuitTime.parse(object["day"]) else {
      return nil
    }
    let letter = DuitJSON.string(object["letter"]) ?? ""
    let start = DuitTime.parse(object["start"])
    let end = DuitTime.parse(object["end"])
    let hasHours = start.map { start in end.map { start < $0 } ?? false } ?? false
    self.init(
      day: day, letter: letter, name: DuitJSON.string(object["name"]) ?? letter,
      kind: DuitJSON.string(object["kind"]).flatMap(DuitDutyKind.init(rawValue:)) ?? .unknown,
      tone: (object["tone"] as? [NSNumber])?.map(\.uint32Value) ?? [],
      start: hasHours ? start : nil, end: hasHours ? end : nil,
      isFree: DuitWidgetFormat.flag(object["isFree"]) ?? false,
      isHoliday: DuitWidgetFormat.flag(object["isHoliday"]) ?? false)
  }
}

/// What the card says on a locked phone: the Dart `WidgetDutyLock`.
struct DuitDutyLock: Hashable, Sendable {
  /// Over the clock: "N 퇴근까지", or "쉬는 날 · 내일 D 07:00".
  let line: String
  let title: String
  let text: String
  /// "22:10 출발 · 23:00 시작".
  var note = ""
  /// The time left until the card's own `to` comes after [line] and [text].
  var counts = false

  init(line: String, title: String, text: String, note: String = "", counts: Bool = false) {
    self.line = line
    self.title = title
    self.text = text
    self.note = note
    self.counts = counts
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let line = DuitJSON.string(object["line"]),
      let title = DuitJSON.string(object["title"]), let text = DuitJSON.string(object["text"])
    else { return nil }
    self.init(
      line: line, title: title, text: text, note: DuitJSON.string(object["note"]) ?? "",
      counts: DuitWidgetFormat.flag(object["counts"]) ?? false)
  }
}

/// What the app's own card says from [from] on.
struct DuitDutyCard: Hashable, Sendable {
  var from = Date.distantPast
  /// "오늘 밤 나이트".
  let title: String
  /// "23:00 – 07:00".
  let detail: String
  /// "시작까지", with [to] to count down to.
  var label = ""
  var to: Date?
  /// Nothing is entered from here on: a tap leads to putting it in.
  var isEmpty = false
  let lock: DuitDutyLock

  init(
    from: Date = .distantPast, title: String, detail: String, label: String = "",
    to: Date? = nil, isEmpty: Bool = false, lock: DuitDutyLock? = nil
  ) {
    self.from = from
    self.title = title
    self.detail = detail
    self.label = label
    self.to = to
    self.isEmpty = isEmpty
    self.lock = lock ?? DuitDutyLock(line: title, title: title, text: detail)
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let from = DuitTime.parse(object["from"]),
      let title = DuitJSON.string(object["title"])
    else { return nil }
    self.init(
      from: from, title: title, detail: DuitJSON.string(object["detail"]) ?? "",
      label: DuitJSON.string(object["label"]) ?? "", to: DuitTime.parse(object["to"]),
      isEmpty: DuitWidgetFormat.flag(object["isEmpty"]) ?? false,
      lock: DuitDutyLock(json: object["lock"]))
  }

  /// Nothing has come from the app yet.
  static let unopened = DuitDutyCard(title: "앱을 한 번 열면 표시", detail: "내 근무")

  /// The phone has not been unlocked since it started.
  static let sealed = DuitDutyCard(title: "잠금을 풀면 표시", detail: "내 근무")
}

/// One day in a grid.
struct DuitDutyCell: Hashable, Sendable {
  let day: Date
  let number: Int
  /// Nil when nothing is entered.
  let duty: DuitDutyDay?
  /// A Sunday or a holiday.
  let isRed: Bool
  let isSaturday: Bool
  let isToday: Bool
  /// Over already, or of another month.
  let isFaded: Bool
  /// The same duty goes on from the day before, or to the day after: they
  /// share one bar.
  var joinsPrevious = false
  var joinsNext = false

  fileprivate func goesOn(to next: DuitDutyCell) -> Bool {
    guard let duty, let other = next.duty else { return false }
    return duty.letter == other.letter && duty.kind == other.kind
  }
}

/// A month in the large size.
struct DuitDutyMonth: Hashable, Sendable {
  let first: Date
  /// "12월".
  let title: String
  /// "나이트 5 · 쉬는 날 9", once all of it is entered.
  let note: String
  let weeks: [[DuitDutyCell]]
  let isEmpty: Bool
  /// How many months from this one it is, and whether there are any beside it.
  let offset: Int
  let hasPrevious: Bool
  let hasNext: Bool
}

/// The round one on the lock screen.
struct DuitDutyRing: Hashable, Sendable {
  let letter: String
  /// "23:00", "~07:00" once it has begun, or what the day is called.
  let note: String
  /// What the ring fills up over; nil while no shift is near.
  let span: ClosedRange<Date>?
}

/// How long until a day off to oneself.
struct DuitDutyRest: Hashable, Sendable {
  /// 0 on the day itself.
  let days: Int
  /// The shifts in a row before it, and how many of them are over.
  let shifts: Int
  let done: Int

  /// "오늘", "내일" or "3일".
  var title: String { days == 0 ? "오늘" : days == 1 ? "내일" : "\(days)일" }

  var spoken: String {
    let day = days > 1 ? "\(days)일 뒤 쉬어요" : "\(title) 쉬어요"
    return shifts == 0 ? day : "\(day), 이어지는 근무 \(shifts)번 중 \(done)번 끝"
  }
}

/// Which month the large size was turned to, on that day only.
struct DuitDutyPage: Codable, Hashable, Sendable {
  var offset: Int
  var day: Date

  func offset(at now: Date) -> Int {
    DuitFormat.daysUntil(day, now: now) == 0 ? offset : 0
  }
}

/// The roster as the app leaves it: the Dart `WidgetDuty`.
struct DuitDutyFile: Sendable {
  let days: [Date: DuitDutyDay]
  /// In order; the first is of the day the app wrote them.
  let cards: [DuitDutyCard]
  /// What a month adds up to, by its first day.
  let notes: [Date: String]
  /// The shifts with set hours, in order.
  let shifts: [DuitDutyDay]

  init(days: [DuitDutyDay], cards: [DuitDutyCard], notes: [Date: String] = [:]) {
    self.days = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
    self.cards = cards.sorted { $0.from < $1.from }
    self.notes = notes
    shifts = days.filter { $0.start != nil }.sorted { $0.day < $1.day }
  }

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object) else { return nil }
    let cards = DuitJSON.list(object["moments"]).compactMap { DuitDutyCard(json: $0) }
    guard !cards.isEmpty else { return nil }
    var notes: [Date: String] = [:]
    for value in DuitJSON.list(object["months"]) {
      guard let month = DuitJSON.object(value), let name = DuitJSON.string(month["month"]),
        let first = DuitTime.parse("\(name)-01")
      else { continue }
      notes[first] = DuitJSON.string(month["note"])
    }
    self.init(
      days: DuitJSON.list(object["days"]).compactMap { DuitDutyDay(json: $0) }, cards: cards,
      notes: notes)
  }

  static let link = URL(string: "dutyit://duty")!
  /// To put duties in, from the first day without one on.
  static let addLink = URL(string: "dutyit://duty?add=1")!

  static func link(to day: Date, adds: Bool = false) -> URL {
    let parts = DuitTime.calendar.dateComponents([.year, .month, .day], from: day)
    return URL(
      string: String(
        format: "dutyit://duty?date=%04d-%02d-%02d\(adds ? "&add=1" : "")", parts.year ?? 0,
        parts.month ?? 0, parts.day ?? 0))!
  }

  func card(at now: Date) -> DuitDutyCard { cards.last { $0.from <= now } ?? cards[0] }

  // MARK: The lock screen

  /// A shift is on one's mind for this long before it starts.
  private static let ringAhead: TimeInterval = 16 * 3600

  func ring(at now: Date) -> DuitDutyRing {
    if let shift = shifts.first(where: { $0.end! > now }), let start = shift.start,
      let end = shift.end
    {
      if start <= now {
        return DuitDutyRing(
          letter: shift.letter, note: "~\(DuitFormat.clock(end))", span: start...end)
      }
      let from = start.addingTimeInterval(-Self.ringAhead)
      if from <= now {
        return DuitDutyRing(letter: shift.letter, note: DuitFormat.clock(start), span: from...start)
      }
    }
    guard let today = days[DuitWidgetDay.midnight(now, plus: 0)], today.isEntered else {
      return DuitDutyRing(letter: "–", note: "근무 없음", span: nil)
    }
    return DuitDutyRing(letter: today.letter, note: today.name, span: nil)
  }

  /// When the ring turns to something else.
  var ringChanges: [Date] {
    shifts.flatMap { [$0.start!.addingTimeInterval(-Self.ringAhead), $0.start!, $0.end!] }
  }

  /// The shift going on, from its start to its end.
  func shift(at now: Date) -> ClosedRange<Date>? {
    shifts.lazy.map { $0.start!...$0.end! }.first { $0.lowerBound <= now && now < $0.upperBound }
  }

  /// Nil where the roster ends, or has a gap, before the next day off.
  func rest(at now: Date) -> DuitDutyRest? {
    func day(_ ahead: Int) -> DuitDutyDay? {
      days[DuitWidgetDay.midnight(now, plus: ahead)].flatMap { $0.isEntered ? $0 : nil }
    }
    guard
      let ahead = (0...31).first(where: { day($0)?.isFree != false }), day(ahead) != nil
    else { return nil }
    guard ahead > 0 else { return DuitDutyRest(days: 0, shifts: 0, done: 0) }
    var first = 0
    while first > -31, day(first - 1)?.isFree == false { first -= 1 }
    let run = (first..<ahead).compactMap(day).filter { $0.end != nil }
    return DuitDutyRest(
      days: ahead, shifts: run.count, done: run.filter { $0.end! <= now }.count)
  }

  // MARK: Days

  /// The next day off to oneself: "다음 쉬는 날 31일".
  func nextFree(at now: Date) -> String {
    for ahead in 1...14 {
      let day = DuitWidgetDay.midnight(now, plus: ahead)
      guard days[day]?.isFree == true else { continue }
      let parts = DuitTime.calendar.dateComponents([.month, .day], from: day)
      let isThisMonth = DuitTime.calendar.component(.month, from: now) == parts.month
      return "다음 쉬는 날 \(isThisMonth ? "" : "\(parts.month!)월 ")\(parts.day!)일"
    }
    return ""
  }

  /// Seven days from today.
  func week(at now: Date) -> [DuitDutyCell] {
    let today = DuitWidgetDay.midnight(now, plus: 0)
    return (0..<7).map { cell(DuitWidgetDay.midnight(today, plus: $0), today: today, isFaded: false) }
  }

  /// This week, from its Sunday, and those after it.
  func weeks(at now: Date, count: Int) -> [[DuitDutyCell]] {
    let today = DuitWidgetDay.midnight(now, plus: 0)
    let sunday = Self.sunday(of: today)
    return (0..<count).map { index in
      row(from: DuitWidgetDay.midnight(sunday, plus: index * 7), today: today) { $0 < today }
    }
  }

  /// "12월", or "12월–1월" where the weeks reach into the next.
  func weeksTitle(at now: Date, count: Int) -> String {
    let calendar = DuitTime.calendar
    let last = DuitWidgetDay.midnight(
      Self.sunday(of: DuitWidgetDay.midnight(now, plus: 0)), plus: count * 7 - 1)
    let month = calendar.component(.month, from: now)
    let other = calendar.component(.month, from: last)
    return month == other ? "\(month)월" : "\(month)월–\(other)월"
  }

  /// The month [offset] months from now, as far as there is any to turn to:
  /// from the one before this to the first with nothing in it.
  func month(at now: Date, offset: Int = 0) -> DuitDutyMonth {
    let calendar = DuitTime.calendar
    let today = DuitWidgetDay.midnight(now, plus: 0)
    let thisMonth = Self.firstDay(of: today)
    let lastDuty = days.values.filter(\.isEntered).map(\.day).max() ?? today
    let furthest = max(
      0, (calendar.dateComponents([.month], from: thisMonth, to: Self.firstDay(of: lastDuty)).month
        ?? 0) + 1)
    let shown = min(max(offset, -1), furthest)
    let first = calendar.date(byAdding: .month, value: shown, to: thisMonth) ?? thisMonth
    let next = calendar.date(byAdding: .month, value: 1, to: first) ?? first
    var weeks: [[DuitDutyCell]] = []
    var sunday = Self.sunday(of: first)
    while sunday < next {
      weeks.append(row(from: sunday, today: today) { $0 < first || $0 >= next })
      sunday = DuitWidgetDay.midnight(sunday, plus: 7)
    }
    return DuitDutyMonth(
      first: first, title: "\(calendar.component(.month, from: first))월", note: notes[first] ?? "",
      weeks: weeks,
      isEmpty: !weeks.joined().contains { !$0.isFaded && $0.duty != nil },
      offset: shown, hasPrevious: shown > -1, hasNext: shown < furthest)
  }

  private static func firstDay(of day: Date) -> Date {
    let calendar = DuitTime.calendar
    return calendar.date(from: calendar.dateComponents([.year, .month], from: day)) ?? day
  }

  private static func sunday(of day: Date) -> Date {
    DuitWidgetDay.midnight(day, plus: 1 - DuitTime.calendar.component(.weekday, from: day))
  }

  private func row(from sunday: Date, today: Date, isFaded: (Date) -> Bool) -> [DuitDutyCell] {
    var cells = (0..<7).map { index in
      let day = DuitWidgetDay.midnight(sunday, plus: index)
      return cell(day, today: today, isFaded: isFaded(day))
    }
    for index in 1..<7 where cells[index - 1].goesOn(to: cells[index]) {
      cells[index - 1].joinsNext = true
      cells[index].joinsPrevious = true
    }
    return cells
  }

  private func cell(_ day: Date, today: Date, isFaded: Bool) -> DuitDutyCell {
    let entry = days[day]
    let weekday = DuitTime.calendar.component(.weekday, from: day)
    let isRed = weekday == 1 || entry?.isHoliday == true
    return DuitDutyCell(
      day: day, number: DuitTime.calendar.component(.day, from: day),
      duty: entry?.isEntered == true ? entry : nil, isRed: isRed,
      isSaturday: weekday == 7 && !isRed, isToday: day == today, isFaded: isFaded)
  }
}

/// The sky behind the next duty through the day, as the app's own card has
/// it: from the top down, with a sun or a moon.
enum DuitDutySky: String, CaseIterable, Sendable {
  case night, dawn, day, afternoon, dusk

  /// The minute of the day it begins.
  var startMinute: Int {
    switch self {
    case .night: return 19 * 60
    case .dawn: return 6 * 60
    case .day: return 7 * 60 + 43
    case .afternoon: return 15 * 60
    case .dusk: return 17 * 60 + 20
    }
  }

  var colors: [UInt32] {
    switch self {
    case .night: return [0x080D26, 0x111A48, 0x202864]
    case .dawn: return [0x131A4A, 0x3A3B7C, 0x7B4C75]
    case .day: return [0x569AE9, 0x90BEF2, 0xD6E9FF]
    case .afternoon: return [0x7197DD, 0xB6B9DE, 0xF5CBA5]
    case .dusk: return [0x1B2460, 0x463E80, 0x7D4B73]
    }
  }

  /// The sun is up, and letters on it are dark.
  var isLight: Bool { self == .day || self == .afternoon }

  static func at(_ now: Date) -> DuitDutySky {
    let parts = DuitTime.calendar.dateComponents([.hour, .minute], from: now)
    let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    return allCases.filter { $0.startMinute <= minute }.max { $0.startMinute < $1.startMinute }
      ?? .night
  }

  /// When it changes over the [days] after [now].
  static func changes(from now: Date, days: Int) -> [Date] {
    (0...days).flatMap { ahead in
      let midnight = DuitWidgetDay.midnight(now, plus: ahead)
      return allCases.map { midnight.addingTimeInterval(TimeInterval($0.startMinute * 60)) }
    }
  }
}
