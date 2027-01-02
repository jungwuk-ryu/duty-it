import Flutter
import UIKit

/// Lets people keep a file that the app made, over `com.dutyit.app/files`. The system asks them
/// where to, and the app sees none of their other files.
final class DuitFiles: NSObject {
  private static let shared = DuitFiles()

  private var folder: URL?
  private var answer: FlutterResult?

  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/files", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in shared.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "canSave":
      result(true)
    case "save":
      save(call.arguments, result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Answers true once the file is there, and nil when the person left without saying where to.
  private func save(_ arguments: Any?, _ result: @escaping FlutterResult) {
    guard answer == nil, let screen = UIViewController.frontmost,
      let arguments = arguments as? [String: Any],
      let content = (arguments["content"] as? FlutterStandardTypedData)?.data,
      let name = arguments["name"] as? String
    else { return result(false) }
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let file = folder.appendingPathComponent(name)
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try content.write(to: file)
    } catch {
      try? FileManager.default.removeItem(at: folder)
      return result(false)
    }
    self.folder = folder
    answer = result
    let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
    picker.delegate = self
    picker.presentationController?.delegate = self
    screen.present(picker, animated: true)
  }

  private func finish(_ isSaved: Bool?) {
    // It is where the person wanted it. None is to be left lying here.
    if let folder { try? FileManager.default.removeItem(at: folder) }
    folder = nil
    answer?(isSaved)
    answer = nil
  }
}

extension DuitFiles: UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
  func documentPicker(_: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    finish(!urls.isEmpty)
  }

  func documentPickerWasCancelled(_: UIDocumentPickerViewController) {
    finish(nil)
  }

  /// Swiped away.
  func presentationControllerDidDismiss(_: UIPresentationController) {
    finish(nil)
  }
}
