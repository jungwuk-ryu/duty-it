import AVFoundation
import Accelerate
import Flutter
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers
import Vision
import VisionKit

/// Lets people pick pictures, or take one of the roster they have now, over
/// `com.dutyit.app/pictures`. The system's own picker shows them their library and hands over only
/// what they pick, so the app asks for no permission but the one for the camera, and for that only
/// once somebody wants to take a photo. Nothing is written to a file.
///
/// It also puts a picture among theirs that they want to keep. The system asks them about that, and
/// the app sees none of the others.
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
    case "canSave":
      result(true)
    case "save":
      save(call.arguments, result)
    case "readText":
      look(at: call.arguments, result) { DuitText.lines(on: $0)?.map(\.value) }
    case "canFindThings":
      result(DuitThings.canFind)
    case "findThings":
      look(at: call.arguments, result) { DuitThings.find(on: $0)?.map(\.value) }
    case "isPaper":
      look(at: call.arguments, result) { DuitThings.isPaper($0) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Answers how many pictures were picked, none when the person left the picker.
  private func pick(most: Int, _ result: @escaping FlutterResult) {
    guard answer == nil, let screen = UIViewController.frontmost else { return result(0) }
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
        guard self.answer == nil, let screen = UIViewController.frontmost else { return result(0) }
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

  /// Answers whether the picture is among the person's photos now.
  private func save(_ arguments: Any?, _ result: @escaping FlutterResult) {
    guard let arguments = arguments as? [String: Any],
      let picture = (arguments["picture"] as? FlutterStandardTypedData)?.data
    else { return result(false) }
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { access in
      guard access == .authorized || access == .limited else {
        return DispatchQueue.main.async { result(false) }
      }
      PHPhotoLibrary.shared().performChanges {
        let options = PHAssetResourceCreationOptions()
        options.originalFilename = arguments["name"] as? String
        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: picture, options: options)
      } completionHandler: { isSaved, _ in
        DispatchQueue.main.async { result(isSaved) }
      }
    }
  }

  /// Answers what there is to say about a picture that the app has opened. Null where the phone
  /// cannot tell.
  private func look(
    at arguments: Any?, _ result: @escaping FlutterResult, _ see: @escaping (CGImage) -> Any?
  ) {
    guard let picture = (arguments as? [String: Any]).flatMap(DuitText.picture(from:)) else {
      return result(nil)
    }
    DispatchQueue.global(qos: .userInitiated).async {
      let answer = see(picture)
      DispatchQueue.main.async { result(answer) }
    }
  }
}

extension UIViewController {
  /// The one to show something of the system's over.
  static var frontmost: UIViewController? {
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

/// Finds the things on a photo that somebody could cut out of it, and tells photos on which others
/// could be read about. As with the names, the phone does that itself.
enum DuitThings {
  struct Thing {
    /// How much of each pixel of the photo is the thing, line by line from the top.
    let mask: Data
    /// What it may be, in Vision's words, the likeliest first.
    let names: [String]

    var value: [String: Any] { ["mask": FlutterStandardTypedData(bytes: mask), "names": names] }
  }

  /// The simulator has the request, but not what answers it.
  static var canFind: Bool {
    #if targetEnvironment(simulator)
      return false
    #else
      if #available(iOS 17.0, *) { return true }
      return false
    #endif
  }

  /// More would only be specks.
  private static let most = 8

  /// The largest first. Null where the phone cannot find any, as before iOS 17.
  static func find(on picture: CGImage) -> [Thing]? {
    guard #available(iOS 17.0, *) else { return nil }
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: picture)
    guard (try? handler.perform([request])) != nil else { return nil }
    guard let found = request.results?.first else { return [] }
    let masks = found.allInstances.compactMap { instance in
      (try? found.generateScaledMaskForImage(forInstances: [instance], from: handler))
        .flatMap(Mask.init)
    }
    return masks.sorted { $0.size > $1.size }.prefix(most).map { mask in
      Thing(mask: mask.parts, names: names(in: mask.box, handler))
    }
  }

  private struct Mask {
    let parts: Data
    let size: Int
    /// In parts of the photo, from its left bottom corner.
    let box: CGRect

    init?(_ buffer: CVPixelBuffer) {
      CVPixelBufferLockBaseAddress(buffer, .readOnly)
      defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
      let (width, height) = (CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
      guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent32Float,
        let start = CVPixelBufferGetBaseAddress(buffer)
      else { return nil }
      var from = vImage_Buffer(
        data: start, height: vImagePixelCount(height), width: vImagePixelCount(width),
        rowBytes: CVPixelBufferGetBytesPerRow(buffer))
      var parts = Data(count: width * height)
      var (left, right, top, bottom, size) = (width, 0, height, 0, 0)
      parts.withUnsafeMutableBytes { bytes in
        var to = vImage_Buffer(
          data: bytes.baseAddress, height: from.height, width: from.width, rowBytes: width)
        vImageConvert_PlanarFtoPlanar8(&from, &to, 1, 0, vImage_Flags(kvImageNoFlags))
        for y in 0..<height {
          for x in 0..<width where bytes[y * width + x] > 127 {
            left = min(left, x)
            right = max(right, x + 1)
            top = min(top, y)
            bottom = y + 1
            size += 1
          }
        }
      }
      guard size > 0 else { return nil }
      self.parts = parts
      self.size = size
      let (w, h) = (CGFloat(width), CGFloat(height))
      box = CGRect(
        x: CGFloat(left) / w, y: CGFloat(height - bottom) / h, width: CGFloat(right - left) / w,
        height: CGFloat(bottom - top) / h)
    }
  }

  private static func names(in box: CGRect, _ handler: VNImageRequestHandler) -> [String] {
    let request = VNClassifyImageRequest()
    // With a little of what is around it, as on the photos the phone learned from.
    request.regionOfInterest = box.insetBy(dx: -box.width * 0.06, dy: -box.height * 0.06)
      .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    try? handler.perform([request])
    return (request.results ?? [])
      .filter { $0.confidence > 0.5 && $0.hasMinimumRecall(0.01, forPrecision: 0.8) }
      .sorted { $0.confidence > $1.confidence }
      .map(\.identifier)
  }

  private static let papers: Set = [
    "document", "printed_page", "screenshot", "handwriting", "receipt", "whiteboard", "chart",
    "diagram", "newspaper",
  ]
  private static let screens: Set = ["computer_monitor", "laptop", "computer", "television"]

  /// Whether [picture] shows a screen or a sheet of paper, where a patient could be read about.
  /// Null where the phone cannot tell, as in the simulator.
  static func isPaper(_ picture: CGImage) -> Bool? {
    let handler = VNImageRequestHandler(cgImage: picture)
    let request = VNClassifyImageRequest()
    guard (try? handler.perform([request])) != nil, let results = request.results else {
      return nil
    }
    func most(_ names: Set<String>) -> Float {
      results.filter { names.contains($0.identifier) }.map(\.confidence).max() ?? 0
    }
    let paper = most(papers)
    if paper > 0.2 { return true }
    guard paper > 0.1 || most(screens) > 0.3 else { return false }
    // What is less clear is known by its lines.
    let text = VNDetectTextRectanglesRequest()
    try? handler.perform([text])
    return (text.results ?? []).count >= 5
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
