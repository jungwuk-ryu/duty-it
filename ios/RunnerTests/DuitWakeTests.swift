import XCTest

@testable import Runner

/// The same as `WakeBookTest.kt` asks of the book on Android.
final class DuitWakeTests: XCTestCase {
  private let minute = 60_000
  private let first = 1_798_400_400_000

  private func alarm(
    _ key: String = "2026-12-28:WAKE", at: Int? = nil, backups: [Int] = [5, 12],
    task: String? = nil, page: String? = nil
  ) -> WakeAlarm {
    let at = at ?? first
    return WakeAlarm(
      key: key, rings: [at] + backups.map { at + $0 * minute }, title: "데이 기상",
      text: "06:20 출발 · 07:00 시작", task: task, page: page)
  }

  private func filled(_ alarms: WakeAlarm..., reports: Bool = false) -> WakeBook {
    var book = WakeBook()
    book.handIn(alarms, reports: reports)
    return book
  }

  private func times(_ book: WakeBook, after now: Int) -> [Int] {
    book.rings(after: now).map { ($0.at - first) / minute }
  }

  func testRingsForTheAlarmAndItsBackupsUntilItIsAnswered() {
    var book = filled(alarm())
    XCTAssertEqual(times(book, after: first - 1), [0, 5, 12])
    // At the very minute it is ringing already.
    XCTAssertEqual(times(book, after: first), [5, 12])
    book.rang(alarm(), at: first)
    XCTAssertEqual(times(book, after: first), [5, 12])
    book.off(alarm(), at: first + minute)
    XCTAssertEqual(times(book, after: first), [])
    XCTAssertEqual(book.records.map(\.rangAt), [first])
    XCTAssertEqual(book.records.map(\.offAt), [first + minute])
  }

  func testRingsAgainWhereItsTimeMoved() {
    var book = filled(alarm())
    book.off(alarm(), at: first)
    book.handIn([alarm()], reports: false)
    XCTAssertEqual(times(book, after: first - 1), [])
    book.handIn([alarm(at: first + 60 * minute)], reports: false)
    XCTAssertEqual(times(book, after: first), [60, 65, 72])
  }

  func testGoesByTheNewestListButKeepsWhatIsOfNoRoster() {
    let question = alarm("2026-12-28:WAKE:ASK", at: first + 6 * minute)
    var book = filled(alarm(), alarm("2026-12-29:WAKE", at: first + 24 * 60 * minute))
    book.add(question, at: first)
    book.handIn([], reports: true)
    XCTAssertEqual(times(book, after: first), [6, 11, 18])
    XCTAssertTrue(book.reports)
    XCTAssertEqual(book.alarm("2026-12-28:WAKE:ASK"), question)
    // It is gone once it has rung for good.
    book.add(alarm("TEST", at: first + 90 * minute), at: first + 80 * minute)
    XCTAssertEqual(book.extras.map(\.key), ["TEST"])
  }

  func testCanBeTriedOutMoreThanOnce() {
    let test = alarm("TEST")
    var book = WakeBook()
    book.add(test, at: first - minute)
    book.rang(test, at: first)
    book.off(test, at: first)
    XCTAssertEqual(times(book, after: first - minute), [])
    book.add(test, at: first - minute)
    XCTAssertEqual(times(book, after: first - minute), [0, 5, 12])
  }

  func testIsNotHeardJustBecauseItRang() {
    let test = alarm("TEST")
    var book = filled(alarm())
    book.rang(alarm(), at: first)
    let before = book
    book.add(test, at: first - minute)
    book.rang(test, at: first)
    XCTAssertNotEqual(book, before)
    book.forget("TEST")
    XCTAssertEqual(book, before)
    XCTAssertEqual(times(book, after: first), [5, 12])
  }

  func testCountsTheFirstAnswerAndTellsItOnce() throws {
    var book = filled(alarm())
    book.rang(alarm(), at: first)
    book.rang(alarm(), at: first + 5 * minute)
    book.off(alarm(), at: first + 6 * minute)
    book.off(alarm(), at: first + 7 * minute)
    let record = try XCTUnwrap(book.records.first)
    XCTAssertEqual(book.records.count, 1)
    XCTAssertEqual(record.rangAt, first)
    XCTAssertEqual(record.offAt, first + 6 * minute)
    XCTAssertFalse(record.isSent)
    book.sent(record.key, at: record.at + 1)
    XCTAssertEqual(book.records.map(\.isSent), [false])
    book.sent(record.key, at: record.at)
    XCTAssertEqual(book.records.map(\.isSent), [true])
  }

  func testWaitsForAnAnswerFromTheFirstRingUntilAWhileAfterTheLast() {
    var book = filled(alarm(), alarm("2026-12-28:NAP", at: first + 3 * minute, backups: [5]))
    func ringing(_ minutes: Int) -> String? {
      book.ringing(at: first + minutes * minute).map { "\($0.alarm.key) \($0.index)" }
    }
    XCTAssertNil(ringing(-1))
    XCTAssertEqual(ringing(0), "2026-12-28:WAKE 0")
    // The one that rang last is the one that is heard.
    XCTAssertEqual(ringing(4), "2026-12-28:NAP 0")
    XCTAssertEqual(ringing(5), "2026-12-28:WAKE 1")
    XCTAssertEqual(ringing(21), "2026-12-28:WAKE 2")
    XCTAssertNil(ringing(22))
    book.off(alarm(), at: first + 6 * minute)
    XCTAssertEqual(ringing(12), "2026-12-28:NAP 1")
  }

  func testOffersToWaitForTheNextRingWhileThereIsOne() {
    let rings = (0..<3).map { WakeRing(alarm: alarm(), index: $0) }
    XCTAssertEqual(rings.map(\.snooze), ["5분만 더", "7분만 더", nil])
    XCTAssertEqual(rings.map(\.next), [first + 5 * minute, first + 12 * minute, nil])
  }

  func testIsKnownToTheSystemByWhatItSaysAndWhenItRings() {
    let ring = WakeRing(alarm: alarm(), index: 0)
    XCTAssertEqual(ring.id, WakeRing(alarm: alarm(), index: 0).id)
    // What only the page shows needs no new alarm.
    XCTAssertEqual(ring.id, WakeRing(alarm: alarm(page: "{}"), index: 0).id)
    let others = [
      WakeRing(alarm: alarm(), index: 1),
      WakeRing(alarm: alarm(at: first + minute), index: 0),
      WakeRing(alarm: alarm("2026-12-29:WAKE"), index: 0),
      WakeRing(alarm: alarm(task: "근무 고르기"), index: 0),
    ]
    XCTAssertEqual(Set(others.map(\.id) + [ring.id]).count, 5)
  }

  func testIsReadAgainAsItWasKept() throws {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString).appendingPathComponent("wake.json")
    defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    let shelf = WakeShelf(file: file)
    XCTAssertEqual(shelf.book, WakeBook())
    let asked = alarm(task: "근무 고르기", page: "{\"kind\":\"WAKE\"}")
    let kept = shelf.change { book in
      book.handIn([asked], reports: true)
      book.add(alarm("TEST", at: first + minute), at: first)
      book.off(asked, at: first + 1)
      book.rang(alarm("TEST", at: first + minute), at: first + minute)
    }
    XCTAssertEqual(WakeShelf(file: file).book, kept)
    XCTAssertEqual(kept.alarm("2026-12-28:WAKE")?.task, "근무 고르기")
    // Nothing that can be read is no reason to fall over.
    try Data("nonsense".utf8).write(to: file)
    XCTAssertEqual(shelf.book, WakeBook())
  }

  func testReadsWhatTheAppHandsIn() throws {
    // As `WakeCall.toJson` writes it.
    let text = """
      [{"key":"2026-12-28:WAKE","rings":[\(first)],"title":"데이 기상","text":"","softMillis":180000}]
      """
    let alarms = try JSONDecoder().decode([WakeAlarm].self, from: Data(text.utf8))
    XCTAssertEqual(
      alarms, [WakeAlarm(key: "2026-12-28:WAKE", rings: [first], title: "데이 기상", text: "")])
  }

  func testTellsTheAccountOnlyOfAlarmsOfTheRoster() throws {
    var book = filled(alarm())
    book.rang(alarm(), at: first)
    XCTAssertNil(book.records[0].answer, "nobody is up yet")
    book.off(alarm(), at: first + minute)
    let answer = try XCTUnwrap(book.records[0].answer)
    XCTAssertEqual(answer["dutyDate"] as? String, "2026-12-28")
    XCTAssertEqual(answer["kind"] as? String, "WAKE")
    XCTAssertEqual(answer["ringsAt"] as? Int, first)
    XCTAssertEqual(answer["awakeAt"] as? Int, first + minute)
    XCTAssertEqual(answer.count, 4)
    for key in ["TEST", "2026-12-28:WAKE:ASK"] {
      var other = WakeBook()
      other.add(alarm(key), at: first - minute)
      other.off(alarm(key), at: first)
      XCTAssertNil(other.records[0].answer, key)
    }
  }

  func testNeedNotTellTheAccountWhatItSaid() {
    var book = filled(alarm(), reports: true)
    book.rang(alarm(), at: first)
    book.off(alarm(), at: first + minute, isKnown: true)
    XCTAssertEqual(book.records.map(\.isSent), [true])
    XCTAssertEqual(times(book, after: first), [])
  }

  func testIsQuietForWhatWasTurnedOffElsewhere() {
    let next = alarm("2026-12-29:WAKE", at: first + 24 * 60 * minute)
    var book = filled(alarm(), next, reports: true)
    let body: [String: Any] = [
      "phone": NSNull(),
      "alarms": [
        ["dutyDate": "2026-12-28", "kind": "WAKE", "ringsAt": first, "awakeAt": first + minute],
        ["dutyDate": "2026-12-28", "kind": "NAP", "ringsAt": first, "awakeAt": first + minute],
        ["dutyDate": "2026-12-29", "kind": "WAKE", "ringsAt": next.rings[0], "awakeAt": NSNull()],
        ["dutyDate": 3], "nonsense",
      ],
    ]
    let answers = WakeAnswer.all(in: body)
    XCTAssertEqual(answers.map(\.kind), ["WAKE", "NAP", "WAKE"])
    XCTAssertEqual(book.turnedOff(by: answers), [alarm()])
    XCTAssertEqual(WakeAnswer.all(in: nil).count, 0)
    // One that moved since is there to ring.
    var moved = filled(alarm(at: first + 30 * minute))
    XCTAssertEqual(moved.turnedOff(by: answers), [])
    moved.handIn([alarm()], reports: true)
    XCTAssertEqual(moved.turnedOff(by: answers), [alarm()])
    book.off(alarm(), at: first)
    XCTAssertEqual(book.turnedOff(by: answers), [])
  }

  func testRingsOnceMoreForWhoIsAsked() throws {
    let now = first + 7 * minute
    var book = filled(alarm(task: "근무 고르기"), reports: true)
    book.rang(alarm(), at: first)
    book.again(book.alarms[0], "김가나님이 깨우고 있어요", at: now)
    let again = try XCTUnwrap(book.alarm("2026-12-28:WAKE"))
    XCTAssertEqual(again.text, "김가나님이 깨우고 있어요")
    XCTAssertEqual(again.task, "근무 고르기")
    XCTAssertEqual(again.rings.map { ($0 - first) / minute }, [0, 5, 7, 12])
    // The last backup rings once, not twice.
    XCTAssertEqual(times(book, after: now), [12])
    XCTAssertEqual(book.ringing(at: now)?.index, 2)
    var up = book
    up.off(again, at: now + minute)
    XCTAssertEqual(times(up, after: now), [])
    XCTAssertTrue(up.isAnswered(alarm()))
    XCTAssertEqual(up.records.map(\.at), [first])
    // Twice in a row it is still one.
    book.again(again, "이다라님이 깨우고 있어요", at: now + 3 * minute)
    XCTAssertEqual(book.extras.count, 1)
    XCTAssertEqual(book.extras[0].rings.map { ($0 - first) / minute }, [0, 5, 7, 10])
  }

  private func push(
    _ type: String, kind: String = "WAKE", at: Int? = nil, more: [String: Any] = [:]
  ) -> [AnyHashable: Any] {
    // As the server sends it: all of the data in words, and what the system shows beside it.
    var push: [AnyHashable: Any] = [
      "type": type, "dutyDate": "2026-12-28", "kind": kind, "ringsAt": "\(at ?? first)",
      "aps": [
        "alert": ["title": "김가나님이 깨우고 있어요", "body": "일어났으면 알려 주세요"],
        "content-available": 1,
      ],
    ]
    more.forEach { push[$0.key] = $0.value }
    return push
  }

  func testKnowsWhichAlarmAPushIsAbout() throws {
    let book = filled(alarm(task: "근무 고르기"), reports: true)
    let nudge = try XCTUnwrap(WakeNudge(push("wake_nudge")))
    XCTAssertEqual(nudge.alarm(in: book), alarm(task: "근무 고르기"))
    XCTAssertEqual(nudge.words, "김가나님이 깨우고 있어요")
    // What the server says of itself goes before what the system shows.
    let said = WakeNudge(push("wake_nudge", more: ["title": "이다라님이 깨우고 있어요"]))
    XCTAssertEqual(said?.words, "이다라님이 깨우고 있어요")
    // One that has moved rings by itself.
    XCTAssertNil(WakeNudge(push("wake_nudge", at: first + minute))?.alarm(in: book))
    XCTAssertNil(WakeNudge(push("wake_nudge", kind: "NAP"))?.alarm(in: book))
    XCTAssertNil(WakeNudge(push("awake")))
    XCTAssertNil(WakeNudge(push("wake_nudge", more: ["ringsAt": "-"])))
    XCTAssertNil(WakeNudge(["type": "wake_nudge"]))
  }

  func testRingsOnATabletForAPhoneThatGotNoAnswer() throws {
    var tablet = filled(reports: true)
    let ring = try XCTUnwrap(WakeNudge(push("wake_ring", kind: "NAP")))
    let made = try XCTUnwrap(ring.alarm(in: tablet))
    XCTAssertEqual(made.key, "2026-12-28:NAP")
    XCTAssertEqual(made.title, "낮잠 기상")
    XCTAssertEqual(made.text, "일어났으면 알려 주세요")
    let page = try XCTUnwrap(
      JSONSerialization.jsonObject(with: Data(try XCTUnwrap(made.page).utf8)) as? [String: String])
    XCTAssertEqual(page, ["kind": "NAP", "day": "2026-12-28T00:00:00.000Z"])
    let now = first + 10 * minute
    tablet.again(made, ring.words, at: now)
    XCTAssertEqual(tablet.ringing(at: now)?.alarm.key, "2026-12-28:NAP")
    // Another push for it goes by the one that is there.
    XCTAssertEqual(ring.alarm(in: tablet)?.rings, [first, now])
    // They turned it off on the phone after all.
    let up = WakeAnswer(
      dutyDate: "2026-12-28", kind: "NAP", ringsAt: first, awakeAt: now + minute)
    let quiet = tablet.turnedOff(by: [up])
    XCTAssertEqual(quiet.map(\.key), ["2026-12-28:NAP"])
    tablet.off(quiet[0], at: now + minute, isKnown: true)
    XCTAssertNil(tablet.ringing(at: now + minute))
    XCTAssertEqual(ring.alarm(in: tablet).map(tablet.isAnswered), true)
  }

  func testRingsNoMoreOnceTheRosterHasLostIt() {
    var book = filled(alarm(), reports: true)
    book.again(alarm(), "", at: first + minute)
    book.handIn([alarm()], reports: true)
    XCTAssertEqual(book.extras.count, 1)
    var moved = book
    moved.handIn([alarm(at: first + 60 * minute)], reports: true)
    XCTAssertEqual(times(moved, after: first), [60, 65, 72])
    book.handIn([], reports: true)
    XCTAssertEqual(times(book, after: first), [])
    // A tablet has none of its own, and goes on until it is answered.
    var tablet = WakeBook()
    tablet.again(alarm(backups: []), "", at: first + 10 * minute)
    tablet.handIn([], reports: true)
    XCTAssertEqual(tablet.ringing(at: first + 11 * minute)?.index, 1)
  }

  func testKeepsNoEndlessRecord() {
    var book = WakeBook()
    for day in 0..<80 {
      book.rang(alarm("\(day)", at: first + day * 24 * 60 * minute), at: first)
    }
    XCTAssertEqual(book.records.count, 60)
    XCTAssertEqual(book.records.last?.key, "79")
  }

  func testTakesACodeOnlyOnceItWasReadTheSameAFewTimes() {
    func seen(_ text: String, _ x: Double = 0.5) -> SteadyCode.Seen {
      SteadyCode.Seen(text: text, center: CGPoint(x: x, y: 0.5))
    }
    var steady = SteadyCode()
    XCTAssertNil(steady.take([seen("soap")]))
    XCTAssertNil(steady.take([seen("soap")]))
    // Misread once, it starts over.
    XCTAssertNil(steady.take([seen("soup")]))
    XCTAssertNil(steady.take([seen("soap")]))
    XCTAssertNil(steady.take([]))
    XCTAssertNil(steady.take([seen("towel", 0.9), seen("soap")]))
    XCTAssertEqual(steady.take([seen("towel", 0.1), seen("soap", 0.4)]), "soap")
  }
}
