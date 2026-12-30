import SwiftUI
import WidgetKit

struct DuitTogetherEntry: TimelineEntry {
  let date: Date
  let face: DuitTogetherFace
  /// The same without names.
  let plainFace: DuitTogetherFace

  init(date: Date, face: DuitTogetherFace) {
    self.date = date
    self.face = face
    plainFace = face
  }

  init(_ file: DuitTogetherFile, hidesNames: Bool, at date: Date) {
    self.date = date
    face = file.face(at: date, hidesNames: hidesNames)
    plainFace = file.face(at: date, hidesNames: true)
  }

  /// For the widget gallery, before there is a day to show.
  static func sample(at now: Date) -> DuitTogetherEntry {
    let day = DuitWidgetDay.midnight(now, plus: 3)
    let parts = DuitTime.calendar.dateComponents([.month, .day], from: day)
    return DuitTogetherEntry(
      date: now,
      face: DuitTogetherFace(
        title: "D-3 · \(DuitWidgetDay.weekday(day))요일", text: "친구와 같이 쉬어요",
        number: "\(parts.day ?? 0)", short: "친구", colors: DuitTogetherColors(),
        date: "\(parts.month ?? 0)월 \(parts.day ?? 0)일"))
  }
}

struct DuitTogetherProvider: TimelineProvider {
  /// A timeline reaches this far, so that the days stay right even if
  /// nothing wakes the widget for a week.
  private static let days = 7

  private let store = DuitWidgetStore.shared

  func placeholder(in context: Context) -> DuitTogetherEntry { .sample(at: Date()) }

  func getSnapshot(
    in context: Context, completion: @escaping @Sendable (DuitTogetherEntry) -> Void
  ) {
    let now = Date()
    guard let file = DuitTogetherFile(json: store.json(.together)) else {
      return completion(context.isPreview ? .sample(at: now) : unread(at: now))
    }
    let entry = DuitTogetherEntry(file, hidesNames: store.settings.hidesNames, at: now)
    completion(context.isPreview && entry.face.number.isEmpty ? .sample(at: now) : entry)
  }

  func getTimeline(
    in context: Context, completion: @escaping @Sendable (Timeline<DuitTogetherEntry>) -> Void
  ) {
    let now = Date()
    guard let file = DuitTogetherFile(json: store.json(.together)) else {
      // The app reloads the widget when it opens; unlocking does not.
      let entry = unread(at: now)
      let wait: TimeInterval = entry.face == .sealed ? 15 * 60 : 12 * 3600
      return completion(
        Timeline(entries: [entry], policy: .after(now.addingTimeInterval(wait))))
    }
    let hidesNames = store.settings.hidesNames
    let moments = DuitWidgetDay.moments(from: now, days: Self.days, changes: file.changes)
    completion(
      Timeline(
        entries: moments.map { DuitTogetherEntry(file, hidesNames: hidesNames, at: $0) },
        policy: .after(DuitWidgetDay.midnight(now, plus: Self.days))))
  }

  /// Why there is nothing from the app to show.
  private func unread(at now: Date) -> DuitTogetherEntry {
    if case .sealed = store.content(.together) {
      return DuitTogetherEntry(date: now, face: .sealed)
    }
    return DuitTogetherEntry(date: now, face: .unopened)
  }
}

// MARK: - Views

struct DuitTogetherView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.self) private var environment

  let entry: DuitTogetherEntry

  var body: some View {
    switch family {
    case .accessoryCircular: DuitTogetherCircular(face: entry.face)
    default:
      DuitTogetherSmall(face: environment.duitIsOffHomeScreen ? entry.plainFace : entry.face)
    }
  }
}

private struct DuitTogetherSmall: View {
  let face: DuitTogetherFace

  var body: some View {
    Group {
      if let colors = face.colors {
        VStack(alignment: .leading, spacing: 0) {
          DuitTogetherBalls(colors: colors, number: face.number)
            .frame(maxWidth: .infinity, maxHeight: 72)
          Spacer(minLength: 5)
          Text(face.title).duitFont(14, .bold).tracking(-0.3)
            .foregroundStyle(DuitWidgetColor.text).lineLimit(face.number.isEmpty ? 2 : 1)
            .minimumScaleFactor(0.8).layoutPriority(1)
          Text(face.text).duitFont(12, .medium).tracking(-0.2).duitMuted()
            .lineLimit(face.number.isEmpty ? 1 : 2).minimumScaleFactor(0.8).layoutPriority(1)
            .privacySensitive(!face.number.isEmpty)
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(.medium ... .xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(face.spoken)
      } else {
        DuitWidgetNotice(header: "같이 쉬는 날", title: face.title, text: face.text)
      }
    }
    .widgetURL(DuitTogetherFile.link.from("together_small"))
    .containerBackground(DuitWidgetColor.surface, for: .widget)
  }
}

/// Mine over theirs, with the day where they meet left white.
private struct DuitTogetherBalls: View {
  @Environment(\.widgetRenderingMode) private var mode

  /// Of the drawing: one ball 40 beside the other.
  private static let extent = CGSize(width: 142, height: 76)
  private static let left = Path(ellipseIn: CGRect(x: 13, y: 0, width: 76, height: 76))
  private static let right = Path(ellipseIn: CGRect(x: 53, y: 0, width: 76, height: 76))

  let colors: DuitTogetherColors
  let number: String

  var body: some View {
    Canvas { context, size in
      context.scaleBy(x: size.width / Self.extent.width, y: size.height / Self.extent.height)
      if mode == .fullColor {
        draw(Self.left, colors.mine, in: context)
        draw(Self.right, colors.theirs, in: context)
        context.fill(Self.left.intersection(Self.right), with: .color(.white.opacity(0.94)))
      } else {
        // Without colours the balls are glass, and the letters all of it.
        context.fill(Self.left, with: .color(.white.opacity(0.26)))
        context.fill(Self.right, with: .color(.white.opacity(0.26)))
      }
      let day = Text(number).font(.system(size: 22, weight: .heavy)).tracking(-1)
        .foregroundStyle(mode == .fullColor ? Color(duit: 0x1A1C22) : .white)
      context.draw(day, at: CGPoint(x: 70.5, y: 38))
    }
    .aspectRatio(Self.extent, contentMode: .fit)
  }

  private func draw(_ ball: Path, _ colors: [UInt32], in context: GraphicsContext) {
    let rect = ball.boundingRect
    let light = Color(duit: colors[0])
    let glow = Gradient(stops: [
      .init(color: Color(duit: colors[0], whitened: 0.42), location: 0),
      .init(color: light, location: 0.45), .init(color: Color(duit: colors[1]), location: 1),
    ])
    context.fill(
      ball,
      with: .radialGradient(
        glow,
        center: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.minY + rect.height * 0.24),
        startRadius: 0, endRadius: rect.width * 0.9))
  }
}

extension Color {
  /// `value` with so much white in it.
  fileprivate init(duit value: UInt32, whitened: Double) {
    func mixed(_ shift: UInt32) -> Double {
      let part = Double(value >> shift & 0xFF) / 255
      return part + (1 - part) * whitened
    }
    self.init(red: mixed(16), green: mixed(8), blue: mixed(0))
  }
}

// MARK: Lock screen

private struct DuitTogetherCircular: View {
  let face: DuitTogetherFace

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      if face.number.isEmpty {
        DuitTogetherRings().stroke(lineWidth: 2.4).frame(width: 36, height: 20)
      } else {
        VStack(spacing: 0) {
          DuitTogetherRings().stroke(lineWidth: 1.7).frame(width: 24, height: 13)
          Text(face.number).font(.system(size: 21, weight: .heavy)).tracking(-0.6)
            .widgetAccentable()
          Text(face.short).font(.system(size: 10.5, weight: .semibold))
            .minimumScaleFactor(0.7).privacySensitive()
        }
        .lineLimit(1).padding(.horizontal, 6)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(face.spoken)
    .widgetURL(DuitTogetherFile.link.from("together_lock"))
    .containerBackground(.clear, for: .widget)
  }
}

/// Two rings, one through the other.
private struct DuitTogetherRings: Shape {
  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width / 24, rect.height / 13)
    let radius = 5.4 * scale
    return Path { path in
      for x in [-3.5, 3.5] {
        path.addEllipse(
          in: CGRect(
            x: rect.midX + x * scale - radius, y: rect.midY - radius, width: radius * 2,
            height: radius * 2))
      }
    }
  }
}

extension DuitTogetherFace {
  fileprivate var spoken: String {
    (["같이 쉬는 날", date, title, text]).filter { !$0.isEmpty }.joined(separator: ", ")
  }
}

struct DuitTogetherWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: DuitWidgetKind.together, provider: DuitTogetherProvider()) {
      DuitTogetherView(entry: $0)
    }
    .configurationDisplayName("같이 쉬는 날")
    .description("친구와 다음에 언제 같이 쉬는지 봐요.")
    .supportedFamilies([.systemSmall, .accessoryCircular])
    .contentMarginsDisabled()
    .duitKeptOnHomeScreen([.systemSmall])
  }
}
