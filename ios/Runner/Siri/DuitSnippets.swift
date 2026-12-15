import SwiftUI

/// What Siri shows next to its answer. Snippets cannot load remote images
/// reliably, so they use symbols in the app's color.
@available(iOS 17.0, *)
enum DuitBrand {
  static let red = Color(red: 0xC6 / 255, green: 0x3C / 255, blue: 0x33 / 255)
}

@available(iOS 17.0, *)
struct DuitSymbolBadge: View {
  let systemName: String

  var body: some View {
    Image(systemName: systemName)
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(DuitBrand.red)
      .frame(width: 32, height: 32)
      .background(DuitBrand.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
      .accessibilityHidden(true)
  }
}

/// A row's symbol, title and detail.
@available(iOS 17.0, *)
struct DuitRowLabel: View {
  let row: DuitListSnippet.Row

  nonisolated init(row: DuitListSnippet.Row) {
    self.row = row
  }

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      DuitSymbolBadge(systemName: row.symbol)
      VStack(alignment: .leading, spacing: 3) {
        Text(row.title)
          .font(.subheadline.weight(.semibold))
          .lineLimit(2)
        Text(row.detail)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(2)
      }
      Spacer(minLength: 0)
    }
  }
}

/// What every list snippet shares: a note when it is empty, rows split by
/// dividers, and how many more the app has.
@available(iOS 17.0, *)
struct DuitSnippetList<Item: Identifiable, Content: View>: View {
  let items: [Item]
  let emptyText: String
  /// How many more there are than the rows show.
  let more: Int
  let content: (Item) -> Content

  nonisolated init(
    items: [Item], emptyText: String, more: Int = 0,
    @ViewBuilder content: @escaping (Item) -> Content
  ) {
    self.items = items
    self.emptyText = emptyText
    self.more = more
    self.content = content
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if items.isEmpty {
        HStack(spacing: 12) {
          DuitSymbolBadge(systemName: "magnifyingglass")
          Text(emptyText)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }
      ForEach(items) { item in
        content(item)
        if item.id != items.last?.id {
          Divider()
        }
      }
      if more > 0 {
        Text("나머지 \(more)개는 듀잇 앱에서 볼 수 있어요.")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .padding()
  }
}

/// A short list of events, postings or alarms.
@available(iOS 17.0, *)
struct DuitListSnippet: View {
  struct Row: Identifiable, Sendable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
  }

  let rows: [Row]
  let emptyText: String
  /// How many more there are than the rows show.
  let more: Int

  // Intents build their snippets off the main actor.
  nonisolated init(rows: [Row], emptyText: String, more: Int = 0) {
    self.rows = rows
    self.emptyText = emptyText
    self.more = more
  }

  var body: some View {
    DuitSnippetList(items: rows, emptyText: emptyText, more: more) { row in
      DuitRowLabel(row: row)
        .accessibilityElement(children: .combine)
    }
  }
}

@available(iOS 17.0, *)
extension DuitListSnippet.Row {
  init(event: DuitEvent, now: Date = Date()) {
    self.init(
      id: "event-\(event.id)", symbol: event.type.symbol, title: event.title,
      detail: event.summaryLine(now: now))
  }

  init(jobPosting posting: DuitJobPosting, now: Date = Date()) {
    self.init(
      id: "job-\(posting.id)", symbol: "briefcase", title: posting.title,
      detail: posting.summaryLine(now: now))
  }

  init(alarm: DuitAlarm, now: Date = Date()) {
    let sent = alarm.createdAt.map { DuitFormat.sentTime($0, now: now) }
    self.init(
      id: "alarm-\(alarm.id)", symbol: alarm.isRead ? "bell" : "bell.badge", title: alarm.title,
      detail: [alarm.kindLabel, sent].compactMap { $0 }.joined(separator: " · "))
  }
}

@available(iOS 17.0, *)
extension DuitListSnippet {
  nonisolated static let maxRows = 5

  nonisolated init(events: [DuitEvent], emptyText: String, now: Date = Date()) {
    self.init(
      rows: events.prefix(Self.maxRows).map { Row(event: $0, now: now) },
      emptyText: emptyText, more: max(0, events.count - Self.maxRows))
  }

  nonisolated init(jobPostings: [DuitJobPosting], emptyText: String, now: Date = Date()) {
    self.init(
      rows: jobPostings.prefix(Self.maxRows).map { Row(jobPosting: $0, now: now) },
      emptyText: emptyText, more: max(0, jobPostings.count - Self.maxRows))
  }

  nonisolated init(alarms: [DuitAlarm], emptyText: String, now: Date = Date()) {
    self.init(
      rows: alarms.prefix(Self.maxRows).map { Row(alarm: $0, now: now) },
      emptyText: emptyText, more: max(0, alarms.count - Self.maxRows))
  }
}

/// One event or posting, with the facts people ask about, and below them
/// whatever the footer holds, such as buttons.
@available(iOS 17.0, *)
struct DuitCardSnippet<Footer: View>: View {
  struct Fact: Identifiable, Sendable {
    let symbol: String
    let text: String
    var id: String { symbol + text }
  }

  let symbol: String
  let kind: String
  let title: String
  let facts: [Fact]
  /// What Siri just did with it, if anything.
  let status: String?
  let footer: Footer

  nonisolated init(
    symbol: String, kind: String, title: String, facts: [Fact], status: String?,
    @ViewBuilder footer: () -> Footer
  ) {
    self.symbol = symbol
    self.kind = kind
    self.title = title
    self.facts = facts
    self.status = status
    self.footer = footer()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        DuitSymbolBadge(systemName: symbol)
        Text(kind)
          .font(.caption.weight(.semibold))
          .foregroundStyle(DuitBrand.red)
        Spacer(minLength: 0)
        if let status {
          Label(status, systemImage: "checkmark.circle.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(DuitBrand.red)
        }
      }
      Text(title)
        .font(.headline)
        .lineLimit(3)
      VStack(alignment: .leading, spacing: 6) {
        ForEach(facts) { fact in
          Label {
            Text(fact.text).lineLimit(2)
          } icon: {
            Image(systemName: fact.symbol).foregroundStyle(.secondary)
          }
          .font(.caption)
        }
      }
      footer
    }
    .padding()
  }
}

@available(iOS 17.0, *)
extension DuitCardSnippet {
  nonisolated init(
    event: DuitEvent, status: String? = nil, now: Date = Date(),
    @ViewBuilder footer: () -> Footer
  ) {
    var facts: [Fact] = []
    if let period = event.periodText(now: now) {
      facts.append(Fact(symbol: "calendar", text: period))
    }
    if let end = event.recruitmentEndAt {
      let start = event.recruitmentStartAt.map { "\(DuitFormat.day($0, now: now)) ~ " } ?? ""
      facts.append(Fact(symbol: "clock", text: "모집 \(start)\(DuitFormat.dayAndTime(end, now: now))"))
    }
    if !event.hostName.isEmpty {
      facts.append(Fact(symbol: "building.2", text: event.hostName))
    }
    facts.append(Fact(symbol: "info.circle", text: event.statusText(now: now)))
    self.init(
      symbol: event.type.symbol, kind: event.type.label, title: event.title, facts: facts,
      status: status, footer: footer)
  }

  nonisolated init(
    jobPosting posting: DuitJobPosting, status: String? = nil, now: Date = Date(),
    @ViewBuilder footer: () -> Footer
  ) {
    var facts: [Fact] = []
    if !posting.companyName.isEmpty {
      facts.append(Fact(symbol: "building.2", text: posting.companyName))
    }
    if !posting.location.isEmpty {
      facts.append(Fact(symbol: "mappin.and.ellipse", text: posting.location))
    }
    let terms = [posting.employment, posting.career].compactMap { $0 }.joined(separator: " · ")
    if !terms.isEmpty {
      facts.append(Fact(symbol: "person.text.rectangle", text: terms))
    }
    if let salary = posting.salary {
      facts.append(Fact(symbol: "wonsign.circle", text: salary))
    }
    facts.append(Fact(symbol: "clock", text: posting.deadlineText(now: now)))
    self.init(
      symbol: "briefcase", kind: "채용공고", title: posting.title, facts: facts, status: status,
      footer: footer)
  }
}

@available(iOS 17.0, *)
extension DuitCardSnippet where Footer == EmptyView {
  nonisolated init(event: DuitEvent, status: String? = nil, now: Date = Date()) {
    self.init(event: event, status: status, now: now) { EmptyView() }
  }

  nonisolated init(jobPosting: DuitJobPosting, status: String? = nil, now: Date = Date()) {
    self.init(jobPosting: jobPosting, status: status, now: now) { EmptyView() }
  }
}
