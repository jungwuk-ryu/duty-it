import Flutter
import LocalAuthentication

/// Makes sure that the phone's owner is there before the diary opens, over `com.dutyit.app/lock`.
enum DuitLock {
  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/lock", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        switch call.method {
        case "way": result(way)
        case "unlock": unlock(reason: call.arguments as? String, result)
        default: result(FlutterMethodNotImplemented)
        }
      }
  }

  /// How owners show that it is them. Nil on a phone without a passcode, which has nothing to lock
  /// with.
  private static var way: String? {
    let context = LAContext()
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return nil }
    // The phone goes by its passcode alone where the app may not use the rest, or after too many
    // tries.
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else {
      return "passcode"
    }
    if #available(iOS 17.0, *), context.biometryType == .opticID { return "optic" }
    return context.biometryType == .touchID ? "touch" : "face"
  }

  private static func unlock(reason: String?, _ result: @escaping FlutterResult) {
    let context = LAContext()
    // Without a reason the system refuses to ask.
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason ?? "듀잇") { isOwner, _ in
      withExtendedLifetime(context) {
        DispatchQueue.main.async { result(isOwner) }
      }
    }
  }
}
