import Foundation

/// The kinds of widget. Changing a name takes the widget off every home
/// screen that has it.
enum DuitWidgetKind {
  static let schedule = "DuitScheduleWidget"
  static let newJobs = "DuitNewJobsWidget"
  static let duty = "DuitDutyWidget"
  static let dutyWeek = "DuitDutyWeekWidget"
  /// A button, not a widget; the same goes for its name.
  static let assistant = "DuitAssistantControl"
  static let together = "DuitTogetherWidget"
  static let dDay = "DuitDDayWidget"
}

/// When someone last saw the job list, and under what conditions; no
/// region or kind of employer stands for all of them.
struct DuitJobsSeen: Codable, Hashable, Sendable {
  var regions: Set<String>
  var facilities: Set<DuitFacility>
  var at: Date

  /// Whether the list showed every posting [conditions] ask for.
  func covers(_ conditions: DuitJobConditions) -> Bool {
    (regions.isEmpty || (!conditions.regions.isEmpty && regions.isSuperset(of: conditions.regions)))
      && (facilities.isEmpty || facilities.isSuperset(of: conditions.facilities))
  }
}

enum DuitWidgetFormat {
  static let maxBytes = 4 * 1024 * 1024
  static let pageSize = 100
  private static let labels = [
    "title", "wantedTitle", "companyName", "corpNm", "location", "workRegion", "workDistrict",
    "receiptCloseDt",
  ]

  /// An HTTP 200 error object or an incompatible record is not an empty list.
  static func page(_ data: Data) -> [String: Any]? {
    guard data.count <= maxBytes,
      let page = DuitJSON.object(try? JSONSerialization.jsonObject(with: data)),
      let items = page["content"] as? [[String: Any]], items.count <= pageSize
    else { return nil }
    let info = DuitJSON.object(page["pageInfo"])
    if DuitJSON.bool(info?["hasNext"]) == true && DuitJSON.string(info?["nextCursor"]) == nil {
      return nil
    }
    func fits(_ value: Any?) -> Bool { (DuitJSON.string(value)?.utf16.count ?? 0) <= 1024 }
    for item in items {
      guard let id = DuitJSON.int(item["id"]), id > 0,
        labels.allSatisfy({ fits(item[$0]) }), fits(DuitJSON.object(item["company"])?["corpNm"]),
        fits(DuitJSON.object(item["host"])?["name"])
      else { return nil }
    }
    return page
  }

  // The first previews were unversioned. Do not guess a newer layout.
  static func supports(_ object: [String: Any]) -> Bool {
    guard let version = object["version"] else { return true }
    return version is NSNumber && DuitJSON.int(version) == 1
  }

  static func flag(_ value: Any?) -> Bool? {
    guard let value = value as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() else {
      return nil
    }
    return value.boolValue
  }
}

/// What the app sets for its widgets.
struct DuitWidgetSettings: Sendable {
  var server: String?
  // The settings may be unavailable while a schedule file is readable.
  var hidesNames = true
  /// The regions of the app's job filter, which a new widget starts with.
  var jobRegions: Set<String> = []

  init() {}

  init(json: Any?) {
    guard let object = DuitJSON.object(json), DuitWidgetFormat.supports(object) else { return }
    server = DuitJSON.httpURL(object["server"]).map { url in
      var base = url.absoluteString
      while base.hasSuffix("/") { base.removeLast() }
      return base
    }
    hidesNames = DuitWidgetFormat.flag(object["hidesNames"]) ?? true
    jobRegions = DuitRegions.parse(DuitJSON.string(object["jobRegions"]) ?? "")
  }
}

/// The files the app and its widgets share. None holds a login, or anything
/// that leads to one.
struct DuitWidgetStore: Sendable {
  static let appGroup = "group.com.dutyit.app"

  enum File: String {
    /// Written by the app: the bookmarks to count down to.
    case schedule
    /// Written by the app: the server and what to hide.
    case settings
    /// Written by the app: the roster, and what to say of it when.
    case duty
    /// Written by the app: what stands under the duties of a week.
    case underDuty = "under_duty"
    /// Written by the app: the paper of the calendar, for the weeks to lie on.
    case paper
    /// Written by the app: the days to come that friends have off as well.
    case together
    /// Written by the app: the D-day, and what there is to do until then.
    case dDay = "d_day"
    /// Written by the app: when the job list was last seen.
    case seen
    /// Written by the widgets: this week's events.
    case events
    /// Written by the widgets: what each set of conditions last found.
    case postings
    /// Written by the widgets: which month the roster was turned to.
    case dutyPage = "duty_page"
  }

  enum Content {
    case found(Data)
    case missing
    /// There, but sealed until the phone is unlocked after it started.
    case sealed
  }

  let directory: URL?

  static let shared = DuitWidgetStore(
    directory: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
      .appendingPathComponent("HomeWidgets", isDirectory: true))

  private func url(_ file: File) -> URL? {
    directory?.appendingPathComponent("\(file.rawValue).json")
  }

  func content(_ file: File) -> Content {
    guard let url = url(file), FileManager.default.fileExists(atPath: url.path) else {
      return .missing
    }
    if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      size > DuitWidgetFormat.maxBytes
    { return .missing }
    guard let data = try? Data(contentsOf: url) else { return .sealed }
    return .found(data)
  }

  func json(_ file: File) -> Any? {
    guard case .found(let data) = content(file) else { return nil }
    return try? JSONSerialization.jsonObject(with: data)
  }

  func read<Value: Decodable>(_ type: Value.Type, _ file: File) -> Value? {
    guard case .found(let data) = content(file) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }

  /// Replaces [file] in one step, kept out of backups and sealed until the
  /// phone is first unlocked.
  func write(_ data: Data, _ file: File) throws {
    guard let directory, var url = url(file) else { throw CocoaError(.fileNoSuchFile) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    try data.write(
      to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    // Writing in one step makes a new file each time.
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try url.setResourceValues(values)
  }

  func write<Value: Encodable>(_ value: Value, _ file: File) throws {
    try write(JSONEncoder().encode(value), file)
  }

  var settings: DuitWidgetSettings { DuitWidgetSettings(json: json(.settings)) }

  var seen: [DuitJobsSeen] { read([DuitJobsSeen].self, .seen) ?? [] }

  private static let maxSeen = 20

  /// Keeps the latest sight of each set of conditions.
  func noteSeen(_ new: DuitJobsSeen) throws {
    var records = seen
    if let last = records.first(where: {
      $0.regions == new.regions && $0.facilities == new.facilities
    }), last.at >= new.at {
      return
    }
    records.removeAll { $0.regions == new.regions && $0.facilities == new.facilities }
    records.append(new)
    try write(Array(records.sorted { $0.at > $1.at }.prefix(Self.maxSeen)), .seen)
  }
}
