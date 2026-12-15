import AppIntents

/// The app's event types, with the words people say for them.
@available(iOS 17.0, *)
enum EventCategory: String, AppEnum {
  case conference = "CONFERENCE"
  case seminar = "SEMINAR"
  case webinar = "WEBINAR"
  case workshop = "WORKSHOP"
  case contest = "CONTEST"
  case continuingEducation = "CONTINUING_EDUCATION"
  case education = "EDUCATION"
  case volunteer = "VOLUNTEER"
  case training = "TRAINING"
  case supporters = "SUPPORTERS"
  case etc = "ETC"

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "행사 유형")
  static let caseDisplayRepresentations: [EventCategory: DisplayRepresentation] = [
    .conference: DisplayRepresentation(
      title: "컨퍼런스/학술대회", synonyms: ["학술대회", "컨퍼런스", "학회", "심포지엄"]),
    .seminar: DisplayRepresentation(title: "세미나", synonyms: ["강연", "특강"]),
    .webinar: DisplayRepresentation(title: "웨비나", synonyms: ["온라인 세미나", "온라인 강의"]),
    .workshop: DisplayRepresentation(title: "워크숍", synonyms: ["워크샵"]),
    .contest: DisplayRepresentation(title: "공모전", synonyms: ["콘테스트", "경진대회"]),
    .continuingEducation: DisplayRepresentation(
      title: "보수교육", synonyms: ["간호사 보수교육", "면허 보수교육"]),
    .education: DisplayRepresentation(title: "교육", synonyms: ["강의", "강좌"]),
    .volunteer: DisplayRepresentation(title: "봉사", synonyms: ["봉사활동", "의료봉사"]),
    .training: DisplayRepresentation(title: "연수", synonyms: ["해외연수"]),
    .supporters: DisplayRepresentation(title: "서포터즈", synonyms: ["대외활동"]),
    .etc: DisplayRepresentation(title: "기타"),
  ]

  init(_ type: DuitEventType) { self = EventCategory(rawValue: type.rawValue) ?? .etc }

  var type: DuitEventType { DuitEventType(rawValue: rawValue) ?? .ETC }
}

/// Where a posting's work is, as the job filter lists regions.
@available(iOS 17.0, *)
enum WorkRegion: String, AppEnum {
  case seoul = "SEOUL"
  case busan = "BUSAN"
  case daegu = "DAEGU"
  case incheon = "INCHEON"
  case gwangju = "GWANGJU"
  case daejeon = "DAEJEON"
  case ulsan = "ULSAN"
  case sejong = "SEJONG"
  case gyeonggi = "GYEONGGI"
  case gangwon = "GANGWON"
  case chungbuk = "CHUNGBUK"
  case chungnam = "CHUNGNAM"
  case jeonbuk = "JEONBUK"
  case jeonnam = "JEONNAM"
  case gyeongbuk = "GYEONGBUK"
  case gyeongnam = "GYEONGNAM"
  case jeju = "JEJU"

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "근무 지역")
  static let caseDisplayRepresentations: [WorkRegion: DisplayRepresentation] = [
    .seoul: DisplayRepresentation(title: "서울", synonyms: ["서울시", "서울특별시"]),
    .busan: DisplayRepresentation(title: "부산", synonyms: ["부산시", "부산광역시"]),
    .daegu: DisplayRepresentation(title: "대구", synonyms: ["대구시", "대구광역시"]),
    .incheon: DisplayRepresentation(title: "인천", synonyms: ["인천시", "인천광역시"]),
    .gwangju: DisplayRepresentation(title: "광주", synonyms: ["광주시", "광주광역시"]),
    .daejeon: DisplayRepresentation(title: "대전", synonyms: ["대전시", "대전광역시"]),
    .ulsan: DisplayRepresentation(title: "울산", synonyms: ["울산시", "울산광역시"]),
    .sejong: DisplayRepresentation(title: "세종", synonyms: ["세종시", "세종특별자치시"]),
    .gyeonggi: DisplayRepresentation(title: "경기", synonyms: ["경기도"]),
    .gangwon: DisplayRepresentation(title: "강원", synonyms: ["강원도", "강원특별자치도"]),
    .chungbuk: DisplayRepresentation(title: "충북", synonyms: ["충청북도"]),
    .chungnam: DisplayRepresentation(title: "충남", synonyms: ["충청남도"]),
    .jeonbuk: DisplayRepresentation(title: "전북", synonyms: ["전라북도", "전북특별자치도"]),
    .jeonnam: DisplayRepresentation(title: "전남", synonyms: ["전라남도"]),
    .gyeongbuk: DisplayRepresentation(title: "경북", synonyms: ["경상북도"]),
    .gyeongnam: DisplayRepresentation(title: "경남", synonyms: ["경상남도"]),
    .jeju: DisplayRepresentation(title: "제주", synonyms: ["제주도", "제주특별자치도"]),
  ]

  var label: String { DuitJobPosting.regionNames[rawValue] ?? rawValue }
}

@available(iOS 17.0, *)
enum EmploymentType: String, AppEnum {
  case fullTime = "FULL_TIME"
  case contract = "CONTRACT"
  case partTime = "PART_TIME"
  case dispatch = "DISPATCH"
  case intern = "INTERN"

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "고용 형태")
  static let caseDisplayRepresentations: [EmploymentType: DisplayRepresentation] = [
    .fullTime: DisplayRepresentation(title: "정규직", synonyms: ["정직원"]),
    .contract: DisplayRepresentation(title: "계약직", synonyms: ["기간제"]),
    .partTime: DisplayRepresentation(title: "아르바이트", synonyms: ["알바", "파트타임"]),
    .dispatch: DisplayRepresentation(title: "파견직", synonyms: ["파견"]),
    .intern: DisplayRepresentation(title: "인턴", synonyms: ["인턴십"]),
  ]

  var label: String {
    switch self {
    case .fullTime: return "정규직"
    case .contract: return "계약직"
    case .partTime: return "아르바이트"
    case .dispatch: return "파견직"
    case .intern: return "인턴"
    }
  }
}

/// The event list's sort orders.
@available(iOS 17.0, *)
enum EventSort: String, AppEnum {
  case startSoon
  case closingSoon
  case latest
  case popular

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "행사 정렬")
  static let caseDisplayRepresentations: [EventSort: DisplayRepresentation] = [
    .startSoon: DisplayRepresentation(title: "행사 날짜 임박순", synonyms: ["날짜순", "가까운 순"]),
    .closingSoon: DisplayRepresentation(title: "모집 마감 임박순", synonyms: ["마감순"]),
    .latest: DisplayRepresentation(title: "최신 등록순", synonyms: ["최신순"]),
    .popular: DisplayRepresentation(title: "인기순", synonyms: ["조회순"]),
  ]

  /// The server's sort field, as the app's `EventSortingType` sends it.
  var field: String {
    switch self {
    case .startSoon: return "START_DATE"
    case .closingSoon: return "RECRUITMENT_DEADLINE"
    case .latest: return "CREATED_AT"
    case .popular: return "VIEW_COUNT"
    }
  }
}

/// The job list's sort orders.
@available(iOS 17.0, *)
enum JobSort: String, AppEnum {
  case latest
  case closingSoon
  case salary

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "공고 정렬")
  static let caseDisplayRepresentations: [JobSort: DisplayRepresentation] = [
    .latest: DisplayRepresentation(title: "최신 등록순", synonyms: ["최신순"]),
    .closingSoon: DisplayRepresentation(title: "마감 임박순", synonyms: ["마감순"]),
    .salary: DisplayRepresentation(title: "급여순", synonyms: ["연봉순"]),
  ]

  var field: String {
    switch self {
    case .latest: return "CREATED_AT"
    case .closingSoon: return "EXPIRES_AT"
    case .salary: return "SALARY"
    }
  }
}

/// Screens of the app Siri can open.
@available(iOS 17.0, *)
enum AppSection: String, AppEnum {
  case events
  case jobs
  case bookmarks
  case calendar
  case notifications
  case settings

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "화면")
  static let caseDisplayRepresentations: [AppSection: DisplayRepresentation] = [
    .events: DisplayRepresentation(
      title: "행사", subtitle: "행사 목록", image: .init(systemName: "calendar"),
      synonyms: ["행사 목록", "홈"]),
    .jobs: DisplayRepresentation(
      title: "채용", subtitle: "채용공고 목록", image: .init(systemName: "briefcase"),
      synonyms: ["채용공고", "채용 공고", "구인", "일자리"]),
    .bookmarks: DisplayRepresentation(
      title: "북마크", subtitle: "저장한 행사와 공고", image: .init(systemName: "bookmark"),
      synonyms: ["저장한 목록", "즐겨찾기"]),
    .calendar: DisplayRepresentation(
      title: "캘린더", subtitle: "행사와 공고 일정", image: .init(systemName: "calendar.circle"),
      synonyms: ["달력", "일정"]),
    .notifications: DisplayRepresentation(
      title: "알림", subtitle: "받은 알림 목록", image: .init(systemName: "bell"),
      synonyms: ["알림 목록", "소식"]),
    .settings: DisplayRepresentation(
      title: "설정", subtitle: "앱 설정", image: .init(systemName: "gearshape"),
      synonyms: ["앱 설정", "환경설정"]),
  ]
}

/// What a search or an alarm is about.
@available(iOS 17.0, *)
enum ContentKind: String, AppEnum {
  case events
  case jobPostings

  static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "대상")
  static let caseDisplayRepresentations: [ContentKind: DisplayRepresentation] = [
    .events: DisplayRepresentation(title: "행사", synonyms: ["행사공고", "학술대회", "세미나"]),
    .jobPostings: DisplayRepresentation(
      title: "채용공고", synonyms: ["채용", "채용 공고", "구인", "일자리"]),
  ]
}
