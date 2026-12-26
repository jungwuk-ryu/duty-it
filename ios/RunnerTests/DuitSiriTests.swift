import XCTest

@testable import Runner

/// The parts of Siri's answers that must read the API as the Flutter app
/// does: Korean times, deadlines, keywords and the words Siri says.
@available(iOS 17.0, *)
final class DuitSiriTests: XCTestCase {
  private func seoul(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0)
    -> Date
  {
    DuitTime.calendar.date(
      from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
  }

  // 2026-12-15 is a Tuesday.
  private var now: Date { seoul(2026, 12, 15, 10) }

  func testBookmarkTargetsUseExactIDsAndExplicitStates() {
    XCTAssertEqual(DuitJSON.int(" 42 "), 42)
    XCTAssertEqual(DuitJSON.int(42.0), 42)
    XCTAssertNil(DuitJSON.int(42.5))
    XCTAssertNil(DuitJSON.int(true))
    XCTAssertNil(DuitJSON.int(NSNumber(value: UInt64.max)))
    XCTAssertEqual(DuitJSON.bookmarkState(["id": 42, "isBookmarked": false], for: 42), false)
    XCTAssertNil(DuitJSON.bookmarkState(["id": 42], for: 42))
    XCTAssertNil(DuitJSON.bookmarkState(["isBookmarked": false], for: 42))
    XCTAssertNil(DuitJSON.bookmarkState(["id": 43, "isBookmarked": true], for: 42))
    XCTAssertNil(DuitJSON.bookmarkState(["id": 42.5, "isBookmarked": true], for: 42))
    XCTAssertNil(DuitJSON.bookmarkState(["id": 42, "isBookmarked": "true"], for: 42))
    XCTAssertNil(DuitJSON.bookmarkState(["id": 42, "isBookmarked": 1], for: 42))
    for key in ["eventId", "jobPostingId"] {
      XCTAssertEqual(
        DuitJSON.bookmarkState(["isBookmarked": true], for: 42, toggleKey: key), true)
      XCTAssertEqual(
        DuitJSON.bookmarkState([key: "42", "isBookmarked": false], for: 42, toggleKey: key), false)
      XCTAssertNil(DuitJSON.bookmarkState([key: 43, "isBookmarked": true], for: 42, toggleKey: key))
    }
  }

  func testSpotlightDoesNotReplaceBookmarksFromPartialOrUnknownPages() {
    XCTAssertEqual(DuitJSON.bookmarkPage(["content": [1, 2]], decode: DuitJSON.int), [1, 2])
    XCTAssertEqual(DuitJSON.bookmarkPage([1, 2], decode: DuitJSON.int), [1, 2])
    XCTAssertEqual(DuitJSON.bookmarkPage(["content": []], decode: DuitJSON.int), [])
    XCTAssertNil(DuitJSON.bookmarkPage(["items": []], decode: DuitJSON.int))
    XCTAssertNil(DuitJSON.bookmarkPage(["content": [1, 2.5]], decode: DuitJSON.int))
  }

  func testTimesWithoutAnOffsetAreKoreanWallTime() {
    XCTAssertEqual(DuitTime.parse("2026-12-20T14:00:00"), seoul(2026, 12, 20, 14))
    XCTAssertEqual(DuitTime.parse("2026-12-20 14:00"), seoul(2026, 12, 20, 14))
    XCTAssertEqual(DuitTime.parse("2026-12-20"), seoul(2026, 12, 20))
    XCTAssertEqual(DuitTime.parse("2026-12-20T05:00:00.000Z"), seoul(2026, 12, 20, 14))
    XCTAssertEqual(DuitTime.parse("2026-12-20T14:00:00+09:00"), seoul(2026, 12, 20, 14))
    XCTAssertEqual(DuitTime.parse("2026-12-20T06:00:00+1000"), seoul(2026, 12, 20, 5))
    XCTAssertNil(DuitTime.parse("12월 20일"))
    XCTAssertNil(DuitTime.parse(nil))
  }

  func testServerAddressComesFromTheFlutterEnvFile() {
    let text = """
      # The app's settings
      export server = "https://api.example.com/"
      other=1
      """
    XCTAssertEqual(
      DuitEnvironment.dotEnvValue(named: "server", in: text), "https://api.example.com/")
    XCTAssertEqual(
      DuitEnvironment.dotEnvValue(named: "server", in: "server=https://a.example # note"),
      "https://a.example")
    XCTAssertNil(DuitEnvironment.dotEnvValue(named: "server", in: "servers=https://a.example"))
    XCTAssertEqual(
      DuitEnvironment.normalizedBase("https://api.example.com//"), "https://api.example.com")
    XCTAssertNil(DuitEnvironment.normalizedBase("ftp://api.example.com"))
  }

  func testQueriesEscapeEverythingButUnreservedCharacters() {
    XCTAssertEqual(DuitServer.encode("C++ 세미나"), "C%2B%2B%20%EC%84%B8%EB%AF%B8%EB%82%98")
    XCTAssertEqual(DuitServer.encode("a&b=c"), "a%26b%3Dc")
  }

  func testEventsReadAsTheAppReadsThem() throws {
    let event = try XCTUnwrap(
      DuitEvent(json: [
        "id": 7, "title": "  2026 간호 학술대회 ", "eventType": "CONFERENCE",
        "startAt": "2026-12-20T14:00:00", "endAt": "2026-12-20T18:00:00",
        "recruitmentEndAt": "2026-12-16T23:59:00", "host": ["name": "대한간호협회"],
        "isBookmarked": true,
      ]))
    XCTAssertEqual(event.title, "2026 간호 학술대회")
    XCTAssertEqual(event.type, .CONFERENCE)
    XCTAssertTrue(event.isBookmarked)
    XCTAssertEqual(event.periodText(now: now), "12월 20일 (일) 14:00 ~ 18:00")
    XCTAssertEqual(event.statusText(now: now), "내일 모집 마감")
    XCTAssertEqual(event.summaryLine(now: now), "컨퍼런스/학술대회 · 대한간호협회 · 내일 모집 마감")
    XCTAssertTrue(event.isRecruiting(now: now))
    XCTAssertFalse(event.isFinished(now: now))
    XCTAssertTrue(event.isFinished(now: seoul(2026, 12, 21)))

    let contest = try XCTUnwrap(
      DuitEvent(json: [
        "id": "8", "eventType": "SOMETHING_NEW", "recruitmentStartAt": "2026-12-18",
        "recruitmentEndAt": "2027-01-10",
      ]))
    XCTAssertEqual(contest.title, "?")
    XCTAssertEqual(contest.type, .ETC)
    XCTAssertNil(contest.periodText(now: now))
    XCTAssertEqual(contest.statusText(now: now), "12월 18일 (금) 모집 시작")
    XCTAssertEqual(contest.finishesAt, seoul(2027, 1, 10))
    XCTAssertNil(DuitEvent(json: ["title": "no id"]))

    // Applications closed this morning; the contest is over tomorrow.
    let closedToday = try XCTUnwrap(
      DuitEvent(json: ["id": 9, "recruitmentEndAt": "2026-12-15T09:00:00"]))
    XCTAssertFalse(closedToday.isFinished(now: now))
    XCTAssertEqual(closedToday.statusText(now: now), "모집 마감")
  }

  func testADeadlineThatNamesOnlyItsDayLastsThroughIt() throws {
    let contest = try XCTUnwrap(DuitEvent(json: ["id": 8, "recruitmentEndAt": "2026-12-16"]))
    XCTAssertEqual(contest.statusText(now: now), "내일 모집 마감")
    let thatDay = seoul(2026, 12, 16, 10)
    XCTAssertTrue(contest.isRecruiting(now: thatDay))
    XCTAssertEqual(contest.statusText(now: thatDay), "오늘 모집 마감")
    XCTAssertEqual(
      DuitCardSnippet(event: contest, now: thatDay).facts.map(\.text), ["오늘 모집 마감"])
    let nextDay = seoul(2026, 12, 17)
    XCTAssertFalse(contest.isRecruiting(now: nextDay))
    XCTAssertEqual(contest.statusText(now: nextDay), "종료된 행사")
  }

  func testSpotlightTextStaysTrueForDays() throws {
    let event = try XCTUnwrap(
      DuitEvent(json: [
        "id": 7, "title": "학술대회", "eventType": "CONFERENCE",
        "startAt": "2026-12-16T14:00:00", "endAt": "2026-12-16T18:00:00",
        "host": ["name": "대한간호협회"],
      ]))
    XCTAssertEqual(event.summaryLine(now: now), "컨퍼런스/학술대회 · 대한간호협회 · 내일 14:00 시작")
    XCTAssertEqual(
      event.lastingLine(now: now), "컨퍼런스/학술대회 · 대한간호협회 · 12월 16일 (수) 14:00 ~ 18:00")
    let contest = try XCTUnwrap(
      DuitEvent(json: ["id": 8, "eventType": "CONTEST", "recruitmentEndAt": "2027-01-10"]))
    XCTAssertEqual(contest.lastingLine(now: now), "공모전 · 2027년 1월 10일 (일) 모집 마감")

    // A type an administrator added keeps the server's name. Shortcuts see
    // it as the built-in type older clients see, which the server's `types`
    // filter also matches.
    let internship = try XCTUnwrap(
      DuitEvent(json: [
        "id": 10, "eventType": "TRAINING", "eventTypeCode": "INTERNSHIP",
        "eventTypeName": "인턴십·수련", "recruitmentEndAt": "2027-01-10",
      ]))
    XCTAssertEqual(internship.type, .TRAINING)
    XCTAssertEqual(internship.typeLabel, "인턴십·수련")
    let unmapped = try XCTUnwrap(
      DuitEvent(json: ["id": 12, "eventTypeCode": "INTERNSHIP", "recruitmentEndAt": "2027-01-10"]))
    XCTAssertEqual(unmapped.type, .ETC)
    XCTAssertEqual(internship.lastingLine(now: now), "인턴십·수련 · 2027년 1월 10일 (일) 모집 마감")
    let renamed = try XCTUnwrap(
      DuitEvent(json: [
        "id": 11, "eventTypeCode": "CONTEST", "eventTypeName": "공모전·대회",
        "recruitmentEndAt": "2027-01-10",
      ]))
    XCTAssertEqual(renamed.type, .CONTEST)
    XCTAssertEqual(renamed.typeLabel, "공모전·대회")

    var json: [String: Any] = [
      "id": 1, "title": "병동 간호사", "companyName": "듀잇병원", "location": "서울 강남구",
      "receiptCloseDt": "20261216",
    ]
    XCTAssertEqual(DuitJobPosting(json: json)?.summaryLine(now: now), "듀잇병원 · 서울 강남구 · 내일 마감")
    XCTAssertEqual(DuitJobPosting(json: json)?.lastingLine(now: now), "듀잇병원 · 서울 강남구 · 12월 16일 마감")
    json["receiptCloseDt"] = "상시채용"
    XCTAssertEqual(DuitJobPosting(json: json)?.lastingLine(now: now), "듀잇병원 · 서울 강남구 · 상시 채용")
  }

  func testPostingDeadlinesReadAsTheAppReadsThem() throws {
    var json: [String: Any] = [
      "id": 1, "wantedTitle": "병동 간호사 &amp; 수술실 &#40;신규&#x29;", "receiptCloseDt": "20261220",
      "company": ["corpNm": "듀잇병원"], "workRegion": "SEOUL", "workDistrict": "강남구",
    ]
    let posting = try XCTUnwrap(DuitJobPosting(json: json))
    XCTAssertEqual(posting.title, "병동 간호사 & 수술실 (신규)")
    XCTAssertEqual(posting.companyName, "듀잇병원")
    XCTAssertEqual(posting.location, "서울 강남구")
    XCTAssertEqual(posting.deadlineText(now: now), "5일 남음 (12월 20일 마감)")

    json["receiptCloseDt"] = "채용시까지"
    XCTAssertEqual(DuitJobPosting(json: json)?.deadlineText(now: now), "채용 시 마감")
    json["receiptCloseDt"] = "20261214"
    XCTAssertEqual(DuitJobPosting(json: json)?.isClosed(now: now), true)

    json["receiptCloseDt"] = nil
    json["closeType"] = "FIXED"
    json["expiresAt"] = "2026-12-16T23:59:00"
    XCTAssertEqual(DuitJobPosting(json: json)?.deadlineText(now: now), "내일 마감")
    XCTAssertEqual(DuitJobPosting(json: json)?.deadlineDate(now: now), seoul(2026, 12, 16, 23, 59))
    json["closeType"] = "ONGOING"
    XCTAssertEqual(DuitJobPosting(json: json)?.deadlineText(now: now), "상시 채용")
    // One that says nothing is not open all year.
    json["closeType"] = nil
    json["expiresAt"] = nil
    XCTAssertEqual(DuitJobPosting(json: json)?.deadlineText(now: now), "마감일 미등록")
    XCTAssertEqual(DuitJobPosting(json: json)?.isClosed(now: now), false)
    json["closeType"] = "ONGOING"

    json["location"] = "서울, 부산, 대구, 전남광주"
    XCTAssertEqual(DuitJobPosting(json: json)?.shortLocation, "서울 외 3곳")
    XCTAssertEqual(DuitJobPosting(json: json)?.summaryLine(now: now), "듀잇병원 · 서울 외 3곳 · 상시 채용")
    json["location"] = "서울특별시 강남구 테헤란로 1, 4층, 401호"
    XCTAssertEqual(DuitJobPosting(json: json)?.shortLocation, "서울특별시 강남구 테헤란로 1, 4층, 401호")
    json["location"] = nil
    json["isActive"] = false
    XCTAssertEqual(DuitJobPosting(json: json)?.isClosed(now: now), true)
  }

  func testEmptyInformationIsLeftOutAsInTheApp() throws {
    let posting = try XCTUnwrap(
      DuitJobPosting(json: [
        "id": 1, "salaryDescription": "월 300만원 ,  ", "careerDescription": "해당 없음",
        "educationName": "(없음)", "location": " - ", "workRegion": "BUSAN",
        "receiptCloseDt": "없음", "closeType": "ON_HIRE",
      ]))
    XCTAssertEqual(posting.salary, "월 300만원")
    XCTAssertNil(posting.career)
    XCTAssertNil(posting.education)
    XCTAssertEqual(posting.location, "부산")
    XCTAssertEqual(posting.deadlineText(now: now), "채용 시 마감")
  }

  func testAlarmsFindWhatTheyAreAbout() throws {
    let alarm = try XCTUnwrap(
      DuitAlarm(json: [
        "id": 3, "type": "RECRUITMENT_END", "isRead": false,
        "target": ["event": ["id": 7, "title": "학술대회"]],
      ]))
    XCTAssertEqual(alarm.kindLabel, "모집 마감")
    XCTAssertEqual(alarm.title, "학술대회")
    XCTAssertFalse(alarm.isRead)

    func program(_ type: String) throws -> DuitAlarm {
      try XCTUnwrap(
        DuitAlarm(json: [
          "id": 4, "type": type, "isRead": false,
          "target": [
            "targetType": "VOLUNTEER_PROGRAM",
            "volunteerProgram": ["id": 35, "title": "무료 진료소 간호 봉사"],
          ],
        ]))
    }
    XCTAssertEqual(try program("VOLUNTEER_SUBSCRIPTION_KEYWORD").title, "무료 진료소 간호 봉사")
    XCTAssertEqual(try program("VOLUNTEER_SUBSCRIPTION_KEYWORD").kindLabel, "새 봉사")
    XCTAssertEqual(try program("VOLUNTEER_SUBSCRIPTION_ORGANIZATION").kindLabel, "새 봉사")
    XCTAssertEqual(try program("VOLUNTEER_SUBSCRIPTION_REGION").kindLabel, "새 봉사")
    XCTAssertEqual(try program("VOLUNTEER_RECRUITMENT_END").kindLabel, "모집 마감")
    XCTAssertEqual(try program("VOLUNTEER_RECRUITMENT_START").kindLabel, "모집 재개")
    XCTAssertEqual(try program("SOMETHING_NEW").kindLabel, "새 알림")
  }

  func testKeywordsMatchAsTheServerDoes() {
    XCTAssertEqual(DuitKeyword.identity("  ICU  간호사! "), DuitKeyword.identity("간호사 icu"))
    XCTAssertEqual(DuitKeyword.identity("ＩＣＵ  ICU"), "icu")
    XCTAssertTrue(DuitKeyword.words("!!! ...").isEmpty)
    XCTAssertEqual(DuitKeyword.clean("  보수   교육 "), "보수 교육")
  }

  func testParticlesFollowTheLastSound() {
    XCTAssertEqual(KoreanParticle.subject("행사"), "가")
    XCTAssertEqual(KoreanParticle.subject("채용공고"), "가")
    XCTAssertEqual(KoreanParticle.subject("교육"), "이")
    XCTAssertEqual(KoreanParticle.object("세미나"), "를")
    XCTAssertEqual(KoreanParticle.topic("학술대회"), "는")
    XCTAssertEqual(KoreanParticle.subject("2026"), "이")
    XCTAssertEqual(KoreanParticle.subject("‘간호’"), "가")
    XCTAssertEqual(KoreanParticle.subject("ICU"), "이(가)")
    XCTAssertEqual(KoreanParticle.copula("대한간호협회"), "예요")
    XCTAssertEqual(KoreanParticle.copula("일정 미정"), "이에요")
    XCTAssertEqual(KoreanParticle.copula("ICN"), "이에요")
  }

  func testSiriReadsOutTheFirstFew() {
    XCTAssertEqual(
      DuitSpeech.list(["가", "나", "다", "라"]) { $0 }, "첫 번째, 가. 두 번째, 나. 세 번째, 다.")
    XCTAssertEqual(DuitSpeech.join("찾았어요.", ""), "찾았어요.")
    XCTAssertEqual(quoted("  긴   제목  "), "‘긴 제목’")
    XCTAssertEqual(quoted(String(repeating: "가", count: 50), limit: 10).count, 12)
  }

  func testSiriKeepsCalendarEventsUntilTheAppHasThem() {
    let key = "duit.siri.calendarRegistrations"
    let before = UserDefaults.standard.object(forKey: key)
    defer { UserDefaults.standard.set(before, forKey: key) }
    UserDefaults.standard.removeObject(forKey: key)

    DuitCalendarRegistrations.add(eventID: 1, calendarEventID: "a")
    DuitCalendarRegistrations.add(eventID: 2, calendarEventID: "b")
    let handed = DuitCalendarRegistrations.pending()
    XCTAssertEqual(handed, ["1": "a", "2": "b"])
    XCTAssertEqual(DuitCalendarRegistrations.pending(), handed)

    // Saved again while the app was taking the first copy in.
    DuitCalendarRegistrations.add(eventID: 2, calendarEventID: "c")
    DuitCalendarRegistrations.forget(handed)
    XCTAssertEqual(DuitCalendarRegistrations.pending(), ["2": "c"])
    DuitCalendarRegistrations.forget(["2": "c"])
    XCTAssertEqual(DuitCalendarRegistrations.pending(), [:])
    XCTAssertNil(UserDefaults.standard.object(forKey: key))

    UserDefaults.standard.set(["3": 123, "4": "d"], forKey: key)
    DuitCalendarRegistrations.add(eventID: 5, calendarEventID: "e")
    XCTAssertEqual(DuitCalendarRegistrations.pending(), ["4": "d", "5": "e"])
    DuitCalendarRegistrations.forget(["4": "d", "5": "e"])
    XCTAssertEqual(UserDefaults.standard.dictionary(forKey: key)?["3"] as? Int, 123)
  }

  func testAccountChangesAreCounted() {
    let before = DuitAccount.generation
    DuitAccount.accountChanged()
    XCTAssertEqual(DuitAccount.generation, before + 1)
  }

  func testCalendarCopiesCarryTheAppsLink() throws {
    let event = try XCTUnwrap(DuitEvent(json: ["id": 7, "host": ["name": "?"]]))
    XCTAssertEqual(
      DuitCalendar.notes(for: event),
      "주최: ?\n행사 상세: https://www.dutyit.net/visitEvent/7?openIn=app")
  }

  func testCalendarFindsVersion16RegistrationsWithoutShareLinks() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let primary = folder.appendingPathComponent("calendarServiceRegisteredEvents.gs")
    let backup = folder.appendingPathComponent("calendarServiceRegisteredEvents.bak")
    func saved(_ id: Int) throws -> String? {
      try DuitCalendar.appCalendarEventID(for: id, in: folder)
    }

    XCTAssertNil(try saved(42))
    try Data().write(to: primary)
    XCTAssertNil(try saved(42))
    try Data().write(to: backup)
    XCTAssertNil(try saved(42))
    try Data(#"{"42":"#.utf8).write(to: backup)
    XCTAssertThrowsError(try saved(42))
    try Data(#"{"42":"from-backup"}"#.utf8).write(to: backup)
    XCTAssertEqual(try saved(42), "from-backup")
    // The release's GetStorage box uses decimal event IDs as keys.
    try Data(#"{"42":"calendar-A","420":"calendar-B"}"#.utf8).write(to: primary)
    try Data(#"{"42":"older","4":"removed"}"#.utf8).write(to: backup)
    XCTAssertEqual(try saved(42), "calendar-A")
    XCTAssertEqual(try saved(420), "calendar-B")
    XCTAssertNil(try saved(4))

    try Data(#"{"42":"#.utf8).write(to: primary)
    XCTAssertEqual(try saved(42), "older")
    try Data().write(to: backup)
    XCTAssertThrowsError(try saved(42))
    try Data(#"{"42":{"newId":"calendar-C"}}"#.utf8).write(to: primary)
    XCTAssertThrowsError(try saved(42))
  }

  @available(iOS 26.0, *)
  @MainActor
  func testCardButtonsSayWhyNothingChanged() {
    XCTAssertEqual(
      DuitSnippetNotice.text(for: DuitSiriError.signInRequired), "듀잇 앱에서 로그인하면 북마크할 수 있어요.")
    XCTAssertEqual(DuitSnippetNotice.text(for: DuitSiriError.server("마감된 행사예요.")), "마감된 행사예요.")
    // Siri's own words ask to say it again, which does not fit a button.
    let retry = "북마크를 바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요."
    XCTAssertEqual(DuitSnippetNotice.text(for: DuitSiriError.accountChanged), retry)
    XCTAssertEqual(DuitSnippetNotice.text(for: URLError(.timedOut)), retry)

    let item = DuitSnippetNotice.Item.event(-1)
    DuitSnippetNotice.record(DuitSiriError.offline, for: item)
    XCTAssertEqual(
      DuitSnippetNotice.text(item), "인터넷에 연결되어 있지 않아 북마크를 바꾸지 못했어요.")
    XCTAssertNil(DuitSnippetNotice.text(.jobPosting(-1)))
    // A tap that worked, or was given up, takes the notice away.
    DuitSnippetNotice.record(CancellationError(), for: item)
    XCTAssertNil(DuitSnippetNotice.text(item))
    DuitSnippetNotice.record(DuitSiriError.offline, for: item)
    DuitSnippetNotice.record(nil, for: item)
    XCTAssertNil(DuitSnippetNotice.text(item))
  }

  @available(iOS 26.0, *)
  func testCardsShowBookmarksOnlyFromTheAccountsOwnCopies() throws {
    let given = try [1, 2, 3].map { try XCTUnwrap(DuitEvent(json: ["id": $0, "title": "given"])) }
    var latest = try XCTUnwrap(DuitEvent(json: ["id": 2, "title": "latest", "isBookmarked": true]))
    latest.title = "latest"
    let items = DuitSnippetData.items(given, latest: [latest])
    XCTAssertEqual(items.map(\.id), [1, 2, 3])
    XCTAssertEqual(items.map(\.record.title), ["given", "latest", "given"])
    XCTAssertEqual(items.map(\.isCurrent), [false, true, false])
  }

  func testCardsSayWhereAnEventStandsOnce() throws {
    func facts(_ json: [String: Any]) throws -> [String] {
      let event = try XCTUnwrap(DuitEvent(json: json))
      return DuitCardSnippet(event: event, now: now).facts.map(\.text)
    }
    let host = ["name": "대한간호협회"]
    XCTAssertEqual(
      try facts([
        "id": 1, "startAt": "2026-12-20T14:00:00", "endAt": "2026-12-20T18:00:00",
        "recruitmentEndAt": "2026-12-16T23:59:00", "host": host,
      ]),
      ["12월 20일 (일) 14:00 ~ 18:00", "내일 모집 마감", "대한간호협회"])
    XCTAssertEqual(
      try facts(["id": 2, "recruitmentStartAt": "2026-12-18", "recruitmentEndAt": "2027-01-10"]),
      ["모집 12월 18일 (금) ~ 2027년 1월 10일 (일)"])
    XCTAssertEqual(
      try facts([
        "id": 3, "startAt": "2026-12-20T14:00:00", "recruitmentEndAt": "2026-12-15T09:00:00",
      ]),
      ["12월 20일 (일) 14:00", "모집 마감"])
    XCTAssertEqual(
      try facts(["id": 4, "startAt": "2026-12-16T09:30:00", "host": host]),
      ["내일 09:30", "대한간호협회"])
    XCTAssertEqual(
      try facts(["id": 5, "startAt": "2026-12-14", "endAt": "2026-12-16"]),
      ["12월 14일 (월) ~ 내일", "진행 중"])
    XCTAssertEqual(
      try facts(["id": 6, "startAt": "2026-12-10", "recruitmentEndAt": "2026-12-01"]),
      ["12월 10일 (목)", "종료된 행사"])
    XCTAssertEqual(try facts(["id": 7]), ["일정 미정"])

    let posting = try XCTUnwrap(
      DuitJobPosting(json: [
        "id": 1, "title": "병동 간호사", "companyName": "듀잇병원", "location": "서울, 경기, 인천",
        "receiptCloseDt": "20261216",
      ]))
    XCTAssertEqual(
      DuitCardSnippet(jobPosting: posting, now: now).facts.map(\.text),
      ["듀잇병원", "서울 외 2곳", "내일 마감"])
  }

  func testListRowsReadAsBefore() throws {
    let event = try XCTUnwrap(
      DuitEvent(json: [
        "id": 3, "title": "세미나", "eventType": "SEMINAR", "host": ["name": "대한간호협회"],
        "startAt": "2026-12-16T09:30:00",
      ]))
    let row = DuitListSnippet.Row(event: event, now: now)
    XCTAssertEqual(row.id, "event-3")
    XCTAssertEqual(row.symbol, "book")
    XCTAssertEqual(row.title, "세미나")
    XCTAssertEqual(row.detail, event.summaryLine(now: now))
    XCTAssertEqual(DuitListSnippet(events: [event], emptyText: "").rows.map(\.id), ["event-3"])
  }
}
