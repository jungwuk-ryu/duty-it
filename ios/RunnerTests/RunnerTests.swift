import CoreMotion
import Flutter
import XCTest

@testable import Runner

final class RunnerTests: XCTestCase {
  func testLaunchAfterFirebaseIsAlreadyConfigured() async {
    await MainActor.run {
      // The host app initialized Firebase already, as an App Intent can.
      XCTAssertTrue(AppDelegate.prepareFirebase())
    }
  }

  func testPullsDownTheScreenHoweverThePhoneStands() {
    // What the sensor tells while the foot of the screen is the lower one.
    let upright: [(UIInterfaceOrientation, Double, Double)] = [
      (.portrait, 0, -1), (.portraitUpsideDown, 0, 1),
      // The home button is to the right, and the left side of the phone is down.
      (.landscapeRight, -1, 0), (.landscapeLeft, 1, 0),
    ]
    for (turned, x, y) in upright {
      let pull = DuitTilt.onScreen(CMAcceleration(x: x, y: y, z: 0), turned: turned)
      XCTAssertEqual(pull, CGVector(dx: 0, dy: 1), "\(turned.rawValue)")
      // A quarter turn clockwise has the right of the screen down.
      let right = DuitTilt.onScreen(CMAcceleration(x: -y, y: x, z: 0), turned: turned)
      XCTAssertEqual(right, CGVector(dx: 1, dy: 0), "\(turned.rawValue)")
    }
  }

  func testReadsTheNamesOfARoster() throws {
    let names = ["강예린", "한지수", "남궁민"]
    let row = 80
    let arguments = arguments(width: 320, height: 240) { _ in
      for (index, name) in names.enumerated() {
        (name as NSString).draw(
          at: CGPoint(x: 40, y: index * row + 22),
          withAttributes: [.font: UIFont.systemFont(ofSize: 32)])
      }
    }
    let picture = try XCTUnwrap(DuitText.picture(from: arguments))
    guard let lines = DuitText.lines(on: picture) else {
      throw XCTSkip("This iOS does not read Korean.")
    }
    XCTAssertEqual(lines.map(\.text), names)
    for (index, line) in lines.enumerated() {
      XCTAssertEqual(Int(line.box.midY) / row, index, "from the top")
      XCTAssertEqual(line.box.minX, 40, accuracy: 8)
    }
    XCTAssertNil(
      DuitText.picture(from: arguments.merging(["height": 241]) { $1 }),
      "more pixels than there are")
  }

  func testFindsEachThingOnAPhoto() throws {
    let (width, height) = (520, 360)
    let photo = try XCTUnwrap(
      DuitText.picture(
        from: arguments(width: width, height: height) { context in
          self.table(context, width: width, height: height)
          self.stand("🧸", at: CGPoint(x: 30, y: 60), size: 210)
          self.stand("🌵", at: CGPoint(x: 290, y: 100), size: 170)
        }))
    guard let things = DuitThings.find(on: photo) else {
      throw XCTSkip("This iOS does not find things.")
    }
    guard things.count == 2 else { return XCTFail("found \(things.count)") }
    func holds(_ thing: DuitThings.Thing, _ x: Int, _ y: Int) -> Bool {
      thing.mask[thing.mask.startIndex + y * width + x] > 127
    }
    XCTAssertEqual(things.map(\.mask.count), [width * height, width * height])
    // The bear is larger.
    XCTAssertTrue(holds(things[0], 140, 190))
    XCTAssertFalse(holds(things[0], 380, 200))
    XCTAssertTrue(holds(things[1], 380, 200))
    XCTAssertFalse(holds(things[1], 140, 190))
    XCTAssertFalse(things.contains { holds($0, 5, 5) })
  }

  func testTellsAPageFromAThing() throws {
    let page = try XCTUnwrap(
      DuitText.picture(
        from: arguments(width: 480, height: 640) { _ in
          for row in 0..<22 {
            ("\(row + 1)  Room 72\(row)  D E N O D E  08:00  Vital signs" as NSString).draw(
              at: CGPoint(x: 24, y: 16 + row * 28),
              withAttributes: [.font: UIFont.systemFont(ofSize: 15)])
          }
        }))
    let bear = try XCTUnwrap(
      DuitText.picture(
        from: arguments(width: 480, height: 360) { context in
          self.table(context, width: 480, height: 360)
          self.stand("🧸", at: CGPoint(x: 110, y: 40), size: 240)
        }))
    guard let isPaper = DuitThings.isPaper(page) else {
      throw XCTSkip("This iOS does not tell what is on a picture.")
    }
    XCTAssertTrue(isPaper)
    XCTAssertEqual(DuitThings.isPaper(bear), false)
  }

  /// A picture as the app hands it over, drawn on white from the top left.
  private func arguments(
    width: Int, height: Int, _ draw: (CGContext) -> Void
  ) -> [String: Any] {
    var pixels = Data(count: width * height * 4)
    pixels.withUnsafeMutableBytes { bytes in
      let context = CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      context.setFillColor(UIColor.white.cgColor)
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
      context.translateBy(x: 0, y: CGFloat(height))
      context.scaleBy(x: 1, y: -1)
      UIGraphicsPushContext(context)
      draw(context)
      UIGraphicsPopContext()
    }
    return ["pixels": FlutterStandardTypedData(bytes: pixels), "width": width, "height": height]
  }

  /// Light falling on a table.
  private func table(_ context: CGContext, width: Int, height: Int) {
    let colors = [UIColor(white: 0.94, alpha: 1), UIColor(white: 0.72, alpha: 1)].map(\.cgColor)
    let light = CGGradient(
      colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
    context.drawLinearGradient(
      light, start: .zero, end: CGPoint(x: 0, y: height), options: [])
  }

  private func stand(_ thing: String, at place: CGPoint, size: CGFloat) {
    (thing as NSString).draw(at: place, withAttributes: [.font: UIFont.systemFont(ofSize: size)])
  }
}
