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
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
      // The phone goes by its passcode alone where no face is enrolled, or after too many tries.
      // Where it was the owner who said no to Face ID, nobody tells them again that there is one.
      let isRefused =
        context.biometryType == .faceID && error?.code == LAError.biometryNotAvailable.rawValue
      return isRefused ? "faceOff" : "passcode"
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
