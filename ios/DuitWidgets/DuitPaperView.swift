import SwiftUI
import WidgetKit

/// The calendar's paper behind a widget, as the app's `PaperPainter` and its
/// scenes have it. Nothing on it moves.
struct DuitPaperView: View {
  let look: DuitPaperLook
  /// How much of a scene's ground there is room for.
  var ground: (CGSize) -> DuitPaperGround? = { _ in nil }

  private var ink: Color { Color(duit: look.ink ?? 0xFFFFFF) }

  var body: some View {
    LinearGradient(
      colors: look.ground.map { Color(duit: $0) }, startPoint: .top, endPoint: .bottom
    )
    .overlay { pattern }
    .overlay {
      GeometryReader { space in
        if let ground = ground(space.size) {
          DuitPaperPicture(look: look, ground: ground, size: space.size)
        }
      }
    }
    .clipped()
  }

  @ViewBuilder private var pattern: some View {
    switch look.pattern {
    case .grid: DuitRules(first: 13, every: 14, isCrossed: true).fill(ink)
    case .line: DuitRules(first: 23, every: 24, isCrossed: false).fill(ink)
    case .dot: DuitSpecks(at: .zero, every: .init(width: 12, height: 12), radius: 1.3, color: ink)
    case .kraft:
      DuitSpecks(
        at: .init(x: 6.9, y: 6.8), every: .init(width: 23, height: 17), radius: 0.65, width: 1.95,
        color: ink)
      DuitSpecks(
        at: .init(x: 21.7, y: 20.3), every: .init(width: 31, height: 29), radius: 0.55, width: 1.3,
        color: ink)
      DuitSpecks(
        at: .init(x: 5.5, y: 6.5), every: .init(width: 11, height: 13), radius: 0.85, color: ink)
    case .night:
      ForEach(DuitStar.all, id: \.x) { star in
        DuitSpecks(
          at: .init(x: star.x * 140, y: star.y * 120), every: .init(width: 140, height: 120),
          radius: star.radius, color: star.color)
      }
    case .snow:
      let every = CGSize(width: 52, height: 56)
      DuitSpecks(at: .init(x: 14, y: 18), every: every, radius: 2.3, color: ink)
      DuitSpecks(at: .init(x: 40, y: 44), every: every, radius: 1.7, color: ink)
      DuitSpecks(at: .init(x: 30, y: 8), every: every, radius: 1.2, color: ink)
    case nil: EmptyView()
    }
  }
}

private struct DuitStar {
  let x: Double
  let y: Double
  let radius: Double
  let color: Color

  static let all = [
    DuitStar(x: 0.12, y: 0.18, radius: 1.3, color: .white.opacity(0.9)),
    DuitStar(x: 0.63, y: 0.09, radius: 1, color: .white.opacity(0.7)),
    DuitStar(x: 0.82, y: 0.41, radius: 1.6, color: Color(duit: 0xFFE7A0)),
    DuitStar(x: 0.33, y: 0.67, radius: 1, color: .white.opacity(0.6)),
    DuitStar(x: 0.51, y: 0.88, radius: 1.3, color: .white.opacity(0.8)),
  ]
}

/// Lines from side to side, and from top to foot where they are crossed.
private struct DuitRules: Shape {
  let first: CGFloat
  let every: CGFloat
  let isCrossed: Bool

  func path(in rect: CGRect) -> Path {
    var path = Path()
    for y in stride(from: first, to: rect.height, by: every) {
      path.addRect(CGRect(x: 0, y: y, width: rect.width, height: 1))
    }
    guard isCrossed else { return path }
    // Where two cross, there is but one ink.
    for x in stride(from: first, to: rect.width, by: every) {
      var top: CGFloat = 0
      for y in stride(from: first, to: rect.height, by: every) {
        path.addRect(CGRect(x: x, y: top, width: 1, height: y - top))
        top = y + 1
      }
      path.addRect(CGRect(x: x, y: top, width: 1, height: max(0, rect.height - top)))
    }
    return path
  }
}

/// Specks in rows, each row a line in round dashes: a thousand of them on
/// their own would be much for a widget to keep.
private struct DuitSpecks: View {
  let at: CGPoint
  let every: CGSize
  let radius: CGFloat
  /// From the middle to the side, where they are longer than high.
  var width: CGFloat?
  let color: Color

  var body: some View {
    let half = (width ?? radius) - radius
    DuitRows(at: CGPoint(x: at.x - half, y: at.y), every: every).stroke(
      color,
      style: StrokeStyle(
        lineWidth: radius * 2, lineCap: .round,
        dash: [max(0.001, half * 2), every.width - max(0.001, half * 2)]))
  }
}

private struct DuitRows: Shape {
  let at: CGPoint
  let every: CGSize

  func path(in rect: CGRect) -> Path {
    var path = Path()
    for y in stride(from: at.y, to: rect.height + every.height, by: every.height) {
      path.move(to: CGPoint(x: at.x, y: y))
      path.addLine(to: CGPoint(x: rect.width + every.width, y: y))
    }
    return path
  }
}

/// The ground of a scene, from its foot up and gone before it meets the words.
private struct DuitPaperPicture: View {
  let look: DuitPaperLook
  let ground: DuitPaperGround
  let size: CGSize

  var body: some View {
    if let file = look.pictureFile, let image = UIImage(contentsOfFile: file.path) {
      let dot = DuitPaperGround.dot(in: size.width)
      let width = CGFloat(DuitPaperGround.width) * dot
      let height = Double(DuitPaperGround.height)
      // 콩이 stands on the edge where not all of it shows.
      let below = ground == .whole ? 0 : Double(look.underfoot)
      Image(uiImage: image).resizable().interpolation(.none)
        .frame(width: width, height: height * dot)
        .mask {
          LinearGradient(
            stops: [
              .init(color: .black, location: (below + ground.solid) / height),
              .init(color: .clear, location: min(1, (below + ground.gone) / height)),
            ], startPoint: .bottom, endPoint: .top)
        }
        .offset(
          x: (size.width - width) / 2, y: size.height - (height - below) * dot)
    }
  }
}

extension DuitWidgetInk {
  /// What can be read on [look].
  init(_ look: DuitPaperLook) {
    let ground = look.ground[0]
    self.init(
      text: Color(duit: look.text), muted: Color(duit: look.muted),
      sunday: Color(duit: look.sunday), saturday: Color(duit: look.saturday),
      outline: Color(duit: look.text).opacity(0.22),
      button: Color(duit: look.text).opacity(look.isNight ? 0.08 : 0.05),
      card: Color(duit: duitMixed(ground, 0xFFFFFF, look.isNight ? 0.07 : 0.72)),
      count: Color(duit: look.muted), ground: (ground, ground))
  }
}

extension View {
  /// Lays a widget on the calendar's paper and writes on it in its inks, or
  /// leaves it on the plain card.
  @ViewBuilder func duitPaper(
    _ look: DuitPaperLook?, ground: @escaping (CGSize) -> DuitPaperGround? = { _ in nil }
  ) -> some View {
    if let look {
      environment(\.duitInk, DuitWidgetInk(look))
        .environment(\.colorScheme, look.isNight ? .dark : .light)
        .containerBackground(for: .widget) { DuitPaperView(look: look, ground: ground) }
    } else {
      containerBackground(DuitWidgetColor.surface, for: .widget)
    }
  }
}
