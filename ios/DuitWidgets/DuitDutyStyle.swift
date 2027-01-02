import SwiftUI
import WidgetKit

extension Color {
  /// `0xC63C33`.
  init(duit value: UInt32) {
    self.init(
      red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255)
  }

  init(duitLight light: UInt32, dark: UInt32) {
    self.init(
      UIColor {
        UIColor(Color(duit: $0.userInterfaceStyle == .dark ? dark : light))
      })
  }
}

/// So much of [other] in [color], both `0xC63C33`.
func duitMixed(_ color: UInt32, _ other: UInt32, _ part: Double) -> UInt32 {
  [16, 8, 0].reduce(0) { mixed, shift in
    let from = Double(color >> shift & 0xFF)
    let to = Double(other >> shift & 0xFF)
    return mixed | UInt32((from + (to - from) * part).rounded()) << shift
  }
}

/// The colours a kind of duty wears, as the app's `DutyColors` has them.
struct DuitDutyTone {
  let top: Color
  let bottom: Color
  let ink: Color
  /// How much of the one colour a tinted home screen has it takes. Letters
  /// take all of it, so it stays well below that.
  let tint: Double

  private init(
    _ top: (UInt32, UInt32), _ bottom: (UInt32, UInt32), ink: (UInt32, UInt32), tint: Double
  ) {
    self.top = Color(duitLight: top.0, dark: top.1)
    self.bottom = Color(duitLight: bottom.0, dark: bottom.1)
    self.ink = Color(duitLight: ink.0, dark: ink.1)
    self.tint = tint
  }

  private static let day = DuitDutyTone(
    (0xFFE49E, 0x4A3A12), (0xFFC94F, 0x5E4612), ink: (0x5C3800, 0xFFD675), tint: 0.26)
  private static let evening = DuitDutyTone(
    (0xFFC9BA, 0x4D2219), (0xFF9F86, 0x61281C), ink: (0x6A1C09, 0xFFAD98), tint: 0.34)
  private static let night = DuitDutyTone(
    (0x5A60EE, 0x555BF0), (0x3137B8, 0x363CC4), ink: (0xFFFFFF, 0xFFFFFF), tint: 0.46)
  private static let off = DuitDutyTone(
    (0xD9F6EC, 0x123A31), (0xB5EAD8, 0x164638), ink: (0x055A49, 0x74E6C6), tint: 0.1)
  private static let leave = DuitDutyTone(
    (0xDFECFF, 0x16304F), (0xC3DAFF, 0x1A3A63), ink: (0x164A9C, 0x9CC4FF), tint: 0.1)
  private static let education = DuitDutyTone(
    (0xEFF1F5, 0x272B34), (0xDEE2E9, 0x2F343F), ink: (0x343C49, 0xCBD1DC), tint: 0.18)

  static func of(_ duty: DuitDutyDay) -> DuitDutyTone {
    let (usual, tone) = (of(duty.kind), duty.tone)
    guard tone.count == 6 else { return usual }
    return DuitDutyTone(
      (tone[0], tone[1]), (tone[2], tone[3]), ink: (tone[4], tone[5]), tint: usual.tint)
  }

  private static func of(_ kind: DuitDutyKind) -> DuitDutyTone {
    switch kind {
    case .day: return day
    case .evening: return evening
    case .night: return night
    case .off: return off
    case .leave: return leave
    case .education, .call, .unknown: return education
    }
  }
}

enum DuitDutyColor {
  static let sunday = Color(duitLight: 0xC7312F, dark: 0xFF7A7D)
  static let saturday = Color(duitLight: 0x2D66CF, dark: 0x7FA8FF)
  static let today = Color(duit: 0xC63C33)
  static let outline = Color(duitLight: 0xC9CDD5, dark: 0x454852)
  static let button = Color(duitLight: 0xF3F2F1, dark: 0x2C2C30)
}

/// Behind something to press. A tinted home screen has but one colour, so
/// there only a little of it is left under the letters.
struct DuitDutyButtonFill: ViewModifier {
  @Environment(\.widgetRenderingMode) private var mode
  let color: Color
  let radius: CGFloat

  func body(content: Content) -> some View {
    content.background(
      mode == .accented ? Color.white.opacity(0.2) : color, in: .rect(cornerRadius: radius))
  }
}

/// The letter a ward writes for a duty, sized so that "D", "교" and "D12"
/// weigh the same.
struct DuitDutyLetter: View {
  let letter: String
  /// The size of a single Latin letter.
  let size: CGFloat

  private var fitted: CGFloat {
    let isHangul = letter.unicodeScalars.contains { $0.value >= 0x1100 }
    switch letter.count {
    case 1: return isHangul ? size * 0.875 : size
    case 2: return size * (isHangul ? 0.75 : 0.8125)
    default: return size * (isHangul ? 0.625 : 0.6875)
    }
  }

  var body: some View {
    Text(letter).font(.system(size: fitted, weight: .heavy))
      .tracking(letter.count > 1 ? -0.4 : 0).lineLimit(1).fixedSize()
  }
}

/// How much is left until [to]. The system counts it down by itself, so it
/// stays right without another timeline.
struct DuitCountdown: View {
  static let korean = Locale(identifier: "ko_KR")

  let to: Date
  /// When it is drawn: under two days it is told in hours, as in the app.
  let now: Date

  var body: some View { text.environment(\.locale, Self.korean) }

  /// For among other words, in a view whose locale is [korean].
  var text: Text {
    if #available(iOS 18.0, *) {
      var fields: Set<Date.ComponentsFormatStyle.Field> = [.hour, .minute]
      if to.timeIntervalSince(now) >= 48 * 3600 { fields.insert(.day) }
      // The system drops a minute that has begun. Counting it, as the app does,
      // says one minute to the end and changes on the minute of the clock.
      return Text(
        .currentDate,
        format: .offset(
          to: to.addingTimeInterval(59.999), allowedFields: fields, maxFieldCount: 2,
          sign: .never))
    }
    return Text(to, style: .relative)
  }

  /// For over the clock. The phone says it in its own language there, whatever
  /// the view asks for, so it is in digits where that is not Korean.
  var overClock: Text {
    let isKorean = Locale.preferredLanguages.first?.hasPrefix("ko") ?? true
    return isKorean ? text : Text(to, style: .timer)
  }
}

/// The sky at one part of the day, with its sun or moon in the corner below
/// the words.
struct DuitDutySkyView: View {
  let sky: DuitDutySky

  private func orb(_ size: CGFloat) -> RadialGradient {
    let colors: [UInt32] =
      sky.isLight ? [0xFFF6D8, 0xFFC95C, 0xF09A2B] : [0xFFFFFF, 0xD9DEF2, 0xA3ACCF]
    return RadialGradient(
      stops: zip(colors, sky.isLight ? [0, 0.46, 1] : [0, 0.5, 1]).map {
        .init(color: Color(duit: $0), location: $1)
      },
      center: UnitPoint(x: 0.35, y: 0.29), startRadius: 0, endRadius: size * 0.77)
  }

  var body: some View {
    LinearGradient(
      stops: zip(sky.colors, [0, 0.6, 1]).map { .init(color: Color(duit: $0), location: $1) },
      startPoint: .top, endPoint: .bottom
    )
    .overlay {
      GeometryReader { space in
        let side = min(space.size.width, space.size.height)
        let size = side * 0.66
        Circle().fill(orb(size)).frame(width: size, height: size)
          .offset(x: space.size.width - side * 0.43, y: space.size.height - side * 0.355)
      }
    }
    .clipped()
  }
}
