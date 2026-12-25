import Foundation

/// A regular expression, as the Dart side writes it.
struct DuitPattern: @unchecked Sendable {
  private let regex: NSRegularExpression

  init(_ pattern: String) { regex = try! NSRegularExpression(pattern: pattern) }

  func matches(_ text: String) -> Bool { firstMatch(text) != nil }

  /// The text of each group of the first match, the whole match first.
  func firstMatch(_ text: String) -> [String?]? {
    regex.firstMatch(in: text, range: range(text)).map { groups($0, in: text) }
  }

  func removingFirst(from text: String) -> String {
    guard let match = regex.firstMatch(in: text, range: range(text)),
      let found = Range(match.range, in: text)
    else { return text }
    return text.replacingCharacters(in: found, with: "")
  }

  func replacingAll(in text: String, with replacement: String) -> String {
    regex.stringByReplacingMatches(in: text, range: range(text), withTemplate: replacement)
  }

  private func range(_ text: String) -> NSRange { NSRange(text.startIndex..., in: text) }

  private func groups(_ match: NSTextCheckingResult, in text: String) -> [String?] {
    (0..<match.numberOfRanges).map { index in
      Range(match.range(at: index), in: text).map { String(text[$0]) }
    }
  }
}

/// What kind of employer a posting is from: the Dart `FacilityType`.
enum DuitFacility: String, CaseIterable, Codable, Sendable {
  case hospital = "HOSPITAL"
  case careHospital = "CARE_HOSPITAL"
  case careFacility = "CARE_FACILITY"
  case other = "OTHER"

  var label: String {
    switch self {
    case .hospital: return "병원·의원"
    case .careHospital: return "요양병원"
    case .careFacility: return "요양원·복지시설"
    case .other: return "그 외"
    }
  }

  /// No hospitals, though their postings may have the word.
  private static let notHospital = DuitPattern("이송단|구급차|응급환자이송|동물 ?병원")
  private static let elderlyHospital = DuitPattern("요양 ?병원|노인병원|노인전문병원")
  private static let hospitals = DuitPattern("병원|의원|의료원|의학원|암센터|혈액원|보건소")
  /// Neither, though the industry they give may be health or care.
  private static let neither = DuitPattern("교육원|간호학원|산후조리원")
  private static let medicalIndustry = DuitPattern("병원|의원|의료업|보건업")
  private static let careFacilities = DuitPattern(
    "요양원|요양센터|복지|재가|주간보호|주야간|데이케어|방문|실버|양로|케어|노인")
  private static let careIndustry = DuitPattern("노인|복지|요양")

  static func of(company: String, title: String, industry: String) -> DuitFacility {
    let text = "\(company) \(title)"
    if notHospital.matches(text) { return .other }
    if elderlyHospital.matches(text) || industry.contains("요양 병원") { return .careHospital }
    if hospitals.matches(text) { return .hospital }
    if neither.matches(text) { return .other }
    let looksLikeCare = careFacilities.matches(text)
    if medicalIndustry.matches(industry) && !looksLikeCare { return .hospital }
    if looksLikeCare || careIndustry.matches(industry) { return .careFacility }
    return .other
  }
}

/// Short wording for the widgets: the Dart `WidgetText`. Both are held to
/// `test/fixtures/home_widgets.json`.
enum DuitWidgetText {
  private static let spaces = DuitPattern(#"\s+"#)
  private static let leadingMark = DuitPattern(#"^[\s★☆♥♡●○■□◆◇▶▷※*~!·•]+"#)
  private static let leadingBracket = DuitPattern(#"^(?:\[([^\[\]]*)\]|【([^【】]*)】)\s*(.*)$"#)
  private static let leadingSeparator = DuitPattern(#"^[\s\-–—:·|,_]+"#)
  /// Labels that say only that this is a notice.
  private static let label = DuitPattern(
    "^(?:[0-9]{4}년?|신규|상시|긴급|급구|추가|재|직원|채용|모집|공고|대행|구인|안내|공지|알림)*$")
  private static let shortestTitle = 6

  static func cleanTitle(_ title: String, owner: String) -> String {
    let line = line(title)
    let name = bare(owner)
    var clean = leadingMark.removingFirst(from: line)
    var kept: [String] = []
    while let match = leadingBracket.firstMatch(clean) {
      let text = self.line(match[1] ?? match[2] ?? "")
      let bareText = bare(text)
      let namesOwner = !bareText.isEmpty && name.contains(bareText)
      if !namesOwner && !label.matches(bareText) { kept.append(text) }
      clean = leadingMark.removingFirst(from: match[3] ?? "")
    }
    let result = (kept + [clean]).filter { !$0.isEmpty }.joined(separator: " ")
    return result.isEmpty ? line : result
  }

  static func eventTitle(_ title: String, host: String) -> String {
    let clean = cleanTitle(title, owner: host)
    let name = line(host)
    guard !name.isEmpty, clean.hasPrefix(name) else { return clean }
    let rest = leadingSeparator.removingFirst(from: String(clean.dropFirst(name.count)))
    return rest.count < shortestTitle ? clean : rest
  }

  private static let legalForm = DuitPattern(
    #"^(?:\((?:주|유|재|사|의|학|사복)\)|㈜|주식회사|유한회사|유한책임회사|합자회사|합명회사|"#
      + #"재단법인|사단법인|의료법인|학교법인|사회복지법인|협동조합)\s*"#)
  private static let trailingLegalForm = DuitPattern(#"\s*(?:\((?:주|유|재|사|의|학)\)|㈜)$"#)
  private static let namedInBrackets = DuitPattern(#"\(([^()]*(?:병\s?원|의원|요양원))\)$"#)
  private static let foundation = DuitPattern(#"^.*?재단\s*(?=.*(?:병원|의원|요양원))"#)

  static func organization(_ name: String) -> String {
    let line = line(name).replacingOccurrences(of: "（", with: "(")
      .replacingOccurrences(of: "）", with: ")")
    var plain = line
    while true {
      let next = legalForm.removingFirst(from: plain)
      if next == plain { break }
      plain = next
    }
    plain = trailingLegalForm.removingFirst(from: plain.isEmpty ? line : plain)
    if let inner = namedInBrackets.firstMatch(plain)?[1] { return self.line(inner) }
    return foundation.removingFirst(from: plain)
  }

  static func line(_ text: String) -> String {
    spaces.replacingAll(in: text, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func bare(_ text: String) -> String { spaces.replacingAll(in: text, with: "") }

  // MARK: Places

  private static let postalCode = DuitPattern(#"^(?:\([0-9]{5}\)|[0-9]{5})\s*"#)
  private static let regionSuffix = DuitPattern("(?:특별시|광역시|자치시|자치도|[시도])$")
  private static let district = DuitPattern("^[가-힣]+[시군구]$")
  private static let shortRegions = [
    "서울특별시": "서울", "부산광역시": "부산", "대구광역시": "대구", "인천광역시": "인천",
    "광주광역시": "광주", "대전광역시": "대전", "울산광역시": "울산", "세종특별자치시": "세종",
    "경기도": "경기", "강원도": "강원", "강원특별자치도": "강원", "충청북도": "충북",
    "충청남도": "충남", "전라북도": "전북", "전북특별자치도": "전북", "전라남도": "전남",
    "전남광주통합특별시": "전남광주",
    "경상북도": "경북", "경상남도": "경남", "제주특별자치도": "제주",
  ]

  /// "경남 김해시", or "서울 외 3곳" for a posting open in many regions.
  static func place(_ location: String) -> String {
    let address = postalCode.removingFirst(from: line(location))
    let places = address.split(separator: ",").map {
      $0.trimmingCharacters(in: .whitespaces)
    }
    // An address can hold commas too, but its parts are longer.
    if places.count > 1, places.allSatisfy({ !$0.isEmpty && $0.count <= 8 && !$0.contains(" ") }) {
      return "\(shortRegions[places[0]] ?? places[0]) 외 \(places.count - 1)곳"
    }
    let parts = address.split(separator: " ").map(String.init)
    guard let region = parts.first else { return "" }
    guard
      let short = shortRegions[region]
        ?? (shortRegions.values.contains(region) || regionSuffix.matches(region) ? region : nil)
    else { return address }
    if parts.count > 1, district.matches(parts[1]) { return "\(short) \(parts[1])" }
    return short == "세종" ? short : address
  }
}

/// The regions a widget can follow: the Dart `WidgetRegions`.
enum DuitRegions {
  /// In the order of the app's filter, which codes keep.
  static let codes = [
    "SEOUL", "GYEONGGI", "INCHEON", "DAEJEON", "SEJONG", "CHUNGNAM", "CHUNGBUK", "GWANGJU",
    "JEONNAM", "JEONBUK", "DAEGU", "GYEONGBUK", "BUSAN", "ULSAN", "GYEONGNAM", "GANGWON", "JEJU",
  ]

  /// Areas people commute within.
  private static let groups: [(name: String, codes: Set<String>)] = [
    ("전국", []),
    ("수도권", ["SEOUL", "GYEONGGI", "INCHEON"]),
    ("부울경", ["BUSAN", "ULSAN", "GYEONGNAM"]),
    ("대구·경북", ["DAEGU", "GYEONGBUK"]),
    ("광주·전남", ["GWANGJU", "JEONNAM"]),
    ("충청권", ["DAEJEON", "SEJONG", "CHUNGBUK", "CHUNGNAM"]),
  ]

  /// Comma-separated codes, without any that is not a region.
  static func parse(_ text: String) -> Set<String> {
    Set(text.split(separator: ",").map(String.init)).intersection(codes)
  }

  static func inOrder(_ regions: Set<String>) -> [String] { codes.filter(regions.contains) }

  static func join(_ regions: Set<String>) -> String {
    inOrder(regions).joined(separator: ",")
  }

  static func label(_ regions: Set<String>) -> String {
    if let group = groups.first(where: { $0.codes == regions }) { return group.name }
    let names = inOrder(regions).compactMap { DuitJobPosting.regionNames[$0] }
    guard let first = names.first else { return "전국" }
    return names.count == 1 ? first : "\(first) 외 \(names.count - 1)곳"
  }

  /// What the widget's settings offer, wider areas first.
  static let choices: [Set<String>] = {
    let order = [
      "", "SEOUL,GYEONGGI,INCHEON", "SEOUL", "GYEONGGI", "INCHEON", "BUSAN,ULSAN,GYEONGNAM",
      "BUSAN", "ULSAN", "GYEONGNAM", "DAEGU,GYEONGBUK", "DAEGU", "GYEONGBUK", "GWANGJU,JEONNAM",
      "GWANGJU", "JEONNAM", "JEONBUK", "DAEJEON,SEJONG,CHUNGBUK,CHUNGNAM", "DAEJEON", "SEJONG",
      "CHUNGBUK", "CHUNGNAM", "GANGWON", "JEJU",
    ]
    return order.map(parse)
  }()
}
