import Flutter
import StoreKit
import StoreKitTest
import XCTest

@testable import Runner

/// Buys in the store that Xcode plays for tests. No money and no Apple account is involved.
///
/// An app keeps to the store it found when it was started. A simulator that has never seen these
/// tests learns of the one below too late for that, so they only count from the second run on.
final class DuitPlusTests: XCTestCase {
  private let monthly = "duit_plus_monthly"
  private var store: SKTestSession!

  override func setUp() async throws {
    let url = try XCTUnwrap(
      Bundle(for: Self.self).url(forResource: "DuitPlus", withExtension: "storekit"))
    store = try SKTestSession(contentsOf: url)
    store.resetToDefaultState()
    store.clearTransactions()
    store.disableDialogs = true
    let products = try await Product.products(for: [monthly])
    try XCTSkipIf(products.isEmpty, "The app is still in the App Store. Run these tests again.")
  }

  override func tearDown() async throws {
    store.clearTransactions()
    store = nil
  }

  private func ask(_ method: String, _ id: String? = nil) async -> Any? {
    await DuitPlus.answer(
      FlutterMethodCall(methodName: method, arguments: id.map { ["id": $0] }))
  }

  private func receipts(_ method: String) async throws -> [[String: String]] {
    let answer = await ask(method)
    return try XCTUnwrap(answer as? [[String: String]], "\(String(describing: answer))")
  }

  private func buy() async throws -> [String: String] {
    let answer = await ask("buy", monthly)
    return try XCTUnwrap(answer as? [String: String], "\(String(describing: answer))")
  }

  /// What the App Store has signed, without looking at the signature.
  private func signed(_ data: String?) throws -> [String: Any] {
    let part = try XCTUnwrap(data).split(separator: ".")[1]
      .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    let padded = part.padding(toLength: (part.count + 3) / 4 * 4, withPad: "=", startingAt: 0)
    let json = try JSONSerialization.jsonObject(with: XCTUnwrap(Data(base64Encoded: padded)))
    return try XCTUnwrap(json as? [String: Any])
  }

  func testTellsWhatAMonthCosts() async throws {
    let answer = await ask("offer", monthly)
    let offer = try XCTUnwrap(answer as? [String: String])
    XCTAssertEqual(offer["amount"], "2200")
    XCTAssertEqual(offer["currency"], "KRW")
    XCTAssertTrue(try XCTUnwrap(offer["price"]).contains("2,200"), "\(offer)")
  }

  func testOffersNothingThatIsNotPaidByTheMonth() async {
    for id in ["duit_plus_yearly", "duit_once", "duit_unknown", ""] {
      let offer = await ask("offer", id)
      XCTAssertNil(offer, id)
    }
  }

  func testHandsOutWhatWasBoughtUntilItIsFinished() async throws {
    let before = try await receipts("unfinished")
    XCTAssertEqual(before, [])
    let bought = try await buy()
    let payload = try signed(bought["data"])
    XCTAssertEqual(payload["productId"] as? String, monthly)
    XCTAssertEqual(payload["transactionId"] as? String, bought["id"])

    let waiting = try await receipts("unfinished")
    XCTAssertEqual(waiting.map { $0["id"] }, [bought["id"]])
    _ = await ask("finish", "another")
    let still = try await receipts("unfinished")
    XCTAssertEqual(still.count, 1)

    _ = await ask("finish", bought["id"])
    let after = try await receipts("unfinished")
    XCTAssertEqual(after, [])
    // It can still be found by somebody who asks for it.
    let restored = try await receipts("restore")
    XCTAssertEqual(restored.map { $0["id"] }, [bought["id"]])
  }

  func testHandsOutTheLastOfItsRenewals() async throws {
    let bought = try await buy()
    try store.forceRenewalOfSubscription(productIdentifier: monthly)
    try await until { try await self.receipts("unfinished").first?["id"] != bought["id"] }
    let waiting = try await receipts("unfinished")
    XCTAssertEqual(waiting.count, 1)
    let payload = try signed(waiting[0]["data"])
    XCTAssertEqual(payload["originalTransactionId"] as? String, bought["id"])

    // What came before it has arrived with it.
    _ = await ask("finish", waiting[0]["id"])
    let after = try await receipts("unfinished")
    XCTAssertEqual(after, [])
  }

  func testARenewalIsNotFinishedWithThePurchaseBeforeIt() async throws {
    let bought = try await buy()
    try store.forceRenewalOfSubscription(productIdentifier: monthly)
    try await until { try await self.receipts("unfinished").first?["id"] != bought["id"] }
    _ = await ask("finish", bought["id"])
    let waiting = try await receipts("unfinished")
    XCTAssertEqual(waiting.count, 1)
    XCTAssertNotEqual(waiting[0]["id"], bought["id"])
  }

  func testWaitsForThePersonWhoHasToAllowIt() async throws {
    store.askToBuyEnabled = true
    let outcome = await ask("buy", monthly)
    XCTAssertEqual(outcome as? String, "waiting")
    let before = try await receipts("unfinished")
    XCTAssertEqual(before, [])

    let asked = try XCTUnwrap(store.allTransactions().first)
    try store.approveAskToBuyTransaction(identifier: asked.identifier)
    try await until { try await !self.receipts("unfinished").isEmpty }
  }

  func testKnowsWhatIsPaidForNow() async throws {
    let before = try await receipts("owned")
    XCTAssertEqual(before, [])
    let bought = try await buy()
    _ = await ask("finish", bought["id"])
    let owned = try await receipts("owned")
    XCTAssertEqual(owned.map { $0["id"] }, [bought["id"]])
    let number = try XCTUnwrap(bought["id"].flatMap { UInt($0) })
    try store.refundTransaction(identifier: number)
    try await until { try await self.receipts("owned").isEmpty }
  }

  func testHasNothingToRestoreForSomebodyWhoNeverBought() async throws {
    let restored = try await receipts("restore")
    XCTAssertEqual(restored, [])
  }

  func testSaysWhyItCouldNotBeBought() async throws {
    let unknown = await ask("buy", "duit_unknown")
    XCTAssertEqual((unknown as? FlutterError)?.code, "failed")
    guard #available(iOS 17.0, *) else { return }
    try await store.setSimulatedError(.purchase(.purchaseNotAllowed), forAPI: .purchase)
    let forbidden = await ask("buy", monthly)
    XCTAssertEqual((forbidden as? FlutterError)?.code, "notAllowed")
    try await store.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
    let left = await ask("buy", monthly)
    XCTAssertEqual(left as? String, "cancelled")
  }

  func testKnowsNothingElse() async {
    let answer = await ask("sell")
    XCTAssertTrue((answer as? NSObject) === FlutterMethodNotImplemented)
  }

  /// The store takes a moment for what does not happen in the app.
  private func until(_ isSo: () async throws -> Bool) async throws {
    for _ in 0..<100 {
      if try await isSo() { return }
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    XCTFail("It did not come.")
  }
}
