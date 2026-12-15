import AppIntents

/// What people can say to Siri, or find in Spotlight and the Shortcuts app,
/// without setting anything up. A phrase names the app; one with a
/// parameter offers each of its values, such as `듀잇에서 세미나 찾아줘`.
@available(iOS 17.0, *)
struct DuitAppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SearchEventsIntent(),
      phrases: [
        "\(.applicationName)에서 행사 찾아줘",
        "\(.applicationName)에서 \(\.$category) 찾아줘",
        "\(.applicationName)에서 \(\.$category) 행사 찾아줘",
        "\(.applicationName) 행사 검색해줘",
      ],
      shortTitle: "행사 찾기",
      systemImageName: "magnifyingglass")
    AppShortcut(
      intent: ClosingSoonEventsIntent(),
      phrases: [
        "\(.applicationName)에서 마감 임박 행사 알려줘",
        "\(.applicationName)에서 곧 마감되는 행사 알려줘",
        "\(.applicationName)에서 마감 임박한 \(\.$category) 알려줘",
      ],
      shortTitle: "마감 임박 행사",
      systemImageName: "hourglass")
    AppShortcut(
      intent: UpcomingBookmarkedEventsIntent(),
      phrases: [
        "\(.applicationName) 내 일정 알려줘",
        "\(.applicationName)에서 북마크한 행사 알려줘",
        "\(.applicationName)에서 다가오는 행사 알려줘",
      ],
      shortTitle: "내 행사 일정",
      systemImageName: "bookmark")
    AppShortcut(
      intent: SearchJobPostingsIntent(),
      phrases: [
        "\(.applicationName)에서 채용공고 찾아줘",
        "\(.applicationName)에서 \(\.$region) 채용공고 찾아줘",
        "\(.applicationName)에서 \(\.$region) 간호사 채용 찾아줘",
        "\(.applicationName) 채용공고 검색해줘",
      ],
      shortTitle: "채용공고 찾기",
      systemImageName: "briefcase")
    AppShortcut(
      intent: BookmarkedJobDeadlinesIntent(),
      phrases: [
        "\(.applicationName) 공고 마감일 알려줘",
        "\(.applicationName)에서 북마크한 공고 마감 알려줘",
        "\(.applicationName) 지원 마감 알려줘",
      ],
      shortTitle: "공고 마감일",
      systemImageName: "calendar.badge.clock")
    AppShortcut(
      intent: RecentNotificationsIntent(),
      phrases: [
        "\(.applicationName) 새 알림 확인해줘",
        "\(.applicationName) 알림 알려줘",
        "\(.applicationName)에 새 소식 있어?",
      ],
      shortTitle: "새 알림",
      systemImageName: "bell.badge")
    AppShortcut(
      intent: OpenSectionIntent(),
      phrases: [
        "\(.applicationName) \(\.$section) 열어줘",
        "\(.applicationName)에서 \(\.$section) 보여줘",
        "\(.applicationName) \(\.$section) 화면 열어줘",
      ],
      shortTitle: "화면 열기",
      systemImageName: "square.grid.2x2")
    AppShortcut(
      intent: AddKeywordAlertIntent(),
      phrases: [
        "\(.applicationName)에 키워드 알림 추가해줘",
        "\(.applicationName) 키워드 알림 등록해줘",
        "\(.applicationName)에서 \(\.$target) 키워드 알림 받기",
      ],
      shortTitle: "키워드 알림 추가",
      systemImageName: "text.badge.plus")
    AppShortcut(
      intent: AddEventToCalendarIntent(),
      phrases: [
        "\(.applicationName) 행사 캘린더에 추가해줘",
        "\(.applicationName) 행사를 캘린더에 넣어줘",
        "\(.applicationName) 행사 일정 등록해줘",
      ],
      shortTitle: "캘린더에 추가",
      systemImageName: "calendar.badge.plus")
    AppShortcut(
      intent: BookmarkEventIntent(),
      phrases: [
        "\(.applicationName)에서 행사 북마크해줘",
        "\(.applicationName) 행사 저장해줘",
      ],
      shortTitle: "행사 북마크",
      systemImageName: "bookmark.circle")
  }

  static let shortcutTileColor: ShortcutTileColor = .red
}
