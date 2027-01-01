import SwiftUI
import WidgetKit

/// How a week shares its height among the dates, the bars and what stands
/// under them.
struct DuitDutyRoom {
  /// Between the bars and a line, and between two lines.
  private static let gap: CGFloat = 1.5
  /// Any lower, and the letter in a bar cannot be read.
  private static let leastBar: CGFloat = 14

  let date: CGFloat
  private(set) var bar: CGFloat
  private(set) var lines = 0
  /// How high one is.
  private(set) var line: CGFloat = 0
  /// Too low for letters, a line only tells that something is on.
  private(set) var hasLetters = true

  init(height: CGFloat, isUnder: Bool) {
    date = height < 50 ? 14 : height < 70 ? 16 : 19
    bar = min(30, max(17, height * 0.43))
    guard isUnder else { return }
    let rest = height - date - 1
    line = height < 48 ? 12 : height < 70 ? 13 : 15
    lines = min(2, Int((rest - bar) / (line + Self.gap)))
    guard lines < 1 else { return }
    lines = 1
    // The bars give way, but not for more than they can do without.
    let lower = rest - line - Self.gap
    if lower >= Self.leastBar {
      bar = lower
    } else {
      hasLetters = false
      line = min(6, max(2, rest - bar - Self.gap))
    }
  }

  func top(of index: Int) -> CGFloat {
    date + 1 + bar + Self.gap + CGFloat(index) * (line + Self.gap)
  }
}

/// What stands under the duties of a week, on a grid of days each [width]
/// wide.
struct DuitUnderLines: View {
  @Environment(\.widgetRenderingMode) private var mode
  @Environment(\.duitInk) private var ink

  let under: DuitUnderDuties
  let cells: [DuitDutyCell]
  /// Which of them have names under them.
  let columns: ClosedRange<Int>
  let today: Date
  let room: DuitDutyRoom
  let width: CGFloat
  let height: CGFloat
  let hidesNames: Bool

  var body: some View {
    switch under {
    case .nothing: EmptyView()
    case .entries(let entries):
      names(
        DuitUnderWeek(entries, days: cells.map(\.day), lines: room.lines, columns: columns))
    case .friend(let friend): duties(of: friend)
    }
  }

  private func names(_ week: DuitUnderWeek) -> some View {
    ForEach(week.lines.indices, id: \.self) { index in
      let line = week.lines[index]
      let isLast = index == week.lines.count - 1
      ForEach(line, id: \.first) { mark in
        let left: CGFloat = mark.fromBefore ? 0 : 2
        let days = CGFloat(mark.last - mark.first + 1)
        DuitUnderBand(
          mark: mark, width: days * width - left - (mark.goesOn ? 0 : 2), height: room.line,
          clear: isLast ? clear(mark, in: week).map { $0 - left } : nil,
          more: isLast && mark.first == mark.last ? week.left[mark.first] : 0,
          fontSize: min(width < 46 ? 10 : 11.5, room.line - 3),
          isPast: mark.entry.last < today, hasLetters: room.hasLetters, hidesName: hidesNames
        )
        .offset(x: CGFloat(mark.first) * width + left, y: room.top(of: index))
      }
      if isLast {
        ForEach(uncounted(week, in: line), id: \.self) { column in
          Group {
            if room.hasLetters {
              count(
                week.left[column],
                isOverName: line.contains { $0.first <= column && column <= $0.last })
            } else {
              RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(
                  mode == .accented ? .white.opacity(0.16) : DuitUnderColors.of(.neutral).fill
                )
                .padding(.leading, 2)
            }
          }
          .frame(width: width - 2, height: room.line, alignment: .trailing)
          .offset(x: CGFloat(column) * width, y: room.top(of: index))
        }
      }
    }
  }

  /// How far a name of several days goes before the first count lies on it,
  /// which would cut it off in the middle of a letter.
  private func clear(_ mark: DuitUnderMark, in week: DuitUnderWeek) -> CGFloat? {
    let day = (mark.first...mark.last).first { week.left[$0] > 0 }
    guard mark.first < mark.last, let day else { return nil }
    let letters = CGFloat("+\(week.left[day])".count)
    return CGFloat(day - mark.first + 1) * width - 2 - 3 - letters * 6
  }

  private func count(_ left: Int, isOverName: Bool) -> some View {
    Text("+\(left)").font(.system(size: 9, weight: .bold)).monospacedDigit()
      .foregroundStyle(mode == .accented ? .white : ink.count)
      .padding(.horizontal, 1.5)
      .background(
        isOverName && mode != .accented ? ink.card : .clear,
        in: .rect(cornerRadius: 4))
  }

  /// The days that leave something out which no name of theirs counts: a day
  /// with something on is never to look like one without. Where a band has no
  /// name, it says no more.
  private func uncounted(_ week: DuitUnderWeek, in line: [DuitUnderMark]) -> [Int] {
    week.left.indices.filter { column in
      guard week.left[column] > 0 else { return false }
      guard let above = line.first(where: { $0.first <= column && column <= $0.last }) else {
        return true
      }
      return room.hasLetters && !hidesNames && above.first != above.last
    }
  }

  @ViewBuilder private func duties(of friend: DuitUnderFriend) -> some View {
    if room.hasLetters {
      ForEach(friend.runs(cells), id: \.first) { run in
        let days = run.last - run.first + 1
        ZStack {
          if !run.duty.isOff {
            let ground = Color.duitGround(friend.colors, on: ink.ground)
            Capsule().fill(mode == .accented ? .white.opacity(0.18) : ground)
              .padding(.horizontal, 4)
          }
          HStack(spacing: 0) {
            ForEach(0..<days, id: \.self) { _ in
              DuitDutyLetter(letter: run.duty.letter, size: room.line - 2.5)
                .frame(maxWidth: .infinity)
            }
          }
          .foregroundStyle(
            mode == .accented
              ? .white : run.duty.isOff ? ink.muted : .duitInk(friend.colors))
        }
        .frame(width: CGFloat(days) * width, height: room.line)
        .duitFaded(cells[run.first...run.last].map(\.isFaded))
        .offset(x: CGFloat(run.first) * width, y: room.top(of: 0))
      }
    }
    ForEach(cells.indices.filter { friend.days[cells[$0].day]?.isShared == true }, id: \.self) {
      RoundedRectangle(cornerRadius: 11, style: .continuous)
        .strokeBorder(mode == .accented ? .white : DuitUnderColors.shared, lineWidth: 1.5)
        .frame(width: width - 1, height: height)
        .opacity(cells[$0].isFaded ? 0.4 : 1)
        .offset(x: CGFloat($0) * width + 0.5)
    }
  }
}

extension View {
  /// Sets those of the days it lies over back that are faded, one of them for
  /// each day, and leaves it in one piece with the others: the Dart
  /// `FadesByDay`.
  @ViewBuilder func duitFaded(_ days: [Bool]) -> some View {
    if let first = days.first, days.contains(!first) {
      mask {
        LinearGradient(stops: duitStops(days), startPoint: .leading, endPoint: .trailing)
      }
    } else {
      opacity(days.first == true ? 0.4 : 1)
    }
  }
}

/// How much of it each of the days lets through, with a soft change where one
/// differs from the next.
private func duitStops(_ days: [Bool]) -> [Gradient.Stop] {
  func stop(_ day: Double, _ isFaded: Bool) -> Gradient.Stop {
    .init(color: .black.opacity(isFaded ? 0.4 : 1), location: day / Double(days.count))
  }
  var stops = [stop(0, days[0])]
  for day in 1..<days.count where days[day] != days[day - 1] {
    stops += [stop(Double(day) - 0.15, days[day - 1]), stop(Double(day) + 0.15, days[day])]
  }
  return stops + [stop(Double(days.count), days[days.count - 1])]
}

/// A name on the colour of its kind.
private struct DuitUnderBand: View {
  @Environment(\.widgetRenderingMode) private var mode

  private static let tracking: CGFloat = -0.45

  let mark: DuitUnderMark
  let width: CGFloat
  let height: CGFloat
  /// How far it goes before something lies on it.
  let clear: CGFloat?
  /// How many entries of the same day it stands in front of.
  let more: Int
  /// How large its letters are, unless a little less makes room for all.
  let fontSize: CGFloat
  let isPast: Bool
  let hasLetters: Bool
  let hidesName: Bool

  private var barWidth: CGFloat { mark.fromBefore ? 0 : 2.5 }

  private var tone: DuitUnderTone {
    // Who knows the colours would learn from this one that they apply for a
    // job.
    hidesName && mark.entry.tone == .application ? .neutral : mark.entry.tone
  }

  var body: some View {
    let colors = DuitUnderColors.of(tone)
    let isPlain = mode == .accented
    let left: CGFloat = mark.fromBefore ? 0 : 4.5
    let right: CGFloat = mark.goesOn ? 0 : 4.5
    HStack(spacing: 0) {
      Rectangle().fill(isPlain ? .white.opacity(0.7) : colors.ink).frame(width: barWidth)
      if hasLetters, !hidesName {
        letters(isPlain ? .plain : colors).padding(.leading, 2)
      }
    }
    .frame(width: max(0, width), height: height, alignment: .leading)
    .background(isPlain ? .white.opacity(colors.tint) : colors.fill)
    .clipShape(
      .rect(
        topLeadingRadius: left, bottomLeadingRadius: left, bottomTrailingRadius: right,
        topTrailingRadius: right)
    )
    .opacity(isPast ? 0.72 : 1)
  }

  private func letters(_ colors: DuitUnderColors) -> some View {
    let flag: CGFloat = tone == .deadline ? 9 : 0
    let count = more > 0 ? "+\(more)" : ""
    let taken = barWidth + 2 + flag + CGFloat(count.count) * 6 + (count.isEmpty ? 0 : 3)
    let (name, size) = fitting(min(width, clear ?? width) - taken - 1)
    return HStack(spacing: 0) {
      if flag > 0 {
        Image(systemName: "flag.fill").font(.system(size: 6.5, weight: .bold))
          .foregroundStyle(colors.ink).frame(width: flag)
      }
      Text(name).font(.system(size: size, weight: .bold)).tracking(Self.tracking)
        .foregroundStyle(isPast ? colors.quiet : colors.text)
        .privacySensitive()
      Spacer(minLength: 0)
      if !count.isEmpty {
        Text(count).font(.system(size: 9, weight: .bold)).monospacedDigit()
          .foregroundStyle(colors.quiet).padding(.trailing, 1.5)
      }
    }
    .lineLimit(1).fixedSize(horizontal: false, vertical: true)
  }

  /// The first of its names that fits, and how large, or as many letters as
  /// there is [room] for of the last one. Without room for a single one there
  /// is none.
  private func fitting(_ room: CGFloat) -> (name: String, size: CGFloat) {
    let names = mark.entry.names
    for size in [fontSize, fontSize - 1] {
      if let name = names.first(where: { extent($0, size) <= room }) { return (name, size) }
    }
    var letters = names.last ?? ""
    while !letters.isEmpty, extent(letters, fontSize) > room { letters.removeLast() }
    return (letters, fontSize)
  }

  private func extent(_ text: String, _ size: CGFloat) -> CGFloat {
    (text as NSString).size(withAttributes: [
      .font: UIFont.systemFont(ofSize: size, weight: .bold), .kern: Self.tracking,
    ]).width
  }
}

/// The colours of a kind of entry, as the app's calendar has them.
struct DuitUnderColors {
  let fill: Color
  let ink: Color
  let text: Color
  /// What stands back on the fill, such as a day gone by.
  let quiet: Color
  /// How much of the one colour a tinted home screen has it takes.
  let tint: Double

  private init(fill: Color, ink: Color, text: Color, quiet: Color, tint: Double) {
    self.fill = fill
    self.ink = ink
    self.text = text
    self.quiet = quiet
    self.tint = tint
  }

  private init(
    _ fill: (UInt32, UInt32), ink: (UInt32, UInt32), text: (UInt32, UInt32), tint: Double = 0.16
  ) {
    self.init(
      fill: Color(duitLight: fill.0, dark: fill.1), ink: Color(duitLight: ink.0, dark: ink.1),
      text: Color(duitLight: text.0, dark: text.1), quiet: DuitWidgetColor.muted, tint: tint)
  }

  private static let application = DuitUnderColors(
    fill: Color(duitLight: 0x7442C8, dark: 0x6A45C2),
    ink: Color(duitLight: 0x7442C8, dark: 0xA78BFA), text: .white, quiet: .white.opacity(0.86),
    tint: 0.34)
  private static let deadline = DuitUnderColors(
    (0xFFE7E7, 0x482C32), ink: (0xC63C33, 0xFF9286), text: (0xAE3831, 0xFDA197))
  private static let event = DuitUnderColors(
    (0xE1F0FF, 0x243A4C), ink: (0x395ADD, 0xA5B5FF), text: (0x3652C1, 0xB1BEFE))
  private static let opening = DuitUnderColors(
    (0xE2F5EA, 0x1F3A2C), ink: (0x0E7C4B, 0x5CD49B), text: (0x116F45, 0x73D9A9))
  private static let neutral = DuitUnderColors(
    (0xE7E7E7, 0x303238), ink: (0x74716F, 0xB5B1AE), text: (0x4B5563, 0xC3C8D2))

  /// On a tinted home screen, which leaves colours out.
  static let plain = DuitUnderColors(
    fill: .clear, ink: .white, text: .white, quiet: .white.opacity(0.8), tint: 0)

  /// How many entries a day leaves out.
  static let count = Color(duitLight: 0x4B5563, dark: 0xC3C8D2)
  /// Around a day off that a friend has as well.
  static let shared = Color(duitLight: 0x0A765C, dark: 0x4FD8B3)

  static func of(_ tone: DuitUnderTone) -> DuitUnderColors {
    switch tone {
    case .application: return application
    case .deadline: return deadline
    case .event: return event
    case .opening: return opening
    case .neutral: return neutral
    }
  }
}

extension Color {
  /// Behind a friend's duties, of the light and the dark one of their colour.
  fileprivate static func duitGround(
    _ colors: [UInt32], on ground: (light: UInt32, dark: UInt32)
  ) -> Color {
    Color(
      duitLight: duitMixed(ground.light, colors[0], 0.2),
      dark: duitMixed(ground.dark, colors[0], 0.38))
  }

  /// The letters on it.
  fileprivate static func duitInk(_ colors: [UInt32]) -> Color {
    Color(duitLight: colors[1], dark: duitMixed(colors[0], 0xFFFFFF, 0.62))
  }
}
