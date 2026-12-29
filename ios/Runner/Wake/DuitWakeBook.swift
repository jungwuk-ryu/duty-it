import CryptoKit
import Foundation

// Android keeps the same book in `WakeBook.kt`: what changes here changes there.

/// An alarm as the app hands it in: all it takes to ring and to say what for, with neither the app
/// nor its roster at hand. Times are in milliseconds, as the app and the server have them.
struct WakeAlarm: Codable, Equatable, Sendable {
  /// The same for one alarm wherever its time moves to.
  let key: String
  /// When it rings: the alarm itself, then its backups.
  let rings: [Int]
  let title: String
  let text: String
  /// What to do before it is quiet, as the button says that leads there. Nil where a tap will do.
  var task: String?
  /// What the page of a ringing alarm shows, which only the app reads.
  var page: String?

  /// One that moved is another one.
  func isSame(as other: WakeAlarm) -> Bool {
    key == other.key && rings.first == other.rings.first
  }
}

/// One of the times an alarm rings.
struct WakeRing: Equatable, Sendable {
  /// How long after the last ring it is over.
  static let last = 10 * 60_000

  let alarm: WakeAlarm
  let index: Int

  var at: Int { alarm.rings[index] }
  var next: Int? { alarm.rings.indices.contains(index + 1) ? alarm.rings[index + 1] : nil }

  /// `5분만 더`, or nil after the last one, when nobody would wake them any more.
  var snooze: String? { next.map { "\(($0 - at) / 60_000)분만 더" } }

  /// What the system knows it by. Another one for whatever would look or ring differently, so that
  /// its list and the book are easily compared.
  var id: UUID {
    let words = [alarm.key, "\(index)", "\(at)", alarm.title, alarm.text, alarm.task ?? ""]
    var bytes = Array(SHA256.hash(data: Data(words.joined(separator: "\n").utf8)).prefix(16))
    bytes[6] = bytes[6] & 0x0F | 0x50
    bytes[8] = bytes[8] & 0x3F | 0x80
    return UUID(
      uuid: (
        bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
        bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
      ))
  }
}

/// What became of an alarm that rang.
struct WakeRecord: Codable, Equatable, Sendable {
  let key: String
  let title: String
  /// When it was to ring.
  let at: Int
  var rangAt: Int?
  var offAt: Int?
  /// Whether the account knows that they are up.
  var isSent = false
}

/// The alarms the phone looks after, and what became of those that rang.
struct WakeBook: Codable, Equatable, Sendable {
  private static let mostRecords = 60
  private static let moment = 60_000

  private(set) var alarms: [WakeAlarm] = []
  /// Those that are of no roster, such as one tried out and the question after a mission, and one of
  /// the roster that rings once more, in place of that.
  private(set) var extras: [WakeAlarm] = []
  private(set) var records: [WakeRecord] = []
  /// Whether the account waits to hear that they are up.
  private(set) var reports = false

  private var all: [WakeAlarm] {
    extras + alarms.filter { alarm in !extras.contains { $0.key == alarm.key } }
  }

  func alarm(_ key: String) -> WakeAlarm? { all.first { $0.key == key } }

  func ring(_ id: UUID) -> WakeRing? { rings.first { $0.id == id } }

  /// By its time too: one that moved after it was answered is there to ring again.
  func isAnswered(_ alarm: WakeAlarm) -> Bool {
    records.contains { $0.isOf(alarm) && $0.offAt != nil }
  }

  private var rings: [WakeRing] {
    all.flatMap { alarm in
      alarm.rings.indices.map { WakeRing(alarm: alarm, index: $0) }
    }
  }

  /// All that is still to ring after `now`, in order.
  func rings(after now: Int) -> [WakeRing] {
    rings.filter { $0.at > now && !isAnswered($0.alarm) }.sorted { $0.at < $1.at }
  }

  /// The one that waits for an answer: from its first ring until some time after its last.
  func ringing(at now: Int) -> WakeRing? {
    rings
      .filter { $0.at <= now && now < $0.next ?? $0.at + WakeRing.last && !isAnswered($0.alarm) }
      .max { $0.at < $1.at }
  }

  /// Nothing but an answer keeps one that is ringing from its backups.
  mutating func handIn(_ next: [WakeAlarm], reports: Bool) {
    let gone = alarms.filter { old in !next.contains { $0.isSame(as: old) } }
    extras.removeAll { extra in gone.contains { $0.isSame(as: extra) } }
    alarms = next
    self.reports = reports
  }

  mutating func add(_ extra: WakeAlarm, at now: Int) {
    extras = extras.filter { $0.key != extra.key && ($0.rings.last ?? 0) > now } + [extra]
    // The same one may be tried out again and again.
    records.removeAll { $0.key == extra.key }
  }

  /// Has `alarm` ring at `now` as well, for the reason its text then gives: `words`. It is the same
  /// one still, and one answer is enough for all of it.
  mutating func again(_ alarm: WakeAlarm, _ words: String, at now: Int) {
    // A backup right behind it would only cut it short.
    let rings = alarm.rings.filter { $0 <= now || $0 > now + 2 * Self.moment } + [now]
    let extra = WakeAlarm(
      key: alarm.key, rings: rings.sorted(), title: alarm.title, text: words, task: alarm.task,
      page: alarm.page)
    extras = extras.filter { $0.key != alarm.key && ($0.rings.last ?? 0) > now } + [extra]
  }

  mutating func rang(_ alarm: WakeAlarm, at time: Int) {
    if records.contains(where: { $0.isOf(alarm) }) { return }
    keep(WakeRecord(alarm, rangAt: time))
  }

  /// The first answer counts. One given on another device `isKnown` to the account already.
  mutating func off(_ alarm: WakeAlarm, at now: Int, isKnown: Bool = false) {
    if isAnswered(alarm) { return }
    var record = records.first { $0.isOf(alarm) } ?? WakeRecord(alarm)
    record.offAt = now
    record.isSent = isKnown
    records.removeAll { $0.isOf(alarm) }
    keep(record)
  }

  /// One tried out that nobody heard, which is as if it had never rung.
  mutating func forget(_ key: String) {
    extras.removeAll { $0.key == key }
    records.removeAll { $0.key == key }
  }

  /// Those of `answers`, as the account has them, that ring here at the very same time and that
  /// nobody has turned off here.
  func turnedOff(by answers: [WakeAnswer]) -> [WakeAlarm] {
    all.filter { alarm in
      !isAnswered(alarm)
        && answers.contains {
          $0.awakeAt != nil && "\($0.dutyDate):\($0.kind)" == alarm.key
            && $0.ringsAt == alarm.rings.first
        }
    }
  }

  mutating func sent(_ key: String, at time: Int) {
    for index in records.indices where records[index].key == key && records[index].at == time {
      records[index].isSent = true
    }
  }

  private mutating func keep(_ record: WakeRecord) {
    records = Array((records + [record]).sorted { $0.at < $1.at }.suffix(Self.mostRecords))
  }
}

extension WakeRecord {
  fileprivate init(_ alarm: WakeAlarm, rangAt: Int? = nil) {
    self.init(key: alarm.key, title: alarm.title, at: alarm.rings.first ?? 0, rangAt: rangAt)
  }

  fileprivate func isOf(_ alarm: WakeAlarm) -> Bool { key == alarm.key && at == alarm.rings.first }

  /// How the server asks for it. Nil for what is of no roster.
  var answer: [String: Any]? {
    let parts = key.split(separator: ":")
    guard parts.count == 2, let offAt else { return nil }
    return ["dutyDate": String(parts[0]), "kind": String(parts[1]), "ringsAt": at, "awakeAt": offAt]
  }
}

/// An alarm as the account knows it.
struct WakeAnswer: Decodable, Sendable {
  let dutyDate: String
  let kind: String
  let ringsAt: Int
  var awakeAt: Int?

  /// Those in the answer to `GET /v1/wake/alarms`. One that cannot be read does not hide the others.
  static func all(in body: Any?) -> [WakeAnswer] {
    let items = (body as? [String: Any])?["alarms"] as? [Any] ?? []
    return items.compactMap { item in
      guard JSONSerialization.isValidJSONObject(item),
        let data = try? JSONSerialization.data(withJSONObject: item)
      else { return nil }
      return try? JSONDecoder().decode(WakeAnswer.self, from: data)
    }
  }
}

/// A push that has an alarm ring once more for who has not answered: somebody who gets up at the
/// same time asks for it, or the account has a tablet ring because the phone got no answer.
struct WakeNudge: Equatable, Sendable {
  /// As a tablet knows it, on which the alarm of the phone is not to be found.
  private let alarm: WakeAlarm
  private let isForTablet: Bool

  /// Why it rings.
  var words: String { alarm.text }

  /// Nil for any other push.
  init?(_ push: [AnyHashable: Any]) {
    guard let type = push["type"] as? String, ["wake_nudge", "wake_ring"].contains(type),
      let day = push["dutyDate"] as? String, let kind = push["kind"] as? String,
      let at = (push["ringsAt"] as? String).flatMap(Int.init)
    else { return nil }
    isForTablet = type == "wake_ring"
    let line = isForTablet ? "body" : "title"
    let alert = (push["aps"] as? [String: Any])?["alert"] as? [String: Any]
    let title =
      switch kind {
      case "NAP": "낮잠 기상"
      case "AFTER_NIGHT": "나이트 뒤 기상"
      default: "기상 알람"
      }
    alarm = WakeAlarm(
      key: "\(day):\(kind)", rings: [at], title: title,
      text: push[line] as? String ?? alert?[line] as? String ?? "",
      page: #"{"kind":"\#(kind)","day":"\#(day)T00:00:00.000Z"}"#)
  }

  /// The one of `book` that is meant. Nil where there is none, or it has moved since.
  func alarm(in book: WakeBook) -> WakeAlarm? {
    if let known = book.alarm(alarm.key), known.isSame(as: alarm) { return known }
    return isForTablet ? alarm : nil
  }
}

/// Where the book lies: in a file that can be read before the phone is first unlocked. One that
/// restarts at night has to ring in the morning.
final class WakeShelf: @unchecked Sendable {
  static let shared = WakeShelf(
    file: URL.applicationSupport.appendingPathComponent("wake.json"))

  private let file: URL
  private let lock = NSLock()

  init(file: URL) { self.file = file }

  var book: WakeBook {
    lock.lock()
    defer { lock.unlock() }
    return read()
  }

  @discardableResult
  func change(_ change: (inout WakeBook) -> Void) -> WakeBook {
    lock.lock()
    defer { lock.unlock() }
    let before = read()
    var book = before
    change(&book)
    if book != before, let data = try? JSONEncoder().encode(book) {
      try? FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try? data.write(to: file, options: [.atomic, .noFileProtection])
    }
    return book
  }

  private func read() -> WakeBook {
    guard let data = try? Data(contentsOf: file) else { return WakeBook() }
    return (try? JSONDecoder().decode(WakeBook.self, from: data)) ?? WakeBook()
  }
}

extension URL {
  fileprivate static var applicationSupport: URL {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  }
}

extension Date {
  var millis: Int { Int((timeIntervalSince1970 * 1000).rounded()) }
}
