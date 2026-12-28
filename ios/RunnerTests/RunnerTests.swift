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

  func testReadsTheNamesOfARoster() throws {
    let names = ["강예린", "한지수", "남궁민"]
    let (width, height, row) = (320, 240, 80)
    var pixels = Data(count: width * height * 4)
    pixels.withUnsafeMutableBytes { bytes in
      let context = CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
      context.setFillColor(UIColor.white.cgColor)
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
      // From the top left, as UIKit draws.
      context.translateBy(x: 0, y: CGFloat(height))
      context.scaleBy(x: 1, y: -1)
      UIGraphicsPushContext(context)
      for (index, name) in names.enumerated() {
        (name as NSString).draw(
          at: CGPoint(x: 40, y: index * row + 22),
          withAttributes: [.font: UIFont.systemFont(ofSize: 32)])
      }
      UIGraphicsPopContext()
    }
    let arguments: [String: Any] = [
      "pixels": FlutterStandardTypedData(bytes: pixels), "width": width, "height": height,
    ]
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
      DuitText.picture(from: arguments.merging(["height": height + 1]) { $1 }),
      "more pixels than there are")
  }
}
