import Foundation

/// Two balls that overlap, mine and a friend's: each from its light side to
/// its dark one.
struct DuitTogetherColors: Hashable, Sendable {
  var mine: [UInt32] = [0xEE7468, 0xBE362D]
  var theirs: [UInt32] = [0x8971BA, 0x654B9E]

  init() {}

  init(json: Any?) {
    let codes = DuitJSON.list(json).compactMap(DuitJSON.int).filter { 0...0xFFFFFF ~= $0 }
    guard codes.count == 4 else { return }
    mine = codes.prefix(2).map(UInt32.init)
    theirs = codes.suffix(2).map(UInt32.init)
  }
}

/// A day to come that friends and I have all of off: the Dart
/// `WidgetTogetherDay`.
struct DuitTogetherDay: Hashable, Sendable {
  let day: Date
  /// So late on the day itself, little is left of it to spend together.
  let until: Date
  /// "김서연님과 같이 쉬어요".
  let text: String
  let plainText: String
  /// "서연 +1".
  let short: String
  let plainShort: String
  let colors: DuitTogetherColors

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let day = DuitTime.parse(object["day"]),
      let until = DuitTime.parse(object["until"]), let text = DuitJSON.string(object["text"])
    else { return nil }
    self.day = day
    self.until = until
    self.text = text
    plainText = DuitJSON.string(object["hiddenText"]) ?? "친구와 같이 쉬어요"
    short = DuitJSON.string(object["short"]) ?? ""
    plainShort = DuitJSON.string(object["hiddenShort"]) ?? "친구"
    colors = DuitTogetherColors(json: object["colors"])
  }
}

/// What the widget says at a moment.
struct DuitTogetherFace: Hashable, Sendable {
  /// "내일 · 목요일", "D-4 · 월요일".
  let title: String
  let text: String
  /// The day of the month, where the balls meet. Empty while there is none.
  var number = ""
  /// Whoever it is, in the ring over the clock of a locked phone.
  var short = ""
  /// Nil while there is nobody to have a day off with.
  var colors: DuitTogetherColors?
  /// "12월 31일", to be read out.
  var date = ""

  /// Nothing has come from the app yet.
  static let unopened = DuitTogetherFace(title: "앱을 한 번 열면 보여요", text: "같이 쉬는 날을 찾아 드려요")

  /// The phone has not been unlocked since it started.
  static let sealed = DuitTogetherFace(title: "잠금을 풀면 보여요", text: "")
}

/// The days off with friends as the app leaves them: the Dart
/// `WidgetTogether`.
struct DuitTogetherFile: Sendable {
  static let link = URL(string: "dutyit://together")!

  /// In order.
  let days: [DuitTogetherDay]
  /// What it says once there is no day left.
  let last: DuitTogetherFace

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object),
      let title = DuitJSON.string(object["title"])
    else { return nil }
    days = DuitJSON.list(object["days"]).compactMap(DuitTogetherDay.init).sorted {
      $0.day < $1.day
    }
    last = DuitTogetherFace(
      title: title, text: DuitJSON.string(object["text"]) ?? "",
      colors: object["colors"].map(DuitTogetherColors.init))
  }

  /// When a day gives way to the next one, besides at midnight.
  var changes: [Date] { days.map(\.until) }

  func face(at now: Date, hidesNames: Bool) -> DuitTogetherFace {
    guard let next = days.first(where: { now < $0.until }) else { return last }
    let parts = DuitTime.calendar.dateComponents([.month, .day], from: next.day)
    let daysLeft = DuitWidgetDay.relative(DuitFormat.daysUntil(next.day, now: now))
    return DuitTogetherFace(
      title: "\(daysLeft) · \(DuitWidgetDay.weekday(next.day))요일",
      text: hidesNames ? next.plainText : next.text, number: "\(parts.day ?? 0)",
      short: hidesNames ? next.plainShort : next.short, colors: next.colors,
      date: "\(parts.month ?? 0)월 \(parts.day ?? 0)일")
  }
}
