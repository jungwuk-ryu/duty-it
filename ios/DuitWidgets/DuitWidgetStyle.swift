import SwiftUI
import WidgetKit

/// The app's colours, as its `AppPalette` has them.
enum DuitWidgetColor {
  static let surface = dynamic(0xFFFFFF, 0x1C1C1E)
  static let text = dynamic(0x242323, 0xF3F4F6)
  static let muted = dynamic(0x74716F, 0xB5B1AE)
  static let accent = dynamic(0xC63C33, 0xFF9286)
  /// Fills the widget on the day something closes.
  static let due = Color(hex(0xC63C33))
  static let onDueMuted = Color(hex(0xFFF4F2))

  private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(UIColor { $0.userInterfaceStyle == .dark ? hex(dark) : hex(light) })
  }

  private static func hex(_ value: UInt32) -> UIColor {
    UIColor(
      red: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
      blue: CGFloat(value & 0xFF) / 255, alpha: 1)
  }
}

/// The colours of one widget: the app's, white on the day of a deadline, or
/// those that can be read on the calendar's paper.
struct DuitWidgetInk {
  var text = DuitWidgetColor.text
  var muted = DuitWidgetColor.muted
  var accent = DuitWidgetColor.accent
  var sunday = DuitDutyColor.sunday
  var saturday = DuitDutyColor.saturday
  /// Around a duty with a letter nobody explained.
  var outline = DuitDutyColor.outline
  /// Behind something to press.
  var button = DuitDutyColor.button
  /// Behind what lies over something else.
  var card = DuitWidgetColor.surface
  /// How many entries a day leaves out.
  var count = DuitUnderColors.count
  /// What a friend's colour is mixed with, by day and by night.
  var ground: (light: UInt32, dark: UInt32) = (0xFFFFFF, 0x1C1C1E)

  static let normal = DuitWidgetInk()
  static let due = DuitWidgetInk(
    text: .white, muted: DuitWidgetColor.onDueMuted, accent: .white)
}

extension EnvironmentValues {
  @Entry var duitInk = DuitWidgetInk.normal
}

/// Text that grows with the person's text size, as far as a widget has room.
private struct DuitWidgetFont: ViewModifier {
  @ScaledMetric private var size: CGFloat
  private let weight: Font.Weight

  init(size: CGFloat, weight: Font.Weight) {
    _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    self.weight = weight
  }

  func body(content: Content) -> some View {
    content.font(.system(size: size, weight: weight))
  }
}

/// Sets text back. A tinted home screen leaves colours out, so there it
/// fades instead.
private struct DuitWidgetMuted: ViewModifier {
  @Environment(\.widgetRenderingMode) private var mode
  let ink: DuitWidgetInk

  func body(content: Content) -> some View {
    content.foregroundStyle(ink.muted).opacity(mode == .accented ? 0.7 : 1)
  }
}

extension View {
  func duitMuted(_ ink: DuitWidgetInk = .normal) -> some View {
    modifier(DuitWidgetMuted(ink: ink))
  }

  func duitFont(_ size: CGFloat, _ weight: Font.Weight) -> some View {
    modifier(DuitWidgetFont(size: size, weight: weight))
  }

  /// The margins and text sizes every home-screen size shares.
  func duitWidgetBody() -> some View {
    padding(.horizontal, 16).padding(.vertical, 15)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .dynamicTypeSize(.medium ... .xxLarge)
  }
}

extension URL {
  /// Says which widget, at which size, opened the app.
  func from(_ source: String) -> URL { appending(queryItems: [URLQueryItem(name: "from", value: source)]) }
}

/// What the widget is, and how many or how old.
struct DuitWidgetHeader: View {
  let title: String
  /// Follows the title in the accent colour.
  var count = ""
  let note: String
  let ink: DuitWidgetInk

  var body: some View {
    HStack(spacing: 0) {
      HStack(spacing: 4) {
        Text(title).duitMuted(ink).lineLimit(1).minimumScaleFactor(0.75)
        if !count.isEmpty {
          Text(count).fontWeight(.heavy).foregroundStyle(ink.accent).widgetAccentable()
            .fixedSize()
        }
      }
      Spacer(minLength: 8)
      if !note.isEmpty {
        Text(note).duitMuted(ink).lineLimit(1).fixedSize()
      }
    }
    .duitFont(12, .semibold)
  }
}

/// The small size: one large figure, what it is of, and whose.
struct DuitWidgetSmall: View {
  let header: String
  var note = ""
  let figure: String
  var unit = ""
  let isAccented: Bool
  let caption: String
  let title: String
  var hidesTitleWhenLocked = true
  let ink: DuitWidgetInk
  let spoken: String

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      DuitWidgetHeader(title: header, note: note, ink: ink)
      HStack(alignment: .firstTextBaseline, spacing: 2) {
        // Large enough as it is; the room is for the words.
        Text(figure).font(.system(size: 34, weight: .heavy)).tracking(-1)
        if !unit.isEmpty { Text(unit).font(.system(size: 17, weight: .heavy)) }
      }
      .foregroundStyle(isAccented ? ink.accent : ink.text)
      .widgetAccentable(isAccented)
      .lineLimit(1).minimumScaleFactor(0.6)
      .padding(.top, 3)
      Text(caption).duitFont(12, .medium).duitMuted(ink)
        .lineLimit(1).minimumScaleFactor(0.8)
      Spacer(minLength: 4)
      Text(title).duitFont(14, .semibold).foregroundStyle(ink.text)
        .lineLimit(2).layoutPriority(1)
        .privacySensitive(hidesTitleWhenLocked)
    }
    .duitWidgetBody()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spoken)
  }
}

/// A sentence with the app's mark, for when there is nothing to count.
struct DuitWidgetNotice: View {
  @Environment(\.duitInk) private var ink

  let header: String
  let title: String
  let text: String

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      DuitWidgetHeader(title: header, note: "", ink: ink)
      // Large text on a small phone leaves no room for the mark, nor for
      // the second sentence.
      ViewThatFits(in: .vertical) {
        words(hasMark: true, hasText: true)
        words(hasMark: false, hasText: true)
        words(hasMark: false, hasText: false)
      }
    }
    .duitWidgetBody()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel([header, title, text].filter { !$0.isEmpty }.joined(separator: ", "))
  }

  private func words(hasMark: Bool, hasText: Bool) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      if hasMark {
        Image("AppMark").resizable().scaledToFit().frame(width: 28).padding(.top, 10)
      }
      Spacer(minLength: 4)
      Text(title).duitFont(14, .semibold).foregroundStyle(ink.text)
        .fixedSize(horizontal: false, vertical: true)
      if hasText, !text.isEmpty {
        Text(text).duitFont(12, .medium).duitMuted(ink)
          .fixedSize(horizontal: false, vertical: true).padding(.top, 2)
      }
    }
  }
}

/// A row of the medium size: the days left if it has them, a title, and a
/// line about it.
struct DuitWidgetRow: View {
  var day = ""
  var isSoon = false
  let title: String
  let text: String
  var hidesTitleWhenLocked = true
  let spoken: String

  var body: some View {
    HStack(spacing: 0) {
      if !day.isEmpty {
        Text(day).duitFont(16, .heavy).tracking(-0.4)
          .foregroundStyle(isSoon ? DuitWidgetColor.accent : DuitWidgetColor.text)
          .widgetAccentable(isSoon)
          .lineLimit(1).minimumScaleFactor(0.7)
          .frame(width: 46, alignment: .leading).padding(.trailing, 6)
      }
      VStack(alignment: .leading, spacing: 0) {
        Text(title).duitFont(14, .semibold).foregroundStyle(DuitWidgetColor.text)
          .lineLimit(1).privacySensitive(hidesTitleWhenLocked)
        Text(text).duitFont(12, .medium).duitMuted()
          .lineLimit(1).privacySensitive(hidesTitleWhenLocked)
      }
      Spacer(minLength: 0)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(spoken)
  }
}

/// Every row if there is room for all, else as many as fit.
struct DuitWidgetRows<Row: View>: View {
  let count: Int
  @ViewBuilder let row: (Int) -> Row

  var body: some View {
    ViewThatFits(in: .vertical) {
      ForEach((0...count).reversed(), id: \.self) { shown in
        VStack(alignment: .leading, spacing: 3) {
          ForEach(0..<shown, id: \.self) { index in row(index) }
        }
      }
    }
  }
}

enum DuitSpoken {
  static func day(_ daysLeft: Int) -> String {
    switch daysLeft {
    case ...0: return "오늘"
    case 1: return "내일"
    default: return "\(daysLeft)일 남음"
    }
  }
}

extension EnvironmentValues {
  /// Off the home screen, as beside a charger or on a locked iPad: there
  /// the system takes the background away and other people can look.
  var duitIsOffHomeScreen: Bool {
    !showsWidgetContainerBackground && widgetRenderingMode != .accented
  }
}

extension WidgetConfiguration {
  /// Bookmarks are for the person holding the phone.
  func duitKeptOnHomeScreen(_ families: [WidgetFamily]) -> some WidgetConfiguration {
    disfavoredLocations([.standBy, .lockScreen, .iPhoneWidgetsOnMac], for: families)
  }
}
