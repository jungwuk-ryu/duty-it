import Flutter
import Security
import UIKit

/// Tells the Flutter app which phone it runs on, for the account's list of signed-in devices, over
/// `com.dutyit.app/device`.
enum DuitDevice {
  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/device", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "describe" else { return result(FlutterMethodNotImplemented) }
        guard let key = key() else { return result(nil) }
        result([
          "key": key, "model": model, "isTablet": UIDevice.current.userInterfaceIdiom == .pad,
        ])
      }
  }

  /// Made once and kept in the keychain for this phone alone: a backup put onto another phone
  /// leaves it behind, or the two would pass for one. Nil until the phone was first unlocked.
  private static func key() -> String? {
    let place: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.dutyit.app.device",
      kSecAttrAccount as String: "key",
    ]
    var found: CFTypeRef?
    let query = place.merging([kSecReturnData as String: true]) { $1 }
    switch SecItemCopyMatching(query as CFDictionary, &found) {
    case errSecSuccess:
      return (found as? Data).map { String(decoding: $0, as: UTF8.self) }
    case errSecItemNotFound:
      let made = UUID().uuidString
      let item = place.merging([
        kSecValueData as String: Data(made.utf8),
        kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
      ]) { $1 }
      return SecItemAdd(item as CFDictionary, nil) == errSecSuccess ? made : nil
    default:
      return nil
    }
  }

  /// Such as `iPhone14,2`.
  private static var model: String {
    #if targetEnvironment(simulator)
      return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
    #else
      var system = utsname()
      uname(&system)
      return withUnsafeBytes(of: &system.machine) { bytes in
        String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
      }
    #endif
  }
}
