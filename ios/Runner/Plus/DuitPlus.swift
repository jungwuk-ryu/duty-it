import Flutter
import StoreKit
import UIKit

/// The App Store's side of 듀잇 플러스, over `com.dutyit.app/plus`.
///
/// Whether a subscription is good is for the server to say. What the store hands out goes there
/// signed as it is, and is finished only once the server has it: until then the store hands it out
/// again each time the app starts.
enum DuitPlus {
  private static var channel: FlutterMethodChannel?
  private static var updates: Task<Void, Never>?

  static func attach(to messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.dutyit.app/plus", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      Task { @MainActor in result(await answer(call)) }
    }
    self.channel = channel
    follow()
  }

  /// Tells the app of what comes without anybody buying here: renewals, and purchases that were made
  /// on another device or had to be allowed first.
  private static func follow() {
    updates?.cancel()
    updates = Task {
      for await _ in Transaction.updates {
        await MainActor.run { channel?.invokeMethod("changed", arguments: nil) }
      }
    }
  }

  @MainActor
  static func answer(_ call: FlutterMethodCall) async -> Any? {
    let id = (call.arguments as? [String: Any])?["id"] as? String ?? ""
    do {
      switch call.method {
      case "offer": return try await offer(id)
      case "buy": return try await buy(id)
      case "unfinished": return await DuitReceipt.newest(of: Transaction.unfinished)
      case "owned": return await DuitReceipt.newest(of: Transaction.currentEntitlements)
      case "restore": return try await restore()
      case "finish":
        await finish(id)
        return nil
      case "manage": return await manage()
      default: return FlutterMethodNotImplemented
      }
    } catch {
      return refusal(error)
    }
  }

  /// What a month costs here, or nil while the store does not sell it by the month.
  private static func offer(_ id: String) async throws -> [String: String]? {
    guard let product = try await Product.products(for: [id]).first,
      let period = product.subscription?.subscriptionPeriod, period.unit == .month,
      period.value == 1
    else { return nil }
    return [
      "price": product.displayPrice, "amount": "\(product.price)",
      "currency": product.priceFormatStyle.currencyCode,
    ]
  }

  /// The purchase, or a word on why there is none yet.
  @MainActor
  private static func buy(_ id: String) async throws -> Any {
    guard let product = try await Product.products(for: [id]).first else {
      throw Product.PurchaseError.productUnavailable
    }
    let outcome: Product.PurchaseResult
    if #available(iOS 17.0, *), let scene = UIViewController.frontmost?.view.window?.windowScene {
      outcome = try await product.purchase(confirmIn: scene)
    } else {
      outcome = try await product.purchase()
    }
    switch outcome {
    case .success(let transaction): return DuitReceipt(transaction).value
    case .pending: return "waiting"
    case .userCancelled: return "cancelled"
    @unknown default: return "cancelled"
    }
  }

  /// What this person's Apple account has. The store asks them to sign in where it knows of nothing.
  private static func restore() async throws -> Any {
    let known = await DuitReceipt.newest(of: Transaction.currentEntitlements)
    if !known.isEmpty { return known }
    try await AppStore.sync()
    return await DuitReceipt.newest(of: Transaction.currentEntitlements)
  }

  /// Tells the store that this purchase has arrived, and with it all before it.
  private static func finish(_ id: String) async {
    var waiting: [VerificationResult<Transaction>] = []
    for await transaction in Transaction.unfinished { waiting.append(transaction) }
    guard let arrived = waiting.map(DuitReceipt.init).first(where: { $0.id == id }) else { return }
    for transaction in waiting {
      let receipt = DuitReceipt(transaction)
      guard receipt.subscription == arrived.subscription, receipt.date <= arrived.date else {
        continue
      }
      await transaction.unsafePayloadValue.finish()
    }
  }

  /// Shows where to end the subscription, and answers once that is closed again.
  @MainActor
  private static func manage() async -> Bool {
    guard let scene = UIViewController.frontmost?.view.window?.windowScene else { return false }
    do {
      try await AppStore.showManageSubscriptions(in: scene)
      return true
    } catch {
      return false
    }
  }

  private static func refusal(_ error: Error) -> Any {
    switch error {
    case StoreKitError.userCancelled: return "cancelled"
    case Product.PurchaseError.purchaseNotAllowed:
      return FlutterError(code: "notAllowed", message: nil, details: nil)
    default:
      return FlutterError(code: "failed", message: "\(type(of: error))", details: nil)
    }
  }
}

/// A purchase the way the server wants it.
struct DuitReceipt {
  init(_ transaction: VerificationResult<Transaction>) {
    // The server looks at the signature itself, whatever the phone makes of it.
    let payload = transaction.unsafePayloadValue
    id = String(payload.id)
    subscription = payload.originalID
    data = transaction.jwsRepresentation
    date = payload.purchaseDate
    renews = payload.productType == .autoRenewable
  }

  let id: String

  /// The number of the first purchase, which all renewals share.
  let subscription: UInt64

  /// Signed by the App Store.
  let data: String
  let date: Date
  let renews: Bool

  var value: [String: String] { ["id": id, "data": data] }

  /// The last purchase of each subscription: that one tells of all before it.
  static func newest(of transactions: Transaction.Transactions) async -> [[String: String]] {
    var found: [UInt64: DuitReceipt] = [:]
    for await transaction in transactions {
      let receipt = DuitReceipt(transaction)
      guard receipt.renews else { continue }
      if let other = found[receipt.subscription], other.date > receipt.date { continue }
      found[receipt.subscription] = receipt
    }
    return found.values.sorted { $0.date < $1.date }.map(\.value)
  }
}
