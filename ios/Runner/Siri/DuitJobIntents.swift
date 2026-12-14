import AppIntents
import Foundation

// MARK: - Open

/// Opens a posting's page in the app, as a push about it would.
@available(iOS 17.0, *)
struct OpenJobPostingIntent: OpenIntent {
  static let title: LocalizedStringResource = "채용공고 열기"
  static let description: IntentDescription? = IntentDescription(
    "듀잇 앱에서 채용공고의 상세 화면을 엽니다.",
    categoryName: "채용",
    searchKeywords: ["채용공고", "채용", "구인", "공고", "상세"])

  @Parameter(title: "채용공고", requestValueDialog: "어떤 채용공고를 열까요?")
  var target: JobPostingEntity

  init() {}

  init(target: JobPostingEntity) {
    self.target = target
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    DuitSiriBridge.shared.open(.jobPosting(target.id))
    return .result()
  }
}

// MARK: - Find

/// Finds postings, as the job list filters them.
@available(iOS 17.0, *)
struct SearchJobPostingsIntent: AppIntent {
  static let title: LocalizedStringResource = "채용공고 찾기"
  static let description: IntentDescription? = IntentDescription(
    "듀잇에 올라온 간호사 채용공고를 키워드, 근무 지역, 고용 형태로 찾습니다.",
    categoryName: "채용",
    searchKeywords: ["채용", "채용공고", "구인", "일자리", "병원", "간호사"],
    resultValueName: "채용공고")

  @Parameter(title: "키워드", description: "공고명이나 기관명에 들어간 말")
  var keyword: String?

  @Parameter(title: "근무 지역")
  var region: WorkRegion?

  @Parameter(title: "고용 형태")
  var employmentType: EmploymentType?

  @Parameter(title: "정렬", default: .latest)
  var sort: JobSort

  @Parameter(title: "최대 개수", default: 5, inclusiveRange: (1, 20))
  var limit: Int

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$region) 채용공고를 \(\.$keyword)(으)로 찾기") {
      \.$employmentType
      \.$sort
      \.$limit
    }
  }

  func perform() async throws
    -> some IntentResult & ReturnsValue<[JobPostingEntity]> & ProvidesDialog & ShowsSnippetView
  {
    var query = DuitServer.JobQuery()
    query.keyword = keyword
    query.regions = region.map { [$0.rawValue] } ?? []
    query.employmentTypes = employmentType.map { [$0.rawValue] } ?? []
    query.field = sort.field
    query.size = limit
    let postings = await DuitEntityStore.shared.remember(
      try await DuitServer.shared.jobPostings(query))

    let now = Date()
    let place = region.map { "\($0.label) " } ?? ""
    let found =
      postings.isEmpty
      ? "조건에 맞는 \(place)채용공고를 찾지 못했어요."
      : "\(place)채용공고 \(postings.count)개를 찾았어요."
    let spoken = DuitSpeech.list(postings) { posting in
      [quoted(posting.title), posting.companyName, posting.deadlineText(now: now)]
        .filter { !$0.isEmpty }.joined(separator: ", ")
    }
    return .result(
      value: postings.map(JobPostingEntity.init),
      dialog: IntentDialog(full: "\(DuitSpeech.join(found, spoken))", supporting: "\(found)"),
      view: DuitListSnippet(jobPostings: postings, emptyText: "조건에 맞는 채용공고가 없어요.", now: now))
  }
}

/// The account's bookmarked postings that still take applications, by deadline.
@available(iOS 17.0, *)
struct BookmarkedJobDeadlinesIntent: AppIntent {
  static let title: LocalizedStringResource = "북마크한 공고 마감일"
  static let description: IntentDescription? = IntentDescription(
    "북마크한 채용공고 가운데 마감되지 않은 공고를 마감이 가까운 순서로 알려 줍니다.",
    categoryName: "북마크",
    searchKeywords: ["마감일", "북마크", "저장한 공고", "지원 마감", "채용"],
    resultValueName: "채용공고")
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "최대 개수", default: 5, inclusiveRange: (1, 20))
  var limit: Int

  static var parameterSummary: some ParameterSummary {
    Summary("북마크한 공고의 마감일") {
      \.$limit
    }
  }

  func perform() async throws
    -> some IntentResult & ReturnsValue<[JobPostingEntity]> & ProvidesDialog & ShowsSnippetView
  {
    var query = DuitServer.JobQuery()
    query.bookmarked = true
    query.field = JobSort.closingSoon.field
    query.size = 50
    let now = Date()
    let all = try await DuitServer.shared.jobPostings(query)
    // Dated deadlines first, soonest first; then the ones open until filled.
    let open = all.filter { !$0.isClosed(now: now) }
      .enumerated()
      .sorted { lhs, rhs in
        switch (lhs.element.deadlineDate(now: now), rhs.element.deadlineDate(now: now)) {
        case let (left?, right?): return left == right ? lhs.offset < rhs.offset : left < right
        case (.some, nil): return true
        case (nil, .some): return false
        case (nil, nil): return lhs.offset < rhs.offset
        }
      }
      .map(\.element)
    let postings = await DuitEntityStore.shared.remember(Array(open.prefix(limit)))

    let found =
      postings.isEmpty
      ? "마감되지 않은 북마크 공고가 없어요."
      : "마감되지 않은 북마크 공고 \(open.count)개 중 마감이 가까운 순서예요."
    let spoken = DuitSpeech.list(postings) {
      "\(quoted($0.title)), \($0.deadlineText(now: now))"
    }
    return .result(
      value: postings.map(JobPostingEntity.init),
      dialog: IntentDialog(full: "\(DuitSpeech.join(found, spoken))", supporting: "\(found)"),
      view: DuitListSnippet(
        jobPostings: postings, emptyText: "마감되지 않은 북마크 공고가 없어요.", now: now))
  }
}

/// What people ask about a posting: where, on what terms, and until when.
@available(iOS 17.0, *)
struct JobPostingDetailsIntent: AppIntent {
  static let title: LocalizedStringResource = "채용공고 정보 확인"
  static let description: IntentDescription? = IntentDescription(
    "채용공고의 기관, 근무지, 고용 형태, 급여와 마감일을 알려 줍니다.",
    categoryName: "채용",
    searchKeywords: ["공고 정보", "마감", "급여", "근무지", "채용"],
    resultValueName: "채용공고")

  @Parameter(title: "채용공고", requestValueDialog: "어떤 채용공고를 알려 드릴까요?")
  var jobPosting: JobPostingEntity

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$jobPosting) 정보 확인")
  }

  func perform() async throws
    -> some IntentResult & ReturnsValue<JobPostingEntity> & ProvidesDialog & ShowsSnippetView
  {
    guard let record = try await DuitEntityStore.shared.jobPostings(ids: [jobPosting.id]).first
    else { throw DuitSiriError.jobPostingNotFound }
    let now = Date()
    var facts: [String] = []
    if !record.companyName.isEmpty { facts.append("\(record.companyName)의 공고") }
    if !record.location.isEmpty { facts.append("근무지는 \(record.shortLocation)") }
    if let employment = record.employment { facts.append("\(employment) 채용") }
    if let salary = record.salary { facts.append("급여는 \(salary)") }
    facts.append(record.deadlineText(now: now))
    let spoken = "\(quoted(record.title)): \(facts.joined(separator: ", "))."
    return .result(
      value: JobPostingEntity(record),
      dialog: IntentDialog(full: "\(spoken)", supporting: "\(record.deadlineText(now: now))"),
      view: DuitCardSnippet(jobPosting: record, now: now))
  }
}

// MARK: - Change

@available(iOS 17.0, *)
struct BookmarkJobPostingIntent: AppIntent {
  static let title: LocalizedStringResource = "채용공고 북마크"
  static let description: IntentDescription? = IntentDescription(
    "채용공고를 북마크하거나 북마크를 해제합니다.",
    categoryName: "북마크",
    searchKeywords: ["북마크", "저장", "관심 공고", "찜", "채용"])
  static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

  @Parameter(title: "채용공고", requestValueDialog: "어떤 채용공고를 북마크할까요?")
  var jobPosting: JobPostingEntity

  @Parameter(
    title: "북마크", default: true,
    displayName: Bool.IntentDisplayName(true: "추가", false: "해제"))
  var isBookmarked: Bool

  static var parameterSummary: some ParameterSummary {
    Summary("\(\.$jobPosting) 북마크 \(\.$isBookmarked)")
  }

  func perform() async throws
    -> some IntentResult & ReturnsValue<JobPostingEntity> & ProvidesDialog
  {
    let server = DuitServer.shared
    guard var record = try await server.jobPosting(id: jobPosting.id, access: .required) else {
      throw DuitSiriError.jobPostingNotFound
    }
    let title = quoted(record.title)
    if record.isBookmarked == isBookmarked {
      return .result(
        value: JobPostingEntity(record),
        dialog: isBookmarked
          ? "\(title) 공고는 이미 북마크되어 있어요."
          : "\(title) 공고는 북마크되어 있지 않아요.")
    }
    var state = try await server.toggleJobBookmark(id: record.id)
    if state != isBookmarked {
      state = try await server.toggleJobBookmark(id: record.id)
    }
    record.isBookmarked = state
    await DuitSiriSync.jobBookmarkChanged(record)
    return .result(
      value: JobPostingEntity(record),
      dialog: state
        ? "\(title) 공고를 북마크했어요."
        : "\(title) 공고의 북마크를 해제했어요.")
  }
}
