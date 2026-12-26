import XCTest

@testable import Runner

final class RunnerTests: XCTestCase {
  func testLaunchAfterFirebaseIsAlreadyConfigured() async {
    await MainActor.run {
      // The host app initialized Firebase already, as an App Intent can.
      XCTAssertTrue(AppDelegate.prepareFirebase())
    }
  }
}
