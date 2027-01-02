import Foundation

/// What there is to do until the D-day from a moment on: the Dart
/// `WidgetDDayMoment`.
struct DuitDDayMoment: Hashable, Sendable {
  let at: Date
  /// "근무 16번". Empty where the date is all there is.
  let line: String
  /// A letter for each day until then: a shift by its kind, in capitals until
  /// it is over, "s" for standby, "o" for a day off.
  let marks: String

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let at = DuitTime.parse(object["at"]) else {
      return nil
    }
    self.at = at
    line = DuitJSON.string(object["line"]) ?? ""
    marks = DuitJSON.string(object["marks"]) ?? ""
  }
}

/// What the widget says at a moment.
struct DuitDDayFace: Hashable, Sendable {
  /// "제주 여행", or what there is to do where there is no day.
  let name: String
  /// "D-25", or "D-DAY" on the day itself. Empty while there is none.
  var figure = ""
  /// "근무 16번", or the date.
  let line: String
  var marks = ""
  /// The file of what stands beside it, and whether that is a photo.
  var picture: Data?
  var isPhoto = false
  /// "1월 27일", to be read out.
  var date = ""

  var hasDay: Bool { !figure.isEmpty }

  /// Nothing has come from the app yet.
  static let unopened = DuitDDayFace(name: "앱을 한 번 열면 표시", line: "디데이")

  /// The phone has not been unlocked since it started.
  static let sealed = DuitDDayFace(name: "잠금을 풀면 표시", line: "")
}

/// The D-day as the app leaves it: the Dart `WidgetDDay`.
struct DuitDDayFile: Sendable {
  static let link = URL(string: "dutyit://d-day")!
  static let hiddenName = "디데이"

  /// The day, and what it is called.
  let day: Date?
  let name: String
  /// In order.
  let moments: [DuitDDayMoment]
  /// What was worked out holds no longer from then on.
  let until: Date?
  let picture: Data?
  let isPhoto: Bool
  /// What it says while there is none.
  let none: DuitDDayFace

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object),
      let title = DuitJSON.string(object["title"])
    else { return nil }
    day = DuitTime.parse(object["date"])
    name = DuitJSON.string(object["name"]) ?? Self.hiddenName
    moments = DuitJSON.list(object["moments"]).compactMap(DuitDDayMoment.init).sorted {
      $0.at < $1.at
    }
    until = DuitTime.parse(object["until"])
    picture = DuitJSON.string(object["picture"]).flatMap { Data(base64Encoded: $0) }
    // One that may be a photo is hidden like one.
    isPhoto = DuitWidgetFormat.flag(object["isPhoto"]) ?? true
    none = DuitDDayFace(name: title, line: DuitJSON.string(object["text"]) ?? "")
  }

  /// When something else is to be said, besides at midnight.
  var changes: [Date] { moments.map(\.at) }

  func face(at now: Date, hidesNames: Bool) -> DuitDDayFace {
    guard let day else { return none }
    let left = DuitFormat.daysUntil(day, now: now)
    guard left >= 0 else { return none }
    let parts = DuitTime.calendar.dateComponents([.month, .day], from: day)
    let date = "\(parts.month ?? 0)월 \(parts.day ?? 0)일"
    let moment =
      left > 0 && until.map({ now < $0 }) ?? true ? moments.last { $0.at <= now } : nil
    let line = moment?.line ?? ""
    let shows = !(hidesNames && isPhoto)
    return DuitDDayFace(
      name: hidesNames ? Self.hiddenName : name, figure: left == 0 ? "D-DAY" : "D-\(left)",
      line: line.isEmpty ? "\(date) (\(DuitWidgetDay.weekday(day)))" : line,
      marks: moment?.marks ?? "", picture: shows ? picture : nil, isPhoto: shows && isPhoto,
      date: date)
  }
}
