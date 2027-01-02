import XCTest

@testable import Runner

/// The home-screen widgets must read titles, dates and postings as the app
/// does. `test/fixtures/home_widgets.json` holds Dart, Swift and Kotlin to
/// the same answers.
final class DuitWidgetTests: XCTestCase {
  private var fixture: [String: Any] = [:]

  override func setUpWithError() throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "home_widgets", withExtension: "json"))
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    fixture = try XCTUnwrap(json as? [String: Any])
  }

  private func cases(_ name: String) throws -> [[String: Any]] {
    let cases = try XCTUnwrap(fixture[name] as? [[String: Any]], name)
    XCTAssertFalse(cases.isEmpty, name)
    return cases
  }

  private func text(_ object: [String: Any], _ key: String) -> String {
    object[key] as? String ?? ""
  }

  private func at(_ text: String) -> Date { DuitTime.parse(text)! }

  /// `yyyy-MM-ddTHH:mm` in Korea.
  private func wall(_ date: Date?) -> String? {
    date.map { date in
      let parts = DuitTime.calendar.dateComponents(
        [.year, .month, .day, .hour, .minute], from: date)
      return String(
        format: "%04d-%02d-%02dT%02d:%02d", parts.year!, parts.month!, parts.day!, parts.hour!,
        parts.minute!)
    }
  }

  // MARK: The shared cases

  func testFacilities() throws {
    for item in try cases("facilities") {
      XCTAssertEqual(
        DuitFacility.of(
          company: text(item, "company"), title: text(item, "title"),
          industry: text(item, "industry")
        ).rawValue, text(item, "expected"), text(item, "company"))
    }
  }

  func testTitlesAndNames() throws {
    for item in try cases("titles") {
      XCTAssertEqual(
        DuitWidgetText.cleanTitle(text(item, "title"), owner: text(item, "owner")),
        text(item, "expected"))
    }
    for item in try cases("eventTitles") {
      XCTAssertEqual(
        DuitWidgetText.eventTitle(text(item, "title"), host: text(item, "host")),
        text(item, "expected"))
    }
    for item in try cases("organizations") {
      XCTAssertEqual(DuitWidgetText.organization(text(item, "name")), text(item, "expected"))
    }
  }

  func testRegions() throws {
    for item in try cases("regions") {
      XCTAssertEqual(
        DuitRegions.label(DuitRegions.parse(text(item, "codes"))), text(item, "expected"))
    }
    XCTAssertEqual(Set(DuitRegions.choices).count, DuitRegions.choices.count)
    XCTAssertTrue(DuitRegions.choices.flatMap { $0 }.allSatisfy(DuitRegions.codes.contains))
    XCTAssertEqual(DuitRegions.parse("SEOUL,MARS"), ["SEOUL"])
  }

  func testNextDates() throws {
    for item in try cases("nextDates") {
      let name = text(item, "name")
      let now = at(text(item, "now"))
      let bookmark = DuitScheduleItem(
        isEvent: true, id: 1, title: "",
        dates: DuitJSON.list(item["dates"]).compactMap { DuitWidgetDate(json: $0) })
      let next = bookmark.next(now: now)
      guard let expected = item["expected"] as? [String: Any] else {
        XCTAssertNil(next, name)
        continue
      }
      XCTAssertEqual(next?.date.kind.rawValue, text(expected, "kind"), name)
      XCTAssertEqual(next?.daysLeft, expected["days"] as? Int, name)
      XCTAssertEqual(next?.isOngoing, expected["ongoing"] as? Bool, name)
      XCTAssertEqual(next?.dayText, text(expected, "day"), name)
      XCTAssertEqual(next?.timeText, text(expected, "time"), name)
    }
  }

  func testOrder() throws {
    let order = try XCTUnwrap(fixture["order"] as? [String: Any])
    let now = at(text(order, "now"))
    let file = try XCTUnwrap(
      DuitScheduleFile(json: [
        "savedAt": text(order, "now"), "isSignedIn": true, "items": order["items"] as Any,
      ]))
    XCTAssertEqual(
      file.dated(now: now).map(\.item.id) + file.undated.map(\.id), order["expected"] as? [Int])
  }

  func testPostings() throws {
    let now = at("2026-12-16T10:00:00+09:00")
    for item in try cases("postings") {
      let expected = try XCTUnwrap(item["expected"] as? [String: Any])
      let posting = try XCTUnwrap(DuitWidgetPosting(json: item["json"], now: now))
      XCTAssertEqual(posting.id, expected["id"] as? Int)
      XCTAssertEqual(posting.title, text(expected, "title"))
      XCTAssertEqual(posting.organization, text(expected, "organization"))
      XCTAssertEqual(posting.facility.rawValue, text(expected, "facility"))
      XCTAssertEqual(posting.place, text(expected, "region"))
      XCTAssertEqual(wall(posting.deadline), expected["deadline"] as? String)
      XCTAssertEqual(posting.openEnd, expected["openEnd"] as? String)
      XCTAssertEqual(wall(posting.postedAt), expected["postedAt"] as? String)
      XCTAssertEqual(wall(posting.createdAt), expected["createdAt"] as? String)
    }
  }

  func testNewPostings() throws {
    let group = try XCTUnwrap(fixture["newPostings"] as? [String: Any])
    let since = at(text(group, "since"))
    let cases = try XCTUnwrap(group["cases"] as? [[String: Any]])
    for (index, item) in cases.enumerated() {
      let posting = try XCTUnwrap(
        posting(
          index + 1, created: text(item, "createdAt"), posted: item["postedAt"] as? String))
      XCTAssertEqual(posting.isNew(since: since), item["expected"] as? Bool, "\(item)")
    }
  }

  // MARK: The roster

  private func roster() throws -> (cases: [String: Any], file: DuitDutyFile) {
    let duty = try XCTUnwrap(fixture["duty"] as? [String: Any])
    return (duty, try XCTUnwrap(DuitDutyFile(json: duty["file"])))
  }

  /// `28N-29N (30O)`: see the fixture.
  private func text(_ cells: [DuitDutyCell]) -> String {
    cells.map { cell in
      let isHoliday = cell.isRed && DuitTime.calendar.component(.weekday, from: cell.day) != 1
      let day = "\(cell.number)\(cell.duty?.letter ?? "")\(isHoliday ? "!" : "")"
      return (cell.isFaded ? "(\(day))" : day) + (cell.joinsNext ? "-" : " ")
    }.joined().trimmingCharacters(in: .whitespaces)
  }

  func testTheNextDuty() throws {
    let (duty, file) = try roster()
    for item in try XCTUnwrap(duty["cards"] as? [[String: Any]]) {
      let now = text(item, "now")
      let card = file.card(at: at(now))
      XCTAssertEqual(card.title, text(item, "title"), now)
      XCTAssertEqual(card.detail, text(item, "detail"), now)
      // On the lock screen it says the same, in fewer words where there are any.
      let lock = item["lock"] as? [String: Any]
      XCTAssertEqual(card.lock.line, lock.map { text($0, "line") } ?? card.title, now)
      XCTAssertEqual(card.lock.title, lock.map { text($0, "title") } ?? card.title, now)
      XCTAssertEqual(card.lock.text, lock.map { text($0, "text") } ?? card.detail, now)
      XCTAssertEqual(card.lock.note, lock?["note"] as? String ?? "", now)
      XCTAssertEqual(card.lock.counts, lock?["counts"] as? Bool ?? false, now)
      XCTAssertEqual(wall(card.to), item["to"] as? String, now)
      XCTAssertEqual(card.isEmpty, item["isEmpty"] as? Bool ?? false, now)
      // What is counted down to is never over before the next card.
      if let to = card.to { XCTAssertGreaterThan(to, at(now), now) }
    }
  }

  func testTheShiftGoingOn() throws {
    let (_, file) = try roster()
    XCTAssertNil(file.shift(at: at("2026-12-28T22:59")))
    // Past midnight the night still goes on.
    for now in ["2026-12-28T23:00", "2026-12-29T03:00", "2026-12-29T06:59"] {
      let shift = file.shift(at: at(now))
      XCTAssertEqual(wall(shift?.lowerBound), "2026-12-28T23:00", now)
      XCTAssertEqual(wall(shift?.upperBound), "2026-12-29T07:00", now)
    }
    XCTAssertNil(file.shift(at: at("2026-12-29T07:00")))
  }

  func testTheDaysUntilOneIsOff() throws {
    let (_, file) = try roster()
    // Two days and two nights, the 30th to sleep the last away, then a day off.
    for (now, days, shifts, done) in [
      ("2026-12-28T09:00", 3, 4, 2), ("2026-12-29T03:00", 2, 4, 2), ("2026-12-29T08:00", 2, 4, 3),
      ("2026-12-30T10:00", 1, 4, 4), ("2026-12-31T00:00", 0, 0, 0), ("2027-01-01T10:00", 3, 3, 0),
      ("2027-01-03T16:00", 1, 3, 3), ("2027-01-05T12:00", 0, 0, 0),
    ] {
      XCTAssertEqual(
        file.rest(at: at(now)), DuitDutyRest(days: days, shifts: shifts, done: done), now)
    }
    XCTAssertEqual(file.rest(at: at("2026-12-28T09:00"))?.title, "3일")
    XCTAssertEqual(
      file.rest(at: at("2026-12-30T10:00"))?.spoken, "내일 쉬어요, 이어지는 근무 4번 중 4번 끝")
    XCTAssertEqual(file.rest(at: at("2026-12-31T10:00"))?.spoken, "오늘 쉬어요")
    // Nobody knows what comes after the last day of the roster.
    XCTAssertNil(file.rest(at: at("2027-01-06T09:00")))

    // Within a day it changes only when it is drawn anew.
    let changes = Set(file.ringChanges)
    var last = file.rest(at: at("2026-12-28T00:00"))
    for minutes in stride(from: 1, to: 10 * 24 * 60, by: 1) {
      let now = at("2026-12-28T00:00").addingTimeInterval(TimeInterval(minutes * 60))
      let rest = file.rest(at: now)
      if rest != last {
        XCTAssertTrue(
          changes.contains(now) || now == DuitWidgetDay.midnight(now, plus: 0), "\(now)")
      }
      last = rest
    }
  }

  func testARosterThatEndsBeforeADayOff() throws {
    let file = try XCTUnwrap(
      DuitDutyFile(json: [
        "days": [
          [
            "day": "2026-12-28", "letter": "D", "name": "데이", "kind": "day",
            "start": "2026-12-28T07:00", "end": "2026-12-28T15:00",
          ]
        ],
        "moments": [["from": "2026-12-28T00:00", "title": "오늘 데이", "detail": "07:00 – 15:00"]],
      ]))
    XCTAssertNil(file.rest(at: at("2026-12-28T09:00")))
    // A file from before the lock screen had words of its own.
    XCTAssertEqual(
      file.card(at: at("2026-12-28T09:00")).lock,
      DuitDutyLock(line: "오늘 데이", title: "오늘 데이", text: "07:00 – 15:00"))
  }

  func testTheAssistantOpensHoweverEarlyItIsAskedFor() async {
    await MainActor.run {
      var opened = 0
      DuitAssistantDoor.answer { opened += 1 }
      XCTAssertEqual(opened, 0)
      DuitAssistantDoor.knock()
      XCTAssertEqual(opened, 1)
      DuitAssistantDoor.answer { DuitSiriBridge.shared.open(.assistant) }
    }
  }

  func testTheRingFillsUpToTheShiftAndThroughIt() throws {
    let (duty, file) = try roster()
    for item in try XCTUnwrap(duty["rings"] as? [[String: Any]]) {
      let now = text(item, "now")
      let ring = file.ring(at: at(now))
      XCTAssertEqual(ring.letter, text(item, "letter"), now)
      XCTAssertEqual(ring.note, text(item, "note"), now)
      XCTAssertEqual(wall(ring.span?.lowerBound), item["from"] as? String, now)
      XCTAssertEqual(wall(ring.span?.upperBound), item["to"] as? String, now)
    }
    // It is drawn anew whenever it says something else.
    let changes = Set(file.ringChanges)
    var last = file.ring(at: at("2026-12-28T00:00"))
    for minutes in stride(from: 1, to: 10 * 24 * 60, by: 1) {
      let now = at("2026-12-28T00:00").addingTimeInterval(TimeInterval(minutes * 60))
      let ring = file.ring(at: now)
      if ring != last {
        XCTAssertTrue(
          changes.contains(now) || now == DuitWidgetDay.midnight(now, plus: 0), wall(now)!)
      }
      last = ring
    }
  }

  func testTwoWeeksAndSevenDays() throws {
    let (duty, file) = try roster()
    for item in try XCTUnwrap(duty["weeks"] as? [[String: Any]]) {
      let now = text(item, "now")
      XCTAssertEqual(file.weeksTitle(at: at(now), count: 2), text(item, "title"), now)
      XCTAssertEqual(file.nextFree(at: at(now)), text(item, "nextFree"), now)
      let weeks = file.weeks(at: at(now), count: 2)
      XCTAssertEqual(weeks.map { text($0) }, item["rows"] as? [String], now)
      XCTAssertEqual(weeks.joined().filter(\.isToday).map(\.day), [at(String(now.prefix(10)))], now)
      XCTAssertEqual(text(file.week(at: at(now))), text(item, "week"), now)
    }
  }

  func testMonthsAsFarAsThereIsSomethingToTurnTo() throws {
    let (duty, file) = try roster()
    for item in try XCTUnwrap(duty["months"] as? [[String: Any]]) {
      let offset = try XCTUnwrap(item["offset"] as? Int)
      let month = file.month(at: at(text(item, "now")), offset: offset)
      XCTAssertEqual(month.offset, item["shown"] as? Int, "\(offset)")
      XCTAssertEqual(month.title, text(item, "title"), "\(offset)")
      XCTAssertEqual(month.note, text(item, "note"), "\(offset)")
      XCTAssertEqual(month.isEmpty, item["isEmpty"] as? Bool, "\(offset)")
      XCTAssertEqual(month.weeks.map { text($0) }, item["rows"] as? [String], "\(offset)")
      XCTAssertEqual(month.hasPrevious, month.offset > -1)
      XCTAssertEqual(month.hasNext, month.offset < 2)
    }
  }

  func testAMonthStaysTurnedToOnlyForTheDay() {
    let page = DuitDutyPage(offset: 1, day: at("2026-12-31T23:50"))
    XCTAssertEqual(page.offset(at: at("2026-12-31T23:59")), 1)
    XCTAssertEqual(page.offset(at: at("2027-01-01T00:00")), 0)
  }

  func testDutyLinks() {
    XCTAssertEqual(
      DuitDutyFile.link(to: at("2027-01-02")).absoluteString, "dutyit://duty?date=2027-01-02")
    XCTAssertEqual(
      DuitDutyFile.link(to: at("2027-02-01"), adds: true).absoluteString,
      "dutyit://duty?date=2027-02-01&add=1")
  }

  func testTheSkyOfTheHour() throws {
    let skies = try cases("sky")
    XCTAssertEqual(skies.count, DuitDutySky.allCases.count)
    for item in skies {
      let sky = DuitDutySky.at(at("2026-12-28T\(text(item, "sample"))"))
      XCTAssertEqual(sky.rawValue, text(item, "name"))
      XCTAssertEqual(sky.colors.map { String(format: "%06X", $0) }, item["colors"] as? [String])
      XCTAssertEqual(sky.isLight, item["isLight"] as? Bool)
      let from = at("2026-12-28T\(text(item, "from"))")
      XCTAssertEqual(DuitDutySky.at(from), sky)
      XCTAssertNotEqual(DuitDutySky.at(from.addingTimeInterval(-60)), sky)
      XCTAssertTrue(DuitDutySky.changes(from: from, days: 1).contains(from))
    }
  }

  func testRosterFilesItCannotUse() throws {
    let moments: [[String: Any]] = [["from": "2026-12-28T00:00", "title": "오늘은 오프"]]
    XCTAssertNil(DuitDutyFile(json: nil))
    XCTAssertNil(DuitDutyFile(json: ["version": 1, "days": []]))
    XCTAssertNil(DuitDutyFile(json: ["version": 2, "moments": moments]))
    // A kind newer than this widget keeps its letter; hours that end before
    // they begin are none.
    let file = try XCTUnwrap(
      DuitDutyFile(json: [
        "version": 1, "moments": moments,
        "days": [
          [
            "day": "2026-12-28", "letter": "S", "name": "스프린트", "kind": "sprint",
            "start": "2026-12-28T10:00", "end": "2026-12-28T09:00",
          ], ["letter": "D"],
        ],
      ]))
    XCTAssertEqual(file.days.count, 1)
    XCTAssertEqual(file.days[at("2026-12-28")]?.kind, .unknown)
    XCTAssertTrue(file.shifts.isEmpty)
    XCTAssertEqual(text(file.week(at: at("2026-12-28T10:00"))), "28S 29 30 31 1 2 3")
  }

  // MARK: What stands under the duties

  private func under(_ json: Any?) -> DuitUnderDuties { DuitUnderDuties(json: json) }

  private func underCases() throws -> [String: Any] {
    try XCTUnwrap(fixture["underDuties"] as? [String: Any])
  }

  /// Seven days from [sunday] on, some of them faded.
  private func days(_ sunday: String, faded: [Int] = []) -> [DuitDutyCell] {
    (0..<7).map { column in
      DuitDutyCell(
        day: DuitWidgetDay.midnight(at(sunday), plus: column), number: 0, duty: nil, isRed: false,
        isSaturday: false, isToday: false, isFaded: faded.contains(column))
    }
  }

  func testNamesFindTheirLines() throws {
    let cases = try underCases()
    guard case .entries(let entries) = under(cases["file"]) else { return XCTFail("entries") }
    let weeks = DuitJSON.list(cases["weeks"]).compactMap(DuitJSON.object)
    XCTAssertFalse(weeks.isEmpty)
    for item in weeks {
      let days = days(text(item, "week")).map(\.day)
      let lines = try XCTUnwrap(item["lines"] as? [[String]])
      let first = try XCTUnwrap(item["first"] as? Int)
      let last = try XCTUnwrap(item["last"] as? Int)
      let week = DuitUnderWeek(entries, days: days, lines: lines.count, columns: first...last)
      XCTAssertEqual(
        week.lines.map { line in
          line.map {
            ($0.fromBefore ? "<" : "") + "\($0.entry.names[0]) \($0.first)-\($0.last)"
              + ($0.goesOn ? ">" : "")
          }
        }, lines, "\(item)")
      XCTAssertEqual(week.left, item["left"] as? [Int], "\(item)")
    }
    for item in DuitJSON.list(cases["spoken"]).compactMap(DuitJSON.object) {
      let day = at(text(item, "day"))
      XCTAssertEqual(
        under(cases["file"]).spoken(on: day, hidesNames: false), text(item, "text"))
      XCTAssertEqual(
        under(cases["file"]).spoken(on: day, hidesNames: true), text(item, "hidden"))
    }
  }

  func testAFriendsDutiesRunTogether() throws {
    let cases = try XCTUnwrap(DuitJSON.object(underCases()["friend"]))
    let file = under(cases["file"])
    guard case .friend(let friend) = file else { return XCTFail("friend") }
    XCTAssertEqual(friend.title, "아래는 김서연님 근무")
    XCTAssertEqual(friend.plainTitle, "아래는 친구 근무")
    XCTAssertEqual(friend.colors, [0x8971BA, 0x654B9E])
    let weeks = DuitJSON.list(cases["runs"]).compactMap(DuitJSON.object)
    XCTAssertFalse(weeks.isEmpty)
    for item in weeks {
      let cells = days(text(item, "week"), faded: item["faded"] as? [Int] ?? [])
      let runs = friend.runs(cells).map { "\($0.duty.letter) \($0.first)-\($0.last)" }
      XCTAssertEqual(runs, item["runs"] as? [String], "\(item)")
      XCTAssertEqual(file.isOn(cells.map(\.day)), !runs.isEmpty)
    }
    for item in DuitJSON.list(cases["spoken"]).compactMap(DuitJSON.object) {
      let day = at(text(item, "day"))
      XCTAssertEqual(file.spoken(on: day, hidesNames: false), text(item, "text"))
      XCTAssertEqual(file.spoken(on: day, hidesNames: true), text(item, "hidden"))
    }
  }

  func testWhatItCannotUseLeavesTheDutiesAlone() {
    let days = days("2026-12-27").map(\.day)
    let entry: [String: Any] = ["from": "2026-12-28", "to": "2026-12-28", "names": ["치과"]]
    for json: Any? in [
      nil, ["version": 1], ["version": 2, "entries": [entry]], ["version": 1, "friend": [:]],
      ["version": 1, "friend": ["title": "아래는", "name": "김서연님"]],
      [
        "version": 1,
        "entries": [
          ["from": "2026-12-28", "to": "2026-12-27", "names": ["거꾸로"]],
          ["from": "2026-12-28", "to": "2026-12-28", "names": []],
          ["from": "언젠가", "to": "2026-12-28", "names": ["치과"]],
        ],
      ],
    ] {
      XCTAssertFalse(under(json).isOn(days), "\(String(describing: json))")
      XCTAssertEqual(under(json).spoken(on: days[1], hidesNames: true), "")
    }
    // A kind newer than this widget has no colour of its own.
    var newer = entry
    newer["tone"] = "party"
    guard case .entries(let entries) = under(["version": 1, "entries": [newer]]) else {
      return XCTFail("entries")
    }
    XCTAssertEqual(entries.first?.tone, .neutral)
    XCTAssertEqual(entries.first?.spoken, "치과")
    XCTAssertEqual(entries.first?.count, 1)
  }

  // MARK: The paper of the calendar

  /// As the shared cases tell of a look: its light, its ground, what is printed
  /// or drawn on it, and its inks.
  private func text(_ look: DuitPaperLook) -> String {
    func hex(_ color: UInt32) -> String { String(format: "%06X", color) }
    var parts = [look.isNight ? "night" : "day", look.ground.map(hex).joined(separator: "-")]
    if let pattern = look.pattern { parts += [pattern.rawValue, look.ink.map(hex) ?? "-"] }
    if let picture = look.picture {
      let name = URL(fileURLWithPath: picture).deletingPathExtension().lastPathComponent
      parts += [name, "\(look.underfoot)"]
    }
    parts += [look.text, look.muted, look.sunday, look.saturday].map(hex)
    return parts.joined(separator: " ")
  }

  private func paperCases() throws -> [String: Any] {
    try XCTUnwrap(fixture["paper"] as? [String: Any])
  }

  func testEachMonthHasItsPaper() throws {
    let cases = try DuitJSON.list(paperCases()["cases"]).compactMap(DuitJSON.object)
    XCTAssertFalse(cases.isEmpty)
    for item in cases {
      let paper = DuitWidgetPaper(json: item["file"])
      let shown = DuitJSON.list(item["shown"]).compactMap(DuitJSON.object)
      XCTAssertFalse(shown.isEmpty)
      for month in shown {
        let number = try XCTUnwrap(month["month"] as? Int)
        for day in ["01T00:00", "28T23:59"] {
          let day = at(String(format: "2027-%02d-", number) + day)
          for (mode, isDark) in [("light", false), ("dark", true)] {
            let look = paper?.look(on: day, isDark: isDark)
            XCTAssertEqual(look.map(text), month[mode] as? String, "\(number) \(mode)")
            // The picture is where the widget looks for it.
            guard let look, look.picture != nil else { continue }
            let file = try XCTUnwrap(look.pictureFile)
            let image = try XCTUnwrap(UIImage(contentsOfFile: file.path), file.path)
            XCTAssertEqual(image.cgImage?.width, DuitPaperGround.width)
            XCTAssertEqual(image.cgImage?.height, DuitPaperGround.height)
          }
        }
      }
    }
  }

  func testTheWeeksLeaveRoomForTheGround() throws {
    let cases = try DuitJSON.list(paperCases()["grounds"]).compactMap(DuitJSON.object)
    XCTAssertFalse(cases.isEmpty)
    for item in cases {
      let weeks = try XCTUnwrap(item["weeks"] as? Int)
      let width = try XCTUnwrap(item["width"] as? Double)
      let height = try XCTUnwrap(item["height"] as? Double)
      let ground = DuitPaperGround.under(weeks: weeks, width: width, height: height)
      XCTAssertEqual(ground?.rawValue, item["ground"] as? String, "\(item)")
      XCTAssertEqual(ground?.height(in: width) ?? 0, item["leaves"] as? Double, "\(item)")
    }
  }

  func testAPaperItCannotUseLeavesTheWidgetPlain() throws {
    let look: [String: Any] = [
      "isNight": false, "ground": [0xFBFAF4], "text": 0x15171C, "muted": 0x5D5952,
      "sunday": 0xC02929, "saturday": 0x2760C8,
    ]
    let year = [Int](repeating: 0, count: 12)
    func paper(_ light: [String: Any], months: [Int]? = nil, version: Int = 1) -> DuitWidgetPaper? {
      DuitWidgetPaper(json: [
        "version": version, "months": months ?? year, "looks": [["light": light, "dark": look]],
      ])
    }
    XCTAssertNotNil(paper(look))
    XCTAssertNil(DuitWidgetPaper(json: nil))
    XCTAssertNil(DuitWidgetPaper(json: ["version": 1]))
    XCTAssertNil(DuitWidgetPaper(json: ["version": 1, "months": year, "looks": [["light": look]]]))
    XCTAssertNil(paper(look, version: 2))
    XCTAssertNil(paper(look, months: [0, 0, 0]))
    XCTAssertNil(paper(look, months: [Int](repeating: 0, count: 11) + [1]))
    for key in ["ground", "text", "muted", "sunday", "saturday"] {
      for broken: Any? in [nil, 0x1000000, -1, "하양", [Int]()] {
        var look = look
        look[key] = broken
        XCTAssertNil(paper(look), "\(key) \(String(describing: broken))")
      }
    }
    // What is printed on a paper newer than this widget is left out.
    var newer = look
    newer["pattern"] = "waves"
    let shown = try XCTUnwrap(paper(newer)?.look(on: at("2026-12-30"), isDark: false))
    XCTAssertNil(shown.pattern)
    XCTAssertEqual(shown.ground, [0xFBFAF4])
  }

  // MARK: The D-day

  func testDDay() throws {
    let dDay = try XCTUnwrap(fixture["dDay"] as? [String: Any])
    let file = try XCTUnwrap(DuitDDayFile(json: dDay["file"]))
    for item in try XCTUnwrap(dDay["shown"] as? [[String: Any]]) {
      let now = try XCTUnwrap(item["now"] as? String)
      let face = file.face(at: at(now), hidesNames: item["hidesNames"] as? Bool ?? false)
      XCTAssertEqual(face.figure, item["figure"] as? String, now)
      guard face.hasDay else {
        XCTAssertEqual(face.name, "디데이를 정해 주세요")
        XCTAssertEqual(face.line, "캘린더에서 날짜 고르기")
        continue
      }
      XCTAssertEqual(face.name, item["name"] as? String, now)
      XCTAssertEqual(face.line, item["line"] as? String, now)
      XCTAssertEqual(face.marks, item["marks"] as? String, now)
    }
  }

  func testDDayFileFromElsewhere() throws {
    func file(_ more: [String: Any], version: Int = 1) -> DuitDDayFile? {
      DuitDDayFile(
        json: ["version": version, "title": "디데이를 정해 주세요", "text": "고르기"].merging(more) { $1 })
    }
    XCTAssertNil(DuitDDayFile(json: nil))
    XCTAssertNil(file([:], version: 2))
    let now = at("2026-12-28T09:00")
    XCTAssertFalse(try XCTUnwrap(file([:])).face(at: now, hidesNames: false).hasDay)

    // Without duties it is the date that stands there.
    let day: [String: Any] = ["date": "2027-01-02", "name": "제주 여행"]
    XCTAssertEqual(try XCTUnwrap(file(day)).face(at: now, hidesNames: false).line, "1월 2일 (토)")

    // A photo goes with the name, a sticker stays.
    for (isPhoto, hidden) in [(true, nil), (false, Data([1, 2, 3]))] as [(Bool, Data?)] {
      let picture: [String: Any] = ["picture": Data([1, 2, 3]).base64EncodedString(), "isPhoto": isPhoto]
      let file = try XCTUnwrap(file(day.merging(picture) { $1 }))
      XCTAssertEqual(file.face(at: now, hidesNames: false).picture, Data([1, 2, 3]))
      XCTAssertEqual(file.face(at: now, hidesNames: true).picture, hidden)
    }

    // What was worked out long ago is not said any more.
    let old = day.merging([
      "date": "2027-06-01", "until": "2027-02-28",
      "moments": [["at": "2026-12-28T00:00", "line": "근무 4번"]],
    ]) { $1 }
    let far = try XCTUnwrap(file(old))
    XCTAssertEqual(far.face(at: at("2027-02-27T09:00"), hidesNames: false).line, "근무 4번")
    XCTAssertEqual(far.face(at: at("2027-02-28T09:00"), hidesNames: false).line, "6월 1일 (화)")
  }

  // MARK: The days off with friends

  func testDaysOffWithFriends() throws {
    let together = try XCTUnwrap(fixture["together"] as? [String: Any])
    let file = try XCTUnwrap(DuitTogetherFile(json: together["file"]))
    let shown = DuitJSON.list(together["shown"]).compactMap(DuitJSON.object)
    XCTAssertFalse(shown.isEmpty)
    for item in shown {
      let now = text(item, "now")
      let face = file.face(at: at(now), hidesNames: item["hidesNames"] as? Bool ?? false)
      XCTAssertEqual(face.title, text(item, "title"), now)
      XCTAssertEqual(face.text, text(item, "text"), now)
      XCTAssertEqual(face.number, text(item, "number"), now)
      XCTAssertEqual(face.short, text(item, "short"), now)
      XCTAssertNotNil(face.colors, now)
    }
    let days = file.days
    XCTAssertEqual(file.changes.map { wall($0) }, days.map { wall($0.until) })
    XCTAssertEqual(days.first?.colors.theirs, [0x8971BA, 0x654B9E])
    XCTAssertEqual(days.last?.colors.theirs, [0x7F58C4, 0x5E37A6])
  }

  func testDaysOffItCannotUse() throws {
    let day: [String: Any] = [
      "day": "2026-12-31", "until": "2026-12-31T17:00", "text": "김서연님과 같이 쉬어요",
    ]
    XCTAssertNil(DuitTogetherFile(json: nil))
    XCTAssertNil(DuitTogetherFile(json: ["version": 1, "days": [day]]))
    XCTAssertNil(DuitTogetherFile(json: ["version": 2, "title": "", "days": [day]]))
    let file = try XCTUnwrap(
      DuitTogetherFile(json: [
        "version": 1, "title": "친구를 추가해 주세요",
        "days": [["day": "2026-12-30", "text": "언제까지인지 몰라요"], day],
      ]))
    // Nothing tells who it is, so nothing is said of it once names are hidden.
    let face = file.face(at: at("2026-12-30T09:00"), hidesNames: true)
    XCTAssertEqual(face.title, "내일 · 목요일")
    XCTAssertEqual(face.date, "12월 31일")
    XCTAssertEqual(face.text, "친구와 같이 쉬어요")
    XCTAssertEqual(face.short, "친구")
    XCTAssertEqual(face.colors, DuitTogetherColors())
    // Nobody to have a day off with has no colour either.
    XCTAssertNil(file.face(at: at("2027-01-01"), hidesNames: true).colors)
  }

  // MARK: The schedule

  private func posting(
    _ id: Int, company: String = "한빛병원", created: String, posted: String? = nil,
    closes: String? = "20261231", now: String = "2026-12-16T10:00"
  ) -> DuitWidgetPosting? {
    var json: [String: Any] = [
      "id": id, "isActive": true, "wantedTitle": "간호사 \(id)", "company": ["corpNm": company],
      "workRegion": "서울특별시 종로구 1", "createdAt": created,
    ]
    json["postedAt"] = posted
    json["receiptCloseDt"] = closes ?? "채용시까지"
    return DuitWidgetPosting(json: json, now: at(now))
  }

  private func file(_ items: [[String: Any]], savedAt: String = "2026-12-16T10:00", past: Bool = false)
    -> DuitScheduleFile
  {
    DuitScheduleFile(json: [
      "savedAt": savedAt, "isSignedIn": true, "hasPast": past, "isCut": false, "items": items,
    ])!
  }

  private let closesThursday: [String: Any] = [
    "kind": "job", "id": 7, "title": "서울적십자병원 정규직 간호사",
    "dates": [["kind": "closes", "at": "2026-12-17T00:00"]],
  ]
  private let undated: [String: Any] = [
    "kind": "job", "id": 8, "title": "채용 시까지", "dates": [[String: Any]](),
  ]

  private func week(_ now: String) -> DuitWeekEvents {
    let events: [(Int, String, String?)] = [
      (21, "2026-12-18T16:30:00", nil), (22, "2026-12-19T09:30:00", "2026-12-15T23:59:00"),
      (23, "2026-12-22T13:20:00", nil), (24, "2026-12-16T09:00:00", nil),
    ]
    return DuitWeekEvents(
      loadedAt: at(now),
      events: events.compactMap { id, start, closes in
        DuitWeekEvent(json: [
          "id": id, "title": "행사 \(id)", "startAt": start, "recruitmentEndAt": closes as Any,
        ])
      })
  }

  func testTheDaysLeftFollowTheClockWithoutTheApp() throws {
    let file = file([closesThursday])
    func row(_ now: String) -> DuitScheduleFace.Row? {
      DuitScheduleFace.of(file, events: nil, hidesNames: false, now: at(now)).rows.first
    }
    XCTAssertEqual(row("2026-12-14T23:59")?.day, "D-3")
    XCTAssertEqual(row("2026-12-15T00:00")?.day, "D-2")
    XCTAssertEqual(row("2026-12-16T10:00")?.day, "내일")
    XCTAssertEqual(row("2026-12-16T10:00")?.text, "채용 마감 · 12.17 목")
    XCTAssertEqual(row("2026-12-17T23:59")?.isDueToday, true)
    XCTAssertNil(row("2026-12-18T00:00"))

    let moments = DuitWidgetDay.moments(
      from: at("2026-12-16T10:00"), days: 3, changes: file.changes)
    XCTAssertEqual(
      moments.map { wall($0) },
      ["2026-12-16T10:00", "2026-12-17T00:00", "2026-12-18T00:00", "2026-12-19T00:00"])
  }

  func testHiddenNamesSayNothingOfLookingForAJob() {
    let face = DuitScheduleFace.of(
      file([closesThursday]), events: nil, hidesNames: true, now: at("2026-12-16T10:00"))
    XCTAssertEqual(face.rows.first?.title, "이름을 가린 마감")
    XCTAssertEqual(face.rows.first?.text, "마감 · 12.17 목")
  }

  func testAnEventUnderWayNamesItsEnd() {
    let running: [String: Any] = [
      "kind": "event", "id": 9, "title": "특강",
      "dates": [["kind": "starts", "at": "2026-12-10T09:00", "until": "2026-12-17T18:00"]],
    ]
    func row(_ now: String) -> DuitScheduleFace.Row? {
      DuitScheduleFace.of(file([running]), events: nil, hidesNames: false, now: at(now)).rows.first
    }
    XCTAssertEqual(row("2026-12-16T10:00")?.day, "진행 중")
    XCTAssertEqual(row("2026-12-16T10:00")?.text, "행사 · 12.17 목까지")
    XCTAssertEqual(row("2026-12-17T10:00")?.text, "행사 · 오늘까지")
    XCTAssertEqual(row("2026-12-17T10:00")?.isSoon, false)
  }

  func testCountsAndAge() {
    func note(_ file: DuitScheduleFile, _ now: String = "2026-12-16T10:00") -> String {
      DuitScheduleFace.of(file, events: nil, hidesNames: false, now: at(now)).note
    }
    XCTAssertEqual(note(file([closesThursday, undated])), "2건")
    XCTAssertEqual(note(file([closesThursday], savedAt: "2026-12-14T10:00")), "1건")
    XCTAssertEqual(note(file([closesThursday], savedAt: "2026-12-13T23:00")), "3일 전 기준")
    var cut = file(
      (1...30).map {
        ["kind": "job", "id": $0, "title": "", "dates": [["kind": "closes", "at": "2026-12-20"]]]
      })
    XCTAssertEqual(note(cut), "30건")
    cut.isCut = true
    XCTAssertEqual(note(cut), "30+")
  }

  func testWithoutADateOfTheirOwnTheWeekShows() {
    let now = "2026-12-16T10:00"
    func face(_ file: DuitScheduleFile, _ now: String = now) -> DuitScheduleFace {
      .of(file, events: week(now), hidesNames: true, now: at(now))
    }
    let none = face(file([]))
    XCTAssertEqual(none.lead, .events)
    XCTAssertEqual(none.header, "이번 주 간호 행사")
    // Not the one that began, whose sign-up closed, or that is next week.
    XCTAssertEqual(none.rows.map(\.id), [21])
    XCTAssertEqual(none.rows.first?.title, "행사 21")

    let friday = face(file([]), "2026-12-18T10:00")
    XCTAssertEqual(friday.header, "다가오는 간호 행사")
    XCTAssertEqual(friday.rows.map(\.id), [21, 23])

    let onlyUndated = face(file([undated]))
    XCTAssertEqual(
      onlyUndated.lead, .notice(title: "마감일 없는 공고 1건", text: "아직 열려 있는지 확인하기"))
    XCTAssertEqual(onlyUndated.rows.first?.text, "이번 주 행사 · 12.18 금 16:30")

    let past = face(file([], past: true))
    XCTAssertEqual(
      past.lead, .notice(title: "다가오는 일정 없음", text: "이번 주 행사에서 많이 본 것"))
    // The last date passes while the app stays closed.
    XCTAssertEqual(face(file([closesThursday]), "2026-12-18T10:00").lead, {
      .notice(title: "다가오는 일정 없음", text: "다가오는 행사에서 많이 본 것")
    }())

    let offline = DuitScheduleFace.of(
      file([]), events: nil, hidesNames: false, now: at(now))
    XCTAssertEqual(
      offline.lead, .notice(title: "북마크한 일정 없음", text: "행사와 공고의 날짜"))
  }

  // MARK: New postings

  private let seoul = DuitJobConditions(regions: ["SEOUL"], facilities: [.hospital])

  private func result(_ latest: [DuitWidgetPosting?], closing: [DuitWidgetPosting?] = [])
    -> DuitPostingsResult
  {
    DuitPostingsResult(
      loadedAt: at("2026-12-16T09:00"), baseline: at("2026-12-13T09:00"),
      latest: latest.compactMap { $0 }, closing: closing.compactMap { $0 })
  }

  private func face(_ result: DuitPostingsResult, seen: [DuitJobsSeen] = [], hidden: Bool = false)
    -> DuitPostingsFace
  {
    .of(result, conditions: seoul, seen: seen, hidesNames: hidden, now: at("2026-12-16T10:00"))
  }

  func testCountsWhatCameAfterTheListWasSeen() {
    let postings = result([
      posting(1, created: "2026-12-16T03:00", closes: nil),
      posting(2, company: "가온병원", created: "2026-12-15T18:01", closes: "20261220"),
      posting(3, created: "2026-12-14T09:00"),
      posting(4, created: "2026-12-13T08:00"),
      posting(5, created: "2026-12-16T03:00", closes: "20261215"),
    ])
    let first = face(postings)
    XCTAssertEqual(first.lead, .new(count: "3"))
    XCTAssertEqual(first.header, "서울 병원·의원 새 공고")
    XCTAssertEqual(first.note, "12.13부터")
    XCTAssertEqual(first.nearest, "가온병원 외 2건")
    XCTAssertEqual(first.rows.map(\.until), ["채용 시까지", "12.20까지", "12.31까지"])
    XCTAssertEqual(first.rows.first?.place, "한빛병원 · 서울 종로구")

    let seen = DuitJobsSeen(regions: ["SEOUL", "BUSAN"], facilities: [], at: at("2026-12-15T09:00"))
    XCTAssertEqual(face(postings, seen: [seen]).lead, .new(count: "2"))
    XCTAssertEqual(face(postings, seen: [seen]).note, "어제 본 뒤")

    // A list of other places, or of other employers, showed none of these.
    let elsewhere = [
      DuitJobsSeen(regions: ["BUSAN"], facilities: [], at: at("2026-12-16T09:00")),
      DuitJobsSeen(regions: [], facilities: [.careHospital], at: at("2026-12-16T09:00")),
    ]
    XCTAssertEqual(face(postings, seen: elsewhere).lead, .new(count: "3"))
  }

  /// What an older version kept does not say how an undated posting closes.
  func testKeptPostingsWithoutAnOpenEndSayNothingOfIt() throws {
    let kept = try JSONEncoder().encode(posting(1, created: "2026-12-16T03:00", closes: nil))
    var json = try XCTUnwrap(JSONSerialization.jsonObject(with: kept) as? [String: Any])
    XCTAssertEqual(json.removeValue(forKey: "openEnd") as? String, "채용 시까지")
    let old = try JSONDecoder().decode(
      DuitWidgetPosting.self, from: JSONSerialization.data(withJSONObject: json))
    XCTAssertEqual(face(result([old])).rows.map(\.until), [""])
  }

  func testWithNothingNewTheNextToCloseShow() {
    let seen = [DuitJobsSeen(regions: [], facilities: [], at: at("2026-12-16T09:30"))]
    let shown = face(
      result(
        [posting(1, created: "2026-12-16T03:00")],
        closing: [posting(2, created: "2026-12-01T03:00", closes: "20261217")]), seen: seen)
    XCTAssertEqual(shown.lead, .closing)
    XCTAssertEqual(shown.header, "마감이 가까운 서울 병원·의원")
    XCTAssertEqual(shown.note, "새 공고 없음")
    XCTAssertEqual(shown.rows.map(\.day), ["내일"])
    XCTAssertEqual(
      shown.link.absoluteString, "dutyit://jobs?region=SEOUL&facility=HOSPITAL&sort=closing")

    XCTAssertEqual(
      face(result([])).lead,
      .notice(title: "이 조건에 열린 공고 없음", text: "위젯을 길게 눌러 지역을 바꿔 보세요"))
  }

  func testHiddenNamesLeaveThePlaceAndKind() {
    let shown = face(result([posting(1, created: "2026-12-16T03:00")]), hidden: true)
    XCTAssertEqual(shown.rows.first?.title, "서울 종로구 병원·의원")
    XCTAssertEqual(shown.rows.first?.place, "")
    XCTAssertEqual(shown.nearest, "서울 종로구 병원·의원")
  }

  func testPastThirtyIsThirtyPlus() {
    let many = (1...31).map { posting($0, created: "2026-12-16T03:00") }
    XCTAssertEqual(face(result(many)).lead, .new(count: "30+"))
    XCTAssertEqual(face(result(many)).nearest, "한빛병원 등")
    XCTAssertEqual(face(result(Array(many.prefix(30)))).lead, .new(count: "30"))
    XCTAssertEqual(face(result(Array(many.prefix(30)))).nearest, "한빛병원 외 29건")
  }

  func testSinceWhen() {
    let now = at("2026-12-16T10:00")
    func text(_ since: String, wasSeen: Bool = true) -> String {
      DuitPostingsFace.sinceText(at(since), wasSeen: wasSeen, now: now)
    }
    XCTAssertEqual(text("2026-12-16T00:00"), "오늘 본 뒤")
    XCTAssertEqual(text("2026-12-15T23:00"), "어제 본 뒤")
    XCTAssertEqual(text("2026-12-13T20:00"), "일요일에 본 뒤")
    XCTAssertEqual(text("2026-12-10T20:00"), "목요일에 본 뒤")
    XCTAssertEqual(text("2026-12-09T20:00"), "12.9 이후")
    XCTAssertEqual(text("2026-12-13T09:00", wasSeen: false), "12.13부터")
  }

  func testLoadsFourTimesOnWeekdaysAndOnceOnWeekends() {
    func next(_ now: String) -> String? { wall(DuitPostingSlots.next(after: at(now), offset: 0)) }
    XCTAssertEqual(next("2026-12-16T00:00"), "2026-12-16T07:10")
    XCTAssertEqual(next("2026-12-16T07:10"), "2026-12-16T12:05")
    XCTAssertEqual(next("2026-12-16T15:00"), "2026-12-16T15:05")
    XCTAssertEqual(next("2026-12-18T19:00"), "2026-12-19T08:00")
    XCTAssertEqual(next("2026-12-19T09:00"), "2026-12-20T08:00")
    XCTAssertEqual(
      wall(DuitPostingSlots.last(before: at("2026-12-16T06:00"), offset: 0)), "2026-12-15T18:05")
    for offset in [0, 600, 1199] {
      let slot = DuitPostingSlots.next(after: at("2026-12-16T12:00"), offset: offset)
      XCTAssertGreaterThan(slot, at("2026-12-16T12:00"))
      XCTAssertLessThan(slot, at("2026-12-16T12:26"))
    }
  }

  // MARK: Files

  func testOnlyCompletePagesCanReplaceTheLastGoodResponse() throws {
    func page(_ rows: [Any]) throws -> [String: Any]? {
      DuitWidgetFormat.page(try JSONSerialization.data(withJSONObject: ["content": rows]))
    }
    XCTAssertNotNil(try page([]))
    XCTAssertNotNil(try page([["id": "1"]]))
    XCTAssertNil(DuitWidgetFormat.page(Data(#"{"error":"bad request"}"#.utf8)))
    XCTAssertNil(try page([NSNull()]))
    XCTAssertNil(try page([["id": 1.5]]))
    XCTAssertNil(try page([["id": 1, "title": String(repeating: "a", count: 1025)]]))
    XCTAssertNil(try page(Array(repeating: ["id": 1], count: 101)))
    var oversized = Data(#"{"content":[]}"#.utf8)
    oversized.append(Data(repeating: 32, count: DuitWidgetFormat.maxBytes))
    XCTAssertNil(DuitWidgetFormat.page(oversized))
  }

  func testFilesStayOutOfBackupsAndKeepOneSightPerConditions() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = DuitWidgetStore(directory: directory)
    guard case .missing = store.content(.schedule) else { return XCTFail("nothing yet") }

    for _ in 1...2 {
      try store.write(Data("{}".utf8), .schedule)
      let url = directory.appendingPathComponent("schedule.json")
      XCTAssertEqual(
        try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    var seen = DuitJobsSeen(regions: ["SEOUL"], facilities: [.hospital], at: at("2026-12-15"))
    try store.noteSeen(seen)
    seen.at = at("2026-12-16")
    try store.noteSeen(seen)
    seen.at = at("2026-12-14")  // A list that loaded earlier but reports later.
    try store.noteSeen(seen)
    XCTAssertEqual(store.seen.map(\.at), [at("2026-12-16")])
    for day in 1...25 {
      try store.noteSeen(
        DuitJobsSeen(
          regions: [], facilities: [],
          at: at("2026-12-16").addingTimeInterval(TimeInterval(day))))
      try store.noteSeen(
        DuitJobsSeen(
          regions: ["R\(day)"], facilities: [],
          at: at("2026-12-01").addingTimeInterval(TimeInterval(day))))
    }
    XCTAssertEqual(store.seen.count, 20)
  }

  func testOnlyAnExplicitChoiceShowsNames() {
    XCTAssertTrue(DuitWidgetSettings(json: nil).hidesNames)
    XCTAssertTrue(DuitWidgetSettings(json: ["hidesNames": "false"]).hidesNames)
    XCTAssertTrue(DuitWidgetSettings(json: ["hidesNames": 0]).hidesNames)
    XCTAssertTrue(DuitWidgetSettings(json: ["version": 2, "hidesNames": false]).hidesNames)
    XCTAssertFalse(DuitWidgetSettings(json: ["version": 1, "hidesNames": false]).hidesNames)
  }

  func testRejectsStaleOrUnsupportedSchedules() {
    var schedule: [String: Any] = [
      "savedAt": "2026-12-16T10:00", "version": 1, "items": [undated],
    ]
    XCTAssertNil(DuitScheduleFile(json: schedule))
    schedule["isSignedIn"] = false
    XCTAssertNil(DuitScheduleFile(json: schedule))
    schedule["isSignedIn"] = true
    XCTAssertNotNil(DuitScheduleFile(json: schedule))
    schedule["version"] = 2
    XCTAssertNil(DuitScheduleFile(json: schedule))
    schedule["version"] = 1
    schedule["items"] = Array(repeating: undated, count: 31)
    XCTAssertNil(DuitScheduleFile(json: schedule))
  }

  func testSettings() {
    let settings = DuitWidgetSettings(json: [
      "server": "https://api.example.com/", "hidesNames": true, "jobRegions": "SEOUL,GYEONGGI",
    ])
    XCTAssertEqual(settings.server, "https://api.example.com")
    XCTAssertTrue(settings.hidesNames)
    XCTAssertEqual(settings.jobRegions, ["SEOUL", "GYEONGGI"])
    XCTAssertNil(DuitWidgetSettings(json: ["server": "file:///etc"]).server)
  }

  /// A changed kind takes the widget off every home screen that has it.
  func testKindsStayAsTheyAre() {
    XCTAssertEqual(DuitWidgetKind.schedule, "DuitScheduleWidget")
    XCTAssertEqual(DuitWidgetKind.newJobs, "DuitNewJobsWidget")
    XCTAssertEqual(DuitWidgetKind.duty, "DuitDutyWidget")
    XCTAssertEqual(DuitWidgetKind.together, "DuitTogetherWidget")
    XCTAssertEqual(DuitWidgetKind.dDay, "DuitDDayWidget")
  }
}
