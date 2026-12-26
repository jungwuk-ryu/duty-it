import Foundation

// MARK: - JSON

/// Reads the API's JSON as forgivingly as the Flutter models do.
enum DuitJSON {
  static func object(_ value: Any?) -> [String: Any]? { value as? [String: Any] }

  /// A non-blank, trimmed string.
  static func string(_ value: Any?) -> String? {
    switch value {
    case let text as String:
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? nil : trimmed
    case let number as NSNumber where !isBoolean(number):
      return number.stringValue
    default:
      return nil
    }
  }

  static func int(_ value: Any?) -> Int? {
    switch value {
    case let number as NSNumber where !isBoolean(number): return Int(exactly: number)
    case let text as String: return Int(text.trimmingCharacters(in: .whitespaces))
    default: return nil
    }
  }

  /// A toggle must be based on the actual state of the requested item.
  /// Detail responses carry an ID. Older toggle responses carry only a
  /// boolean, while newer ones may identify the event or job as well.
  static func bookmarkState(_ value: Any?, for id: Int, toggleKey: String? = nil) -> Bool? {
    guard let row = object(value), let state = row["isBookmarked"] as? NSNumber,
      isBoolean(state)
    else { return nil }
    let key = toggleKey ?? "id"
    if toggleKey == nil || row[key] != nil {
      guard int(row[key]) == id else { return nil }
    }
    return state.boolValue
  }

  /// Spotlight replaces its saved bookmarks from a complete response.
  /// A changed envelope or an undecodable item is not an empty list.
  static func bookmarkPage<T>(_ value: Any?, decode: (Any?) -> T?) -> [T]? {
    guard let items = (value as? [Any]) ?? (object(value)?["content"] as? [Any]) else {
      return nil
    }
    let records = items.compactMap(decode)
    return records.count == items.count ? records : nil
  }

  static func bool(_ value: Any?) -> Bool? {
    switch value {
    case let number as NSNumber: return number.boolValue
    case let text as String:
      switch text.lowercased() {
      case "true": return true
      case "false": return false
      default: return nil
      }
    default: return nil
    }
  }

  /// The first non-blank string among [keys], as the app's `readValue`s pick.
  static func first(_ object: [String: Any], _ keys: String...) -> String? {
    for key in keys {
      if let value = string(object[key]) { return value }
    }
    return nil
  }

  /// A page's items: its `content`, or the body itself when it is a list.
  static func list(_ value: Any?) -> [Any] {
    if let items = value as? [Any] { return items }
    return (object(value)?["content"] as? [Any]) ?? []
  }

  static func httpURL(_ value: Any?) -> URL? {
    guard let text = string(value), let url = URL(string: text), url.host != nil,
      let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http"
    else { return nil }
    return url
  }

  private static func isBoolean(_ number: NSNumber) -> Bool {
    CFGetTypeID(number) == CFBooleanGetTypeID()
  }
}

// MARK: - Time

/// The API's times, which are Korean wall time unless they say otherwise.
enum DuitTime {
  static let seoul = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600)!

  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = seoul
    calendar.locale = Locale(identifier: "ko_KR")
    return calendar
  }()

  private static let pattern = try! NSRegularExpression(
    pattern:
      #"^(\d{4})-(\d{2})-(\d{2})(?:[Tt ](\d{2}):(\d{2})(?::(\d{2})(?:[.,](\d+))?)?)?\s*(Z|z|[+-]\d{2}(?::?\d{2})?)?$"#
  )

  /// The Flutter app's `parseEventTimestamp`: a value without an offset is
  /// Korean wall time, and a bare date stands for its midnight.
  static func parse(_ value: Any?) -> Date? {
    guard let raw = DuitJSON.string(value),
      let match = pattern.firstMatch(in: raw, range: NSRange(raw.startIndex..., in: raw))
    else { return nil }
    func group(_ index: Int) -> String? {
      guard let range = Range(match.range(at: index), in: raw) else { return nil }
      return String(raw[range])
    }
    var components = DateComponents()
    components.year = group(1).flatMap { Int($0) }
    components.month = group(2).flatMap { Int($0) }
    components.day = group(3).flatMap { Int($0) }
    components.hour = group(4).flatMap { Int($0) } ?? 0
    components.minute = group(5).flatMap { Int($0) } ?? 0
    components.second = group(6).flatMap { Int($0) } ?? 0
    if let fraction = group(7) {
      let digits = String(fraction.prefix(9)).padding(toLength: 9, withPad: "0", startingAt: 0)
      components.nanosecond = Int(digits)
    }

    var zone = seoul
    if let offset = group(8) {
      if offset == "Z" || offset == "z" {
        zone = TimeZone(secondsFromGMT: 0)!
      } else {
        let sign = offset.hasPrefix("-") ? -1 : 1
        let digits = offset.dropFirst().filter(\.isNumber)
        let hours = Int(digits.prefix(2)) ?? 0
        let minutes = digits.count > 2 ? Int(digits.dropFirst(2)) ?? 0 : 0
        zone = TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60)) ?? seoul
      }
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar.date(from: components)
  }

  /// A Korean date written with eight digits somewhere in it, such as
  /// `20261220` or `2026-12-20`, at its midnight.
  static func compactDate(_ text: String) -> Date? {
    let digits = text.filter(\.isNumber)
    guard digits.count == 8, let year = Int(digits.prefix(4)),
      let month = Int(digits.dropFirst(4).prefix(2)), let day = Int(digits.suffix(2))
    else { return nil }
    // November 31 does not exist, and must not read as December 1.
    let date = DateComponents(year: year, month: month, day: day)
    return date.isValidDate(in: calendar) ? calendar.date(from: date) : nil
  }
}

// MARK: - Speech and display

enum DuitFormat {
  /// Whole Korean days from today to the Korean date of [date].
  static func daysUntil(_ date: Date, now: Date = Date()) -> Int {
    let calendar = DuitTime.calendar
    return calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
    ).day ?? 0
  }

  /// A time at midnight, or the minute before it, stands for the whole day.
  static func isWholeDay(_ date: Date) -> Bool {
    let parts = DuitTime.calendar.dateComponents([.hour, .minute], from: date)
    return (parts.hour == 0 && parts.minute == 0) || (parts.hour == 23 && parts.minute == 59)
  }

  private static func formatter(_ format: String) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.calendar = DuitTime.calendar
    formatter.locale = Locale(identifier: "ko_KR")
    formatter.timeZone = DuitTime.seoul
    formatter.dateFormat = format
    return formatter
  }

  private static let dayFormatter = formatter("M월 d일 (E)")
  private static let yearDayFormatter = formatter("yyyy년 M월 d일 (E)")
  private static let shortDayFormatter = formatter("M월 d일")
  private static let clockFormatter = formatter("HH:mm")

  /// 오늘, 내일, or the date, with its year when that is not this year.
  /// Text kept for days, as Spotlight keeps it, is not [relative]: it always
  /// names the date.
  static func day(_ date: Date, now: Date = Date(), relative: Bool = true) -> String {
    if relative {
      switch daysUntil(date, now: now) {
      case 0: return "오늘"
      case 1: return "내일"
      default: break
      }
    }
    let calendar = DuitTime.calendar
    let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
    return (sameYear ? dayFormatter : yearDayFormatter).string(from: date)
  }

  /// The day, with its time unless it stands for the whole day.
  static func dayAndTime(_ date: Date, now: Date = Date(), relative: Bool = true) -> String {
    let day = day(date, now: now, relative: relative)
    return isWholeDay(date) ? day : "\(day) \(clock(date))"
  }

  static func shortDay(_ date: Date) -> String { shortDayFormatter.string(from: date) }

  static func clock(_ date: Date) -> String { clockFormatter.string(from: date) }

  /// `yyyy-MM-dd` of a day the user named, in the device's own calendar, as
  /// the app's filters send it.
  static func isoDate(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
  }

  /// The time since an alarm was sent, as the alarm list says it.
  static func sentTime(_ date: Date, now: Date = Date()) -> String {
    let daysAgo = -daysUntil(date, now: now)
    switch daysAgo {
    case ...0: return "오늘 \(clock(date))"
    case 1: return "어제 \(clock(date))"
    default: return day(date, now: now)
    }
  }
}

/// Korean particles that depend on whether a word ends in a consonant.
enum KoreanParticle {
  /// Whether the last spoken sound of [word] is a consonant, or nil when
  /// that cannot be told, as with a Latin word.
  static func endsWithConsonant(_ word: String) -> Bool? {
    for scalar in word.unicodeScalars.reversed() {
      let value = scalar.value
      if (0xAC00...0xD7A3).contains(value) { return (value - 0xAC00) % 28 != 0 }
      if let digit = Int(String(scalar)), scalar.isASCII {
        // 영 일 이 삼 사 오 육 칠 팔 구
        return [true, true, false, true, false, false, true, true, true, false][digit]
      }
      if scalar.properties.isAlphabetic { return nil }
      // Skip closing quotes, brackets and punctuation.
    }
    return nil
  }

  /// 을 or 를.
  static func object(_ word: String) -> String {
    endsWithConsonant(word).map { $0 ? "을" : "를" } ?? "을(를)"
  }

  /// 이 or 가.
  static func subject(_ word: String) -> String {
    endsWithConsonant(word).map { $0 ? "이" : "가" } ?? "이(가)"
  }

  /// 은 or 는.
  static func topic(_ word: String) -> String {
    endsWithConsonant(word).map { $0 ? "은" : "는" } ?? "은(는)"
  }

  /// 이에요 or 예요, which ends a sentence Siri says aloud.
  static func copula(_ word: String) -> String {
    endsWithConsonant(word) == false ? "예요" : "이에요"
  }
}

/// A title as said in a sentence: quoted, and short enough to hear.
func quoted(_ title: String, limit: Int = 40) -> String {
  let clean = title.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    .trimmingCharacters(in: .whitespaces)
  let short = clean.count > limit ? String(clean.prefix(limit - 1)) + "…" : clean
  return "‘\(short)’"
}

// MARK: - Events

/// The event types every DuIt server has had, with their names and symbols.
/// An administrator can add types; those read as `ETC` here and keep the
/// name the server sends with the event.
enum DuitEventType: String, CaseIterable {
  case CONFERENCE, SEMINAR, WEBINAR, WORKSHOP, CONTEST, CONTINUING_EDUCATION, EDUCATION
  case VOLUNTEER, TRAINING, SUPPORTERS, ETC

  var label: String {
    switch self {
    case .CONFERENCE: return "컨퍼런스/학술대회"
    case .SEMINAR: return "세미나"
    case .WEBINAR: return "웨비나"
    case .WORKSHOP: return "워크숍"
    case .CONTEST: return "공모전"
    case .CONTINUING_EDUCATION: return "보수교육"
    case .EDUCATION: return "교육"
    case .VOLUNTEER: return "봉사"
    case .TRAINING: return "연수"
    case .SUPPORTERS: return "서포터즈"
    case .ETC: return "기타"
    }
  }

  var symbol: String {
    switch self {
    case .CONFERENCE: return "person.3"
    case .SEMINAR, .EDUCATION, .CONTINUING_EDUCATION: return "book"
    case .WEBINAR: return "play.rectangle"
    case .WORKSHOP: return "hammer"
    case .CONTEST: return "trophy"
    case .VOLUNTEER: return "heart"
    case .TRAINING: return "airplane"
    case .SUPPORTERS: return "megaphone"
    case .ETC: return "calendar"
    }
  }
}

/// An event as the app's `Event` model reads it.
struct DuitEvent: Hashable, Sendable {
  let id: Int
  var title: String
  var startAt: Date?
  var endAt: Date?
  var recruitmentStartAt: Date?
  var recruitmentEndAt: Date?
  var thumbnail: URL?
  var type: DuitEventType
  /// The server's name for the event's type, when it sent one.
  var typeName: String?
  var hostName: String
  var isBookmarked: Bool
  /// The detail's `eventStatus`; lists leave it out.
  var status: String?

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let id = DuitJSON.int(object["id"]), id > 0 else {
      return nil
    }
    self.id = id
    title = DuitJSON.string(object["title"]) ?? "?"
    startAt = DuitTime.parse(object["startAt"])
    endAt = DuitTime.parse(object["endAt"])
    recruitmentStartAt = DuitTime.parse(object["recruitmentStartAt"])
    recruitmentEndAt = DuitTime.parse(object["recruitmentEndAt"])
    thumbnail = DuitJSON.httpURL(object["thumbnail"])
    // The exact type when it is a built-in one. A type added later is the
    // built-in type the server shows older clients for it (`eventType`),
    // which the server's `types` filter also matches. A server before the
    // type list, and a record from before it, send only `eventType`.
    type =
      DuitJSON.string(object["eventTypeCode"]).flatMap(DuitEventType.init(rawValue:))
      ?? DuitJSON.string(object["eventType"]).flatMap(DuitEventType.init(rawValue:))
      ?? .ETC
    typeName = DuitJSON.string(object["eventTypeName"])
    let host = DuitJSON.string(DuitJSON.object(object["host"])?["name"])
    hostName = host == "?" ? "" : host ?? ""
    isBookmarked = DuitJSON.bool(object["isBookmarked"]) ?? false
    status = DuitJSON.string(object["eventStatus"])
  }

  /// The type as people see it: the server's name, else the built-in one.
  var typeLabel: String { typeName ?? type.label }

  /// Contests and supporters recruit without an event period of their own.
  var hasEventPeriod: Bool { startAt != nil }

  /// When it is over: the end of the event, or of applications without one.
  var finishesAt: Date? { hasEventPeriod ? endAt ?? startAt : recruitmentEndAt }

  func isFinished(now: Date = Date()) -> Bool {
    guard let finishesAt else { return false }
    return DuitFormat.daysUntil(finishesAt, now: now) < 0
  }

  /// Whether applications are over. A deadline at midnight, or the minute
  /// before it, stands for its whole day, as it does on the widgets.
  func isRecruitmentOver(now: Date) -> Bool {
    guard let end = recruitmentEndAt else { return false }
    return now >= DuitWidgetDate(kind: .closes, at: end).passesAt
  }

  /// Whether applications are open now.
  func isRecruiting(now: Date = Date()) -> Bool {
    guard recruitmentEndAt != nil, !isRecruitmentOver(now: now) else { return false }
    return recruitmentStartAt.map { $0 <= now } ?? true
  }

  /// When the event takes place, such as `12월 20일 (토) 14:00 ~ 18:00`.
  func periodText(now: Date = Date(), relative: Bool = true) -> String? {
    guard let start = startAt else { return nil }
    let from = DuitFormat.dayAndTime(start, now: now, relative: relative)
    guard let end = endAt, end > start else { return from }
    if DuitFormat.daysUntil(end, now: start) == 0 {
      return DuitFormat.isWholeDay(end) ? from : "\(from) ~ \(DuitFormat.clock(end))"
    }
    return "\(from) ~ \(DuitFormat.dayAndTime(end, now: now, relative: relative))"
  }

  /// What matters most about it now, in a few words.
  func statusText(now: Date = Date()) -> String {
    if isFinished(now: now) { return "종료된 행사" }
    if let end = recruitmentEndAt, !isRecruitmentOver(now: now) {
      if let open = recruitmentStartAt, now < open {
        return "\(DuitFormat.day(open, now: now)) 모집 시작"
      }
      return "\(DuitFormat.dayAndTime(end, now: now)) 모집 마감"
    }
    if let start = startAt {
      if now < start { return "\(DuitFormat.dayAndTime(start, now: now)) 시작" }
      return "진행 중"
    }
    // Applications closed earlier today; the event is over tomorrow.
    if recruitmentEndAt != nil { return "모집 마감" }
    return "일정 미정"
  }

  /// The line under its title: type, host and the status.
  func summaryLine(now: Date = Date()) -> String {
    [typeLabel, hostName, statusText(now: now)].filter { !$0.isEmpty }.joined(separator: " · ")
  }

  /// The line Spotlight keeps for days: its dates, never 오늘 or 내일.
  func lastingLine(now: Date = Date()) -> String {
    let when =
      periodText(now: now, relative: false)
      ?? recruitmentEndAt.map { "\(DuitFormat.dayAndTime($0, now: now, relative: false)) 모집 마감" }
    return [typeLabel, hostName, when ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
  }
}

// MARK: - Job postings

/// When a posting stops taking applications, as the app's `closeLabel` reads it.
enum DuitJobDeadline: Hashable, Sendable {
  case closed
  case onHire
  case ongoing
  case on(Date)
  case text(String)
}

/// A job posting as the app's `JobPosting` model reads it.
struct DuitJobPosting: Hashable, Sendable {
  let id: Int
  var title: String
  var companyName: String
  var location: String
  var employment: String?
  var career: String?
  var education: String?
  var salary: String?
  var postingURL: URL?
  var receiptClose: String?
  var closeType: String
  var expiresAt: Date?
  var postedAt: Date?
  var isActive: Bool
  var isBookmarked: Bool

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let id = DuitJSON.int(object["id"]), id > 0 else {
      return nil
    }
    let company = DuitJSON.object(object["company"])
    self.id = id
    title = Self.decodeEntities(DuitJSON.first(object, "title", "wantedTitle") ?? "?")
    companyName =
      DuitJSON.first(object, "companyName", "corpNm") ?? DuitJSON.string(company?["corpNm"]) ?? ""
    location = Self.locationText(object)
    employment =
      Self.inline(DuitJSON.first(object, "employmentName", "empTpNm"))
      ?? DuitJSON.string(object["employmentType"]).flatMap { Self.employmentNames[$0] }
    career = Self.inline(DuitJSON.first(object, "careerDescription", "enterTpNm"))
    education =
      Self.inline(DuitJSON.first(object, "educationName", "eduNm"))
      ?? DuitJSON.string(object["educationLevel"]).flatMap { Self.educationNames[$0] }
    // As the app's `salaryText`, without the comma some sources end it with.
    salary = Self.inline(
      DuitJSON.first(object, "salaryDescription", "salTpNm")?.replacingOccurrences(
        of: #",\s*$"#, with: "", options: .regularExpression))
    postingURL = DuitJSON.httpURL(DuitJSON.first(object, "postingUrl", "dtlRecrContUrl"))
    receiptClose = Self.inline(DuitJSON.string(object["receiptCloseDt"]))
    closeType = DuitJSON.string(object["closeType"]) ?? ""
    expiresAt = DuitTime.parse(object["expiresAt"])
    postedAt = DuitTime.parse(object["postedAt"])
    isActive = DuitJSON.bool(object["isActive"]) ?? true
    isBookmarked = DuitJSON.bool(object["isBookmarked"]) ?? false
  }

  func deadline(now: Date = Date()) -> DuitJobDeadline {
    if let text = receiptClose {
      if text.contains("상시") { return .ongoing }
      if text.contains("채용시") { return .onHire }
      guard let date = DuitTime.compactDate(text) else { return .text(text) }
      return DuitFormat.daysUntil(date, now: now) < 0 ? .closed : .on(date)
    }
    switch closeType {
    case "ON_HIRE": return .onHire
    case "ONGOING": return .ongoing
    default:
      guard let expiresAt else { return .text("마감일 미등록") }
      return DuitFormat.daysUntil(expiresAt, now: now) < 0 ? .closed : .on(expiresAt)
    }
  }

  /// The app's `isClosed`: inactive, or past a deadline it has.
  func isClosed(now: Date = Date()) -> Bool {
    if !isActive { return true }
    if case .closed = deadline(now: now) { return true }
    return false
  }

  /// The deadline in words, such as `3일 남음 (12월 20일 마감)`.
  func deadlineText(now: Date = Date()) -> String {
    if !isActive { return "마감된 공고" }
    switch deadline(now: now) {
    case .closed: return "마감된 공고"
    case .onHire: return "채용 시 마감"
    case .ongoing: return "상시 채용"
    case .text(let text): return text
    case .on(let date):
      switch DuitFormat.daysUntil(date, now: now) {
      case 0: return "오늘 마감"
      case 1: return "내일 마감"
      case let days: return "\(days)일 남음 (\(DuitFormat.shortDay(date)) 마감)"
      }
    }
  }

  /// The deadline date, when it has one that has not passed.
  func deadlineDate(now: Date = Date()) -> Date? {
    if case .on(let date) = deadline(now: now) { return date }
    return nil
  }

  /// The location in a few words. A posting open in many regions names the
  /// first and counts the rest, as `서울 외 16곳`, so that its deadline still
  /// fits and Siri does not read out every region.
  var shortLocation: String {
    let parts = location.split(separator: ",").map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    // An address can hold commas too, but its parts are longer.
    guard parts.count > 2, parts.allSatisfy({ !$0.isEmpty && $0.count <= 8 }) else {
      return location
    }
    return "\(parts[0]) 외 \(parts.count - 1)곳"
  }

  func summaryLine(now: Date = Date()) -> String {
    [companyName, shortLocation, deadlineText(now: now)].filter { !$0.isEmpty }.joined(
      separator: " · ")
  }

  /// The line Spotlight keeps for days: the deadline's date, not the days
  /// left until it.
  func lastingLine(now: Date = Date()) -> String {
    var deadline = deadlineText(now: now)
    if isActive, let date = deadlineDate(now: now) {
      deadline = "\(DuitFormat.shortDay(date)) 마감"
    }
    return [companyName, shortLocation, deadline].filter { !$0.isEmpty }.joined(separator: " · ")
  }

  static let regionNames: [String: String] = [
    "SEOUL": "서울", "BUSAN": "부산", "DAEGU": "대구", "INCHEON": "인천", "GWANGJU": "광주",
    "DAEJEON": "대전", "ULSAN": "울산", "SEJONG": "세종", "GYEONGGI": "경기", "GANGWON": "강원",
    "CHUNGBUK": "충북", "CHUNGNAM": "충남", "JEONBUK": "전북", "JEONNAM": "전남",
    "GYEONGBUK": "경북", "GYEONGNAM": "경남", "JEJU": "제주", "ETC": "기타",
  ]

  private static let employmentNames: [String: String] = [
    "FULL_TIME": "정규직", "CONTRACT": "계약직", "PART_TIME": "아르바이트", "DISPATCH": "파견직",
    "INTERN": "인턴", "ETC": "기타",
  ]

  private static let educationNames: [String: String] = [
    "NONE": "학력무관", "HIGH_SCHOOL": "고졸", "ASSOCIATE": "전문학사", "BACHELOR": "학사",
    "MASTER": "석사", "DOCTOR": "박사",
  ]

  /// The app's `locationText`: the address, else the region and district.
  private static func locationText(_ object: [String: Any]) -> String {
    let region = DuitJSON.string(object["workRegion"])
    let regionCode = region?.uppercased()
    if let location = inline(DuitJSON.string(object["location"])) { return location }
    if let region, let regionCode, regionNames[regionCode] == nil, regionCode != "UNKNOWN",
      let location = inline(region)
    {
      return location
    }
    let name = regionCode.flatMap { regionNames[$0] } ?? ""
    let district = inline(DuitJSON.string(object["workDistrict"])) ?? ""
    return [name, district].filter { !$0.isEmpty }.joined(separator: " ")
  }

  /// The app's `_cleanInline`: one line, and nothing for 없음 or 해당없음.
  private static func inline(_ value: String?) -> String? {
    guard let value else { return nil }
    let cleaned = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespaces)
    let bare = cleaned.replacingOccurrences(
      of: #"[\s,()/-]"#, with: "", options: .regularExpression)
    guard !bare.isEmpty, bare != "없음", bare != "해당없음" else { return nil }
    return cleaned
  }

  private static let entityPattern = try! NSRegularExpression(
    pattern: "&(#(?:[xX][0-9a-fA-F]+|[0-9]+)|[a-zA-Z][a-zA-Z0-9]+);")
  private static let entityNames = [
    "amp": "&", "apos": "'", "gt": ">", "lt": "<", "nbsp": " ", "quot": "\"",
  ]

  /// The posting titles carry HTML entities, which the app decodes.
  static func decodeEntities(_ text: String) -> String {
    let source = text as NSString
    var result = ""
    var cursor = 0
    for match in entityPattern.matches(in: text, range: NSRange(location: 0, length: source.length))
    {
      result += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
      let entity = source.substring(with: match.range(at: 1))
      var replacement: String?
      if entity.hasPrefix("#") {
        let isHex = entity.count > 2 && entity.dropFirst().first.map { $0 == "x" || $0 == "X" } == true
        let digits = entity.dropFirst(isHex ? 2 : 1)
        if let code = UInt32(digits, radix: isHex ? 16 : 10), let scalar = Unicode.Scalar(code) {
          replacement = String(Character(scalar))
        }
      } else {
        replacement = entityNames[entity] ?? entityNames[entity.lowercased()]
      }
      result += replacement ?? source.substring(with: match.range)
      cursor = match.range.location + match.range.length
    }
    result += source.substring(from: cursor)
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

// MARK: - Alarms

/// One of the account's alarms, as the alarm list shows it.
struct DuitAlarm: Hashable, Sendable {
  let id: Int
  var type: String
  var isRead: Bool
  var event: DuitEvent?
  var job: DuitJobPosting?
  /// The title of the volunteer program it is about.
  var programTitle: String?
  var createdAt: Date?

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let id = DuitJSON.int(object["id"]) else {
      return nil
    }
    let target = DuitJSON.object(object["target"])
    self.id = id
    type = DuitJSON.string(object["type"]) ?? ""
    isRead = DuitJSON.bool(object["isRead"]) ?? true
    event = DuitEvent(json: object["event"] ?? target?["event"])
    job = DuitJobPosting(json: object["jobPosting"] ?? target?["jobPosting"])
    let program = DuitJSON.object(object["volunteerProgram"] ?? target?["volunteerProgram"])
    programTitle = DuitJSON.string(program?["title"])
    createdAt = DuitTime.parse(object["createdAt"])
  }

  /// What happened, as the alarm list labels it.
  var kindLabel: String {
    switch type {
    case "EVENT_START": return "행사 시작"
    case "RECRUITMENT_START": return "모집 시작"
    case "RECRUITMENT_END": return "모집 마감"
    case "EVENT_SUBSCRIPTION_KEYWORD", "EVENT_SUBSCRIPTION_HOST", "EVENT_SUBSCRIPTION_TYPE":
      return "새 행사"
    case "JOB_SUBSCRIPTION_KEYWORD", "JOB_SUBSCRIPTION_COMPANY": return "새 채용공고"
    case "VOLUNTEER_SUBSCRIPTION_ORGANIZATION", "VOLUNTEER_SUBSCRIPTION_KEYWORD",
      "VOLUNTEER_SUBSCRIPTION_REGION":
      return "새 봉사"
    case "VOLUNTEER_RECRUITMENT_END": return "모집 마감"
    case "VOLUNTEER_RECRUITMENT_START": return "모집 재개"
    default: return "새 알림"
    }
  }

  var title: String { event?.title ?? job?.title ?? programTitle ?? "새 알림이 있어요" }
}

// MARK: - Alarm conditions

struct DuitSubscription: Hashable, Sendable {
  let id: Int
  var type: String
  var keyword: String?

  init?(json: Any?) {
    guard let object = DuitJSON.object(json), let id = DuitJSON.int(object["id"]),
      let type = DuitJSON.string(object["type"])
    else { return nil }
    self.id = id
    self.type = type
    keyword = DuitJSON.string(object["keyword"])
  }
}

/// The server's keyword rule (KeywordMatcher), as the app's
/// `SubscriptionKeyword` reads it: case, spacing and punctuation do not count.
enum DuitKeyword {
  static let maxLength = 50

  /// Trimmed, with single spaces, as the keyword is stored.
  static func clean(_ keyword: String) -> String {
    keyword.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Lower case, letters and digits only; full-width forms read as usual ones.
  static func normalize(_ text: String) -> String {
    var folded = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
      if (0xFF01...0xFF5E).contains(scalar.value), let narrow = Unicode.Scalar(scalar.value - 0xFEE0) {
        folded.append(narrow)
      } else {
        folded.append(scalar)
      }
    }
    return String(
      String.UnicodeScalarView(
        String(folded).lowercased().unicodeScalars.filter { scalar in
          switch scalar.properties.generalCategory {
          case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter,
            .otherLetter, .decimalNumber, .letterNumber, .otherNumber:
            return true
          default:
            return false
          }
        }))
  }

  /// The keyword's distinct words, without those with no letter or digit.
  static func words(_ keyword: String) -> [String] {
    var seen = Set<String>()
    return keyword.split(whereSeparator: \.isWhitespace).compactMap { word in
      let normalized = normalize(String(word))
      guard !normalized.isEmpty, seen.insert(normalized).inserted else { return nil }
      return normalized
    }
  }

  /// Two keywords with the same words are one alarm condition.
  static func identity(_ keyword: String) -> String { words(keyword).sorted().joined(separator: " ") }
}
