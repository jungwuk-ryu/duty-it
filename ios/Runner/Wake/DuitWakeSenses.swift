@preconcurrency import AVFoundation
import CoreMotion
import CryptoKit
import Flutter

/// Notices the light in the room, how the phone is moved and what is held before the camera, while a
/// mission is on. Of what the camera sees nothing is kept.
@MainActor
final class WakeSenses: NSObject {
  static let shared = WakeSenses()

  var tell: ((_ kind: String, _ value: Any) -> Void)?

  private let motion = CMMotionManager()
  private var timer: Timer?
  private var known: String?
  fileprivate private(set) var session: AVCaptureSession?

  /// What this phone has, and may use.
  var kinds: [String] {
    var kinds: [String] = []
    let mayLook = ![.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video))
    if mayLook, camera(.front) != nil { kinds.append("light") }
    if motion.isAccelerometerAvailable { kinds.append("motion") }
    if mayLook, camera(.back) != nil { kinds.append("code") }
    return kinds
  }

  /// False where the phone cannot, or may not. For a code, `known` is the one to look for. Without it
  /// whatever comes first is told, in a form nobody can read.
  func start(_ kind: String?, known: String?) async -> Bool {
    stop()
    self.known = known
    switch kind {
    case "motion":
      guard motion.isAccelerometerAvailable else { return false }
      motion.accelerometerUpdateInterval = 0.04
      motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
        guard let pull = data?.acceleration else { return }
        let force = (pull.x * pull.x + pull.y * pull.y + pull.z * pull.z).squareRoot()
        MainActor.assumeIsolated { self?.tell?("motion", force) }
      }
      return true
    case "light":
      guard let device = await openCamera(.front, output: AVCaptureVideoDataOutput()) else {
        return false
      }
      timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tell?("light", device.lux) }
      }
      return true
    case "code":
      let output = AVCaptureMetadataOutput()
      guard await openCamera(.back, output: output) != nil else { return false }
      output.setMetadataObjectsDelegate(self, queue: .main)
      output.metadataObjectTypes = output.availableMetadataObjectTypes.filter(Self.codes.contains)
      return true
    default:
      return false
    }
  }

  func stop() {
    motion.stopAccelerometerUpdates()
    timer?.invalidate()
    timer = nil
    if let session {
      self.session = nil
      // It takes a while, and nobody waits for it.
      Self.work.async { session.stopRunning() }
    }
  }

  // MARK: Camera

  private static let work = DispatchQueue(label: "com.dutyit.app.wake")
  private static let codes: Set<AVMetadataObject.ObjectType> = [
    .qr, .dataMatrix, .aztec, .pdf417, .code128, .code39, .code39Mod43, .code93, .codabar, .ean13,
    .ean8, .upce, .itf14, .interleaved2of5,
  ]

  private func camera(_ side: AVCaptureDevice.Position) -> AVCaptureDevice? {
    AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: side)
  }

  private func openCamera(
    _ side: AVCaptureDevice.Position, output: AVCaptureOutput
  ) async -> AVCaptureDevice? {
    guard let device = camera(side), await AVCaptureDevice.requestAccess(for: .video),
      let input = try? AVCaptureDeviceInput(device: device)
    else { return nil }
    let session = AVCaptureSession()
    guard session.canAddInput(input), session.canAddOutput(output) else { return nil }
    session.addInput(input)
    session.addOutput(output)
    self.session = session
    await withCheckedContinuation { done in
      Self.work.async {
        session.startRunning()
        done.resume()
      }
    }
    // Turned off again while the camera was starting.
    guard self.session === session else {
      Self.work.async { session.stopRunning() }
      return nil
    }
    return device
  }

  /// Says whether it is the same code, and nothing of what it says.
  nonisolated static func token(of code: String, salt: Data) -> String {
    let mark = HMAC<SHA256>.authenticationCode(
      for: Data(code.utf8), using: SymmetricKey(data: salt))
    return salt.base64EncodedString() + "." + Data(mark).base64EncodedString()
  }

  nonisolated static func matches(_ code: String, _ token: String) -> Bool {
    guard let salt = token.split(separator: ".").first.flatMap({ Data(base64Encoded: String($0)) })
    else { return false }
    return self.token(of: code, salt: salt) == token
  }
}

extension WakeSenses: AVCaptureMetadataOutputObjectsDelegate {
  nonisolated func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    let codes = objects.compactMap { object in
      (object as? AVMetadataMachineReadableCodeObject).flatMap { code in
        code.stringValue.map { "\(code.type.rawValue)\n\($0)" }
      }
    }
    MainActor.assumeIsolated {
      guard session != nil, let code = codes.first else { return }
      if let known {
        tell?("code", codes.contains { Self.matches($0, known) })
      } else {
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        tell?("code", Self.token(of: code, salt: salt))
      }
    }
  }
}

extension AVCaptureDevice {
  /// How bright the room is, from how the camera has to open up for it. Rough, but a lit room is ten
  /// times as bright as a dark one.
  fileprivate var lux: Double {
    let seconds = exposureDuration.seconds
    guard seconds > 0, iso > 0 else { return 0 }
    let aperture = Double(lensAperture)
    let exposure =
      log2(aperture * aperture / seconds) - log2(Double(iso) / 100) + Double(exposureTargetOffset)
    return 2.5 * exp2(exposure)
  }
}

/// What the camera on the back sees, for holding something before it.
final class WakeCameraFactory: NSObject, FlutterPlatformViewFactory {
  func create(
    withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?
  ) -> FlutterPlatformView {
    MainActor.assumeIsolated { WakeCameraView(session: WakeSenses.shared.session) }
  }
}

private final class WakeCameraView: NSObject, FlutterPlatformView {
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
