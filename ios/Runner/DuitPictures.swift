import AVFoundation
import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import Vision
import VisionKit

/// Lets people pick pictures of the roster they have now, or take one, over
/// `com.dutyit.app/pictures`. The system's own picker shows them their library and hands over only
/// what they pick, so the app asks for no permission but the one for the camera, and for that only
/// once somebody wants to take a photo. Nothing is written to a file.
final class DuitPictures: NSObject {
  private static let shared = DuitPictures()

  /// What was picked or taken last, until the app has read it.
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
    case "canTake":
      result(VNDocumentCameraViewController.isSupported)
    case "take":
      take(result)
    case "read":
      read(call.arguments as? Int ?? 0, result)
    case "forget":
      picked = []
      result(nil)
    case "readText":
      readText(call.arguments, result)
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

  /// Answers 1 with a photo that was taken now, and 0 when the person left the camera. The camera
  /// is the one for documents: it finds the sheet by itself and lays it straight.
  private func take(_ result: @escaping FlutterResult) {
    AVCaptureDevice.requestAccess(for: .video) { isAllowed in
      DispatchQueue.main.async {
        guard isAllowed else {
          return result(FlutterError(code: "refused", message: nil, details: nil))
        }
        guard self.answer == nil, let screen = Self.frontmost else { return result(0) }
        let camera = VNDocumentCameraViewController()
        camera.delegate = self
        self.answer = result
        screen.present(camera, animated: true)
      }
    }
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

  /// Answers what is written on a picture that the app has laid straight. Null where the phone
  /// cannot read Korean.
  private func readText(_ arguments: Any?, _ result: @escaping FlutterResult) {
    guard let picture = (arguments as? [String: Any]).flatMap(DuitText.picture(from:)) else {
      return result(nil)
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let lines = DuitText.lines(on: picture)
      DispatchQueue.main.async { result(lines?.map(\.value)) }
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

/// Reads the names beside the rows of a roster. The phone does that itself: neither the picture nor
/// a name on it goes anywhere.
enum DuitText {
  struct Line: Equatable {
    let text: String
    /// In pixels from the top left.
    let box: CGRect
    let isSure: Bool

    var value: [String: Any] {
      [
        "text": text, "left": box.minX, "top": box.minY, "right": box.maxX, "bottom": box.maxY,
        "sure": isSure,
      ]
    }
  }

  static func picture(from arguments: [String: Any]) -> CGImage? {
    guard let pixels = (arguments["pixels"] as? FlutterStandardTypedData)?.data,
      let width = arguments["width"] as? Int, let height = arguments["height"] as? Int,
      width > 0, height > 0, pixels.count == width * height * 4,
      let provider = CGDataProvider(data: pixels as CFData)
    else { return nil }
    return CGImage(
      width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
  }

  /// Null where the phone does not know Korean, as before iOS 16.
  static func lines(on picture: CGImage) -> [Line]? {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    guard (try? request.supportedRecognitionLanguages())?.contains("ko-KR") == true else {
      return nil
    }
    request.recognitionLanguages = ["ko-KR", "en-US"]
    // Names are in no dictionary: correcting them makes words of them.
    request.usesLanguageCorrection = false
    guard (try? VNImageRequestHandler(cgImage: picture).perform([request])) != nil else {
      return nil
    }
    let (width, height) = (CGFloat(picture.width), CGFloat(picture.height))
    return (request.results ?? []).compactMap { found in
      guard let best = found.topCandidates(1).first else { return nil }
      let box = found.boundingBox
      return Line(
        text: best.string,
        box: CGRect(
          x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width,
          height: box.height * height),
        isSure: best.confidence > 0.4)
    }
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

extension DuitPictures: VNDocumentCameraViewControllerDelegate {
  /// A roster is one sheet, so only the first page counts.
  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan
  ) {
    controller.dismiss(animated: true)
    guard scan.pageCount > 0 else { return finish([]) }
    let page = scan.imageOfPage(at: 0)
    let provider = NSItemProvider()
    provider.registerDataRepresentation(
      forTypeIdentifier: UTType.jpeg.identifier, visibility: .ownProcess
    ) { done in
      done(page.jpegData(compressionQuality: 0.92), nil)
      return nil
    }
    finish([provider])
  }

  func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
    controller.dismiss(animated: true)
    finish([])
  }

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController, didFailWithError error: Error
  ) {
    controller.dismiss(animated: true)
    let answer = self.answer
    self.answer = nil
    answer?(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
  }
}
