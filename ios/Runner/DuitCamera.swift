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

  static func device(_ side: AVCaptureDevice.Position) -> AVCaptureDevice? {
    AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: side)
  }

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
