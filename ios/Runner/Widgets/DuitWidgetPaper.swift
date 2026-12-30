import Foundation

/// What is printed on a paper, by the names the app's `PlainPaper` has.
enum DuitPaperPattern: String, Sendable {
  case grid, dot, line, kraft, night, snow
}

/// How the calendar's paper looks in one light, and the inks that can be read
/// on it.
struct DuitPaperLook: Hashable, Sendable {
  let isNight: Bool
  /// Its colours from top to foot.
  let ground: [UInt32]
  let pattern: DuitPaperPattern?
  /// What it is printed in. Stars have colours of their own.
  let ink: UInt32?
  /// The ground of a scene, by its name among the app's assets.
  let picture: String?
  /// So many dots at its foot lie under 콩이's feet.
  let underfoot: Int
  let text: UInt32
  let muted: UInt32
  let sunday: UInt32
  let saturday: UInt32

  init?(json: Any?) {
    func color(_ value: Any?) -> UInt32? {
      DuitJSON.int(value).flatMap { (0...0xFFFFFF).contains($0) ? UInt32($0) : nil }
    }
    guard let object = DuitJSON.object(json), let text = color(object["text"]),
      let muted = color(object["muted"]), let sunday = color(object["sunday"]),
      let saturday = color(object["saturday"])
    else { return nil }
    ground = DuitJSON.list(object["ground"]).compactMap(color)
    guard !ground.isEmpty else { return nil }
    isNight = DuitWidgetFormat.flag(object["isNight"]) ?? false
    pattern = DuitJSON.string(object["pattern"]).flatMap(DuitPaperPattern.init(rawValue:))
    ink = color(object["ink"])
    picture = DuitJSON.string(object["picture"])
    underfoot = min(max(0, DuitJSON.int(object["underfoot"]) ?? 0), DuitPaperGround.height)
    self.text = text
    self.muted = muted
    self.sunday = sunday
    self.saturday = saturday
  }

  /// The picture comes with the app, which has the widgets inside.
  var pictureFile: URL? {
    guard let picture else { return nil }
    var app = Bundle.main.bundleURL
    if app.pathExtension == "appex" {
      app = app.deletingLastPathComponent().deletingLastPathComponent()
    }
    return app.appendingPathComponent("Frameworks/App.framework/flutter_assets/\(picture)")
  }
}

/// The paper somebody laid their calendar on, which the app leaves for the
/// widgets that show weeks.
struct DuitWidgetPaper: Sendable {
  /// On a light phone and on a dark one, for each month from January on.
  private let months: [(light: DuitPaperLook, dark: DuitPaperLook)]

  /// Null for a plain calendar, and for whoever wants plain widgets.
  init?(json: Any?) {
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object) else { return nil }
    let looks = DuitJSON.list(object["looks"]).map { json in
      let look = DuitJSON.object(json)
      return (DuitPaperLook(json: look?["light"]), DuitPaperLook(json: look?["dark"]))
    }
    months = DuitJSON.list(object["months"]).compactMap { value in
      guard let index = DuitJSON.int(value), looks.indices.contains(index),
        case (let light?, let dark?) = looks[index]
      else { return nil }
      return (light, dark)
    }
    guard months.count == 12 else { return nil }
  }

  /// In the month of [day].
  func look(on day: Date, isDark: Bool) -> DuitPaperLook {
    let month = months[DuitTime.calendar.component(.month, from: day) - 1]
    return isDark ? month.dark : month.light
  }
}

/// How much of a scene's ground shows under the weeks of a month: the app's
/// `WidgetGround`.
enum DuitPaperGround: String, CaseIterable, Sendable {
  /// All of it, the last week over its hills and roofs.
  case whole
  /// What 콩이 stands on, up to a little above the ears.
  case strip

  /// The dots of the picture.
  static let width = 198
  static let height = 84

  /// So many of them the weeks leave free.
  private var leaves: Double { self == .whole ? 46 : 20 }

  /// The lowest a week may get for it. Under any lower one, names would lose
  /// their letters.
  private var least: Double { self == .whole ? 68 : 43 }

  /// From its foot on, it shows up to here, and until [gone] no more.
  var solid: Double { self == .whole ? 57 : 18.5 }
  var gone: Double { self == .whole ? 84 : 29 }

  /// The picture is as wide as a phone's widget at two to the dot, and larger
  /// under a wider one.
  static func dot(in width: Double) -> Double { max(2, width / Double(Self.width)) }

  /// How high the weeks end above the edge of a widget [width] wide.
  func height(in width: Double) -> Double { leaves * Self.dot(in: width) }

  /// What there is room for with [weeks] that begin [height] above the edge.
  static func under(weeks: Int, width: Double, height: Double) -> DuitPaperGround? {
    allCases.first { (height - $0.height(in: width)) / Double(weeks) >= $0.least }
  }
}
