import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Lets people pick pictures of the calendar they used until now, over `com.dutyit.app/pictures`.
/// The system's own picker shows them their library and hands over only what they pick, so the app
/// asks for no permission. Nothing is written to a file.
final class DuitPictures: NSObject {
  private static let shared = DuitPictures()

  /// What was picked last, until the app has read it.
  private var picked: [NSItemProvider] = []
  private var answer: FlutterResult?

  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/pictures", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in shared.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "pick":
      pick(most: call.arguments as? Int ?? 1, result)
    case "read":
      read(call.arguments as? Int ?? 0, result)
    case "forget":
      picked = []
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Answers how many pictures were picked, none when the person left the picker.
  private func pick(most: Int, _ result: @escaping FlutterResult) {
    guard answer == nil, let screen = Self.frontmost else { return result(0) }
    var configuration = PHPickerConfiguration()
    configuration.filter = .images
    configuration.selectionLimit = most
    configuration.selection = .ordered
    configuration.preferredAssetRepresentationMode = .compatible
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = self
    picker.presentationController?.delegate = self
    answer = result
    screen.present(picker, animated: true)
  }

  private func finish(_ providers: [NSItemProvider]) {
    guard let answer else { return }
    self.answer = nil
    picked = providers
    answer(providers.count)
  }

  /// One picture at a time, or a dozen photos would fill the memory. One kept in iCloud is loaded
  /// first.
  private func read(_ index: Int, _ result: @escaping FlutterResult) {
    guard picked.indices.contains(index) else { return result(nil) }
    picked[index].loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
      DispatchQueue.main.async { result(data.map { FlutterStandardTypedData(bytes: $0) }) }
    }
  }

  private static var frontmost: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    var screen = scene?.windows.first(where: \.isKeyWindow)?.rootViewController
    while let next = screen?.presentedViewController { screen = next }
    return screen
  }
}

extension DuitPictures: PHPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    finish(results.map(\.itemProvider))
  }

  /// Swiped away.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish([])
  }
}
