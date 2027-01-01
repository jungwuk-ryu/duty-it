import Flutter
import Security

/// Keeps the key of the locked diary on this phone, over `com.dutyit.app/safe`.
///
/// It lies in the keychain for this phone alone: neither a backup nor iCloud takes it along, so on
/// another phone the password is asked for.
enum DuitSafe {
  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/safe", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        do {
          switch call.method {
          case "read": result(try read())
          case "keep":
            try keep(call.arguments as? String ?? "")
            result(nil)
          case "drop":
            try drop()
            result(nil)
          default: result(FlutterMethodNotImplemented)
          }
        } catch let failure as Failure {
          result(FlutterError(code: "\(failure.status)", message: nil, details: nil))
        } catch {
          result(FlutterError(code: "unknown", message: nil, details: nil))
        }
      }
  }

  struct Failure: Error { let status: OSStatus }

  private static let place: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.dutyit.app.diary",
    kSecAttrAccount as String: "key",
  ]

  /// Nil where there is none.
  static func read() throws -> String? {
    var found: CFTypeRef?
    let query = place.merging([kSecReturnData as String: true]) { $1 }
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = found as? Data else { throw Failure(status: status) }
    return String(decoding: data, as: UTF8.self)
  }

  static func keep(_ text: String) throws {
    // Changing what is there would leave its old place in the keychain as it is.
    try drop()
    let item = place.merging([
      kSecValueData as String: Data(text.utf8),
      // Pages that were written elsewhere come in while the phone is in a pocket.
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]) { $1 }
    let status = SecItemAdd(item as CFDictionary, nil)
    guard status == errSecSuccess else { throw Failure(status: status) }
  }

  static func drop() throws {
    let status = SecItemDelete(place as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw Failure(status: status)
    }
  }
}
