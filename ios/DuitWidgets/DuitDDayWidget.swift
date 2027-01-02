import SwiftUI
import WidgetKit

struct DuitDDayEntry: TimelineEntry {
  let date: Date
  let face: DuitDDayFace
  /// The same without its name or a photo.
  let plainFace: DuitDDayFace

  init(date: Date, face: DuitDDayFace) {
    self.date = date
    self.face = face
    plainFace = face
  }

  init(_ file: DuitDDayFile, hidesNames: Bool, at date: Date) {
    self.date = date
    face = file.face(at: date, hidesNames: hidesNames)
    plainFace = file.face(at: date, hidesNames: true)
  }

  /// For the widget gallery, before there is a day to show.
  static func sample(at now: Date) -> DuitDDayEntry {
    DuitDDayEntry(
      date: now,
      face: DuitDDayFace(
        name: "제주 여행", figure: "D-12", line: "근무 7번", marks: "DDEEooNNNooo"))
  }
}

struct DuitDDayProvider: TimelineProvider {
  /// A timeline reaches this far, so that the days stay right even if
  /// nothing wakes the widget for a week.
  private static let days = 7

  private let store = DuitWidgetStore.shared

  func placeholder(in context: Context) -> DuitDDayEntry { .sample(at: Date()) }

  func getSnapshot(
    in context: Context, completion: @escaping @Sendable (DuitDDayEntry) -> Void
  ) {
    let now = Date()
    guard let file = DuitDDayFile(json: store.json(.dDay)) else {
      return completion(context.isPreview ? .sample(at: now) : unread(at: now))
    }
    let entry = DuitDDayEntry(file, hidesNames: store.settings.hidesNames, at: now)
    completion(context.isPreview && !entry.face.hasDay ? .sample(at: now) : entry)
  }

  func getTimeline(
    in context: Context, completion: @escaping @Sendable (Timeline<DuitDDayEntry>) -> Void
  ) {
    let now = Date()
    guard let file = DuitDDayFile(json: store.json(.dDay)) else {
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
        entries: moments.map { DuitDDayEntry(file, hidesNames: hidesNames, at: $0) },
        policy: .after(DuitWidgetDay.midnight(now, plus: Self.days))))
  }

  /// Why there is nothing from the app to show.
  private func unread(at now: Date) -> DuitDDayEntry {
    if case .sealed = store.content(.dDay) {
      return DuitDDayEntry(date: now, face: .sealed)
    }
    return DuitDDayEntry(date: now, face: .unopened)
  }
}

// MARK: - Views

struct DuitDDayView: View {
  @Environment(\.widgetFamily) private var family
  @Environment(\.self) private var environment

  let entry: DuitDDayEntry

  var body: some View {
    switch family {
    case .accessoryInline: DuitDDayInline(face: entry.face)
    case .accessoryCircular: DuitDDayCircular(face: entry.face)
    case .accessoryRectangular: DuitDDayRectangular(face: entry.face)
    default:
      DuitDDaySmall(face: environment.duitIsOffHomeScreen ? entry.plainFace : entry.face)
    }
  }
}

private struct DuitDDaySmall: View {
  @Environment(\.widgetRenderingMode) private var mode

  let face: DuitDDayFace

  private var picture: UIImage? { face.picture.flatMap(UIImage.init(data:)) }

  var body: some View {
    let picture = picture
    // A tinted home screen leaves out what is behind the words.
    let photo = face.isPhoto && mode == .fullColor ? picture : nil
    Group {
      if face.hasDay {
        words(over: photo, beside: photo == nil ? picture : nil)
      } else {
        DuitWidgetNotice(header: "디데이", title: face.name, text: face.line)
      }
    }
    .widgetURL(DuitDDayFile.link.from("d_day_small"))
    .containerBackground(for: .widget) {
      if let photo {
        ZStack {
          DuitDDayPicture(image: photo).scaledToFill()
          LinearGradient(
            stops: [
              .init(color: .clear, location: 0.2),
              .init(color: .black.opacity(0.18), location: 0.45),
              .init(color: .black.opacity(0.72), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
      } else {
        DuitWidgetColor.surface
      }
    }
  }

  private func words(over photo: UIImage?, beside picture: UIImage?) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      if photo != nil { Spacer(minLength: 0) }
      HStack(alignment: .top, spacing: 6) {
        Text(face.name).duitFont(14, .bold).tracking(-0.3)
          .foregroundStyle(photo == nil ? DuitWidgetColor.text : .white)
          .lineLimit(photo == nil ? 2 : 1).privacySensitive()
        Spacer(minLength: 0)
        if let picture {
          DuitDDayPicture(image: picture)
            .aspectRatio(contentMode: face.isPhoto ? .fill : .fit)
            .frame(width: 56, height: 56)
            .clipShape(.rect(cornerRadius: face.isPhoto ? 14 : 0))
        }
      }
      if photo == nil { Spacer(minLength: 2) }
      // Large enough as it is.
      Text(face.figure).font(.system(size: 35, weight: .heavy)).tracking(-1.2)
        .foregroundStyle(photo == nil ? DuitWidgetColor.text : .white).widgetAccentable()
        .lineLimit(1).minimumScaleFactor(0.6).layoutPriority(1)
      Group {
        if photo == nil {
          Text(face.line).duitFont(12, .medium).tracking(-0.2).duitMuted()
        } else {
          Text(face.line).duitFont(12, .medium).tracking(-0.2)
            .foregroundStyle(.white.opacity(0.9))
        }
      }
      .lineLimit(1).minimumScaleFactor(0.8).layoutPriority(1)
      if !face.marks.isEmpty, photo == nil {
        DuitDDayMarks(marks: face.marks).frame(height: 7).padding(.top, 7)
      }
    }
    .shadow(color: .black.opacity(photo == nil ? 0 : 0.35), radius: 3, y: 1)
    .padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 14)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .dynamicTypeSize(.medium ... .xxLarge)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(face.spoken)
  }
}

/// A photo or a sticker. One of a few large pixels keeps them.
private struct DuitDDayPicture: View {
  let image: UIImage

  var body: some View {
    let isSmall = max(image.size.width, image.size.height) * image.scale <= 64
    let picture = Image(uiImage: image).resizable().interpolation(isSmall ? .none : .medium)
    if #available(iOS 18.0, *) {
      picture.widgetAccentedRenderingMode(.fullColor)
    } else {
      picture
    }
  }
}

/// The days until then: a bar for each shift, and a dot for a day off.
private struct DuitDDayMarks: View {
  @Environment(\.widgetRenderingMode) private var mode

  let marks: String

  private static let tones: [Character: UInt32] = [
    "d": 0xFFC94F, "e": 0xFF9F86, "n": 0x5A60EE, "c": 0x98A0AE, "s": 0x98A0AE,
  ]

  var body: some View {
    Canvas { context, size in
      let step = size.width / CGFloat(marks.count)
      let width = min(max(step - 1.6, 1.5), 7)
      for (index, mark) in marks.enumerated() {
        let center = CGPoint(x: step * (CGFloat(index) + 0.5), y: size.height / 2)
        let key = Character(mark.lowercased())
        if let tone = Self.tones[key] {
          let isOver = mark == key && mark != "s"
          let bar = CGRect(
            x: center.x - width / 2, y: 0, width: width, height: size.height)
          context.fill(
            Path(roundedRect: bar, cornerRadius: width / 2),
            with: .color(
              (mode == .fullColor ? Color(duit: tone) : .white).opacity(isOver ? 0.34 : 1)))
        } else {
          let radius = min(max(width / 2, 1), 1.8)
          let dot = CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
          let color = mode == .fullColor ? Color(duit: mark == "o" ? 0x3FA58B : 0x98A0AE) : .white
          context.fill(Path(ellipseIn: dot), with: .color(color.opacity(0.6)))
        }
      }
    }
    .accessibilityHidden(true)
  }
}

// MARK: Lock screen

/// Over the clock.
private struct DuitDDayInline: View {
  let face: DuitDDayFace

  var body: some View {
    Text(face.hasDay ? "\(face.name) \(face.figure)" : face.name)
      .widgetURL(DuitDDayFile.link.from("d_day_lock"))
  }
}

private struct DuitDDayCircular: View {
  let face: DuitDDayFace

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      if face.hasDay {
        VStack(spacing: -1) {
          Text(face.figure).font(.system(size: 19, weight: .heavy)).tracking(-0.7)
            .widgetAccentable()
          Text(face.name).font(.system(size: 10.5, weight: .semibold)).tracking(-0.3)
            .privacySensitive()
        }
        .lineLimit(1).minimumScaleFactor(0.65).padding(.horizontal, 6)
      } else {
        Image(systemName: "calendar.badge.plus").font(.system(size: 21, weight: .semibold))
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(face.spoken)
    .widgetURL(DuitDDayFile.link.from("d_day_lock"))
    .containerBackground(.clear, for: .widget)
  }
}

/// Its name, how far it is, and the days at work until then.
private struct DuitDDayRectangular: View {
  let face: DuitDDayFace

  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(face.name).font(.system(size: 15, weight: .semibold)).tracking(-0.3)
        .privacySensitive(face.hasDay)
      if face.hasDay {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(face.figure).font(.system(size: 21, weight: .heavy)).tracking(-0.6)
            .widgetAccentable()
          Text(face.line).font(.system(size: 13.5, weight: .semibold)).tracking(-0.3)
            .opacity(0.85)
        }
      } else if !face.line.isEmpty {
        Text(face.line).font(.system(size: 13, weight: .medium)).opacity(0.8)
      }
      if !face.marks.isEmpty {
        DuitDDayMarks(marks: face.marks).frame(height: 7).padding(.top, 4)
      }
    }
    .lineLimit(1).minimumScaleFactor(0.7)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(face.spoken)
    .widgetURL(DuitDDayFile.link.from("d_day_lock"))
    .containerBackground(.clear, for: .widget)
  }
}

extension DuitDDayFace {
  fileprivate var spoken: String {
    ["디데이", name, figure, line, line.hasPrefix(date) ? "" : date]
      .filter { !$0.isEmpty }.joined(separator: ", ")
  }
}

struct DuitDDayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: DuitWidgetKind.dDay, provider: DuitDDayProvider()) {
      DuitDDayView(entry: $0)
    }
    .configurationDisplayName("디데이")
    .description("캘린더에서 정한 디데이까지 남은 날")
    .supportedFamilies([
      .systemSmall, .accessoryInline, .accessoryCircular, .accessoryRectangular,
    ])
    .contentMarginsDisabled()
    .duitKeptOnHomeScreen([.systemSmall])
  }
}
