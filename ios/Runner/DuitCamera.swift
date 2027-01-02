@preconcurrency import AVFoundation
import Flutter

/// The camera for what is held before it. Of what it sees nothing is kept.
@MainActor
enum DuitCamera {
  private static let work = DispatchQueue(label: "com.dutyit.app.camera")

  /// Whether the person has said no to it, here or for the whole phone.
  static var isRefused: Bool {
    [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
  }

  /// On the back one that changes to its widest lens by itself for what is held too close for the
  /// others, where the phone has such a camera.
  static func device(_ side: AVCaptureDevice.Position) -> AVCaptureDevice? {
    let close: [AVCaptureDevice.DeviceType] =
      side == .back ? [.builtInTripleCamera, .builtInDualWideCamera] : []
    for type in close + [.builtInWideAngleCamera] {
      if let device = AVCaptureDevice.default(type, for: .video, position: side) { return device }
    }
    return nil
  }

  /// Sharp on a code the size of a thumb, which people hold right before the camera.
  static func lookClose(_ device: AVCaptureDevice) {
    guard (try? device.lockForConfiguration()) != nil else { return }
    defer { device.unlockForConfiguration() }
    if device.isFocusModeSupported(.continuousAutoFocus) {
      device.focusMode = .continuousAutoFocus
    }
    if device.isAutoFocusRangeRestrictionSupported {
      device.autoFocusRangeRestriction = .near
    }
    // The widest lens comes first, and has all too much in view.
    let usual = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) }
    device.videoZoomFactor = min(
      usual ?? zoomFromAfar(device), device.activeFormat.videoMaxZoomFactor)
  }

  /// A lens that is sharp only from some way off needs the picture drawn nearer, for a code to be
  /// as large in it as it would be from close by.
  private static func zoomFromAfar(_ device: AVCaptureDevice) -> CGFloat {
    guard device.minimumFocusDistance > 0 else { return 1 }
    let view = Double(device.activeFormat.videoFieldOfView) * .pi / 180
    let wanted = codeWidth / tan(view / 2)
    return CGFloat(min(2, max(1, Double(device.minimumFocusDistance) / wanted)))
  }

  /// In millimeters. It fills half the picture.
  private static let codeWidth = 40.0

  /// One that has yet to `start`. Nil where the phone has no such camera, or may not use it.
  static func session(
    _ side: AVCaptureDevice.Position, output: AVCaptureOutput
  ) async -> (AVCaptureSession, AVCaptureDevice)? {
    guard let device = device(side), await AVCaptureDevice.requestAccess(for: .video),
      let input = try? AVCaptureDeviceInput(device: device)
    else { return nil }
    let session = AVCaptureSession()
    guard session.canAddInput(input), session.canAddOutput(output) else { return nil }
    session.addInput(input)
    session.addOutput(output)
    return (session, device)
  }

  static func start(_ session: AVCaptureSession) async {
    await withCheckedContinuation { done in
      work.async {
        session.startRunning()
        done.resume()
      }
    }
  }

  /// It takes a while, and nobody waits for it.
  static func stop(_ session: AVCaptureSession) {
    work.async { session.stopRunning() }
  }
}

/// What the camera sees, for holding something before it.
final class DuitCameraFactory: NSObject, FlutterPlatformViewFactory {
  private let session: @MainActor () -> AVCaptureSession?

  init(session: @escaping @MainActor () -> AVCaptureSession?) {
    self.session = session
  }

  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    MainActor.assumeIsolated { DuitCameraView(session: session()) }
  }
}

private final class DuitCameraView: NSObject, FlutterPlatformView {
  private final class Preview: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
  }

  private let preview = Preview()

  init(session: AVCaptureSession?) {
    super.init()
    preview.backgroundColor = .black
    preview.isUserInteractionEnabled = false
    let layer = preview.layer as? AVCaptureVideoPreviewLayer
    layer?.videoGravity = .resizeAspectFill
    layer?.session = session
  }

  func view() -> UIView { preview }
}
