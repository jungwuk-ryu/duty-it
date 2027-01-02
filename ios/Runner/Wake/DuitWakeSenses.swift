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
  private var steady = SteadyCode()
  private(set) var session: AVCaptureSession?

  /// What this phone has, and may use.
  var kinds: [String] {
    var kinds: [String] = []
    let mayLook = !DuitCamera.isRefused
    if mayLook, DuitCamera.device(.front) != nil { kinds.append("light") }
    if motion.isAccelerometerAvailable { kinds.append("motion") }
    if mayLook, DuitCamera.device(.back) != nil { kinds.append("code") }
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
      guard let device = await openCamera(.back, output: output) else { return false }
      DuitCamera.lookClose(device)
      output.setMetadataObjectsDelegate(self, queue: .main)
      output.metadataObjectTypes = output.availableMetadataObjectTypes.filter(Self.codes.contains)
      timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated {
          // Once it is lit, the room says nothing about how dark it would be.
          if device.lux < Self.dark, device.lightUp() { self?.timer?.invalidate() }
        }
      }
      return true
    default:
      return false
    }
  }

  func stop() {
    motion.stopAccelerometerUpdates()
    timer?.invalidate()
    timer = nil
    steady = SteadyCode()
    if let session {
      self.session = nil
      DuitCamera.stop(session)
    }
  }

  // MARK: Camera

  /// In lux. Below it nothing printed can be made out.
  private static let dark = 12.0

  private static let codes: Set<AVMetadataObject.ObjectType> = [
    .qr, .dataMatrix, .aztec, .pdf417, .code128, .code39, .code39Mod43, .code93, .codabar, .ean13,
    .ean8, .upce, .itf14, .interleaved2of5,
  ]

  private func openCamera(
    _ side: AVCaptureDevice.Position, output: AVCaptureOutput
  ) async -> AVCaptureDevice? {
    guard let (session, device) = await DuitCamera.session(side, output: output) else {
      return nil
    }
    self.session = session
    await DuitCamera.start(session)
    // Turned off again while the camera was starting.
    guard self.session === session else {
      DuitCamera.stop(session)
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
    let seen = objects.compactMap { object in
      (object as? AVMetadataMachineReadableCodeObject).flatMap { code in
        code.stringValue.map {
          SteadyCode.Seen(
            text: "\(code.type.rawValue)\n\($0)",
            center: CGPoint(x: code.bounds.midX, y: code.bounds.midY))
        }
      }
    }
    MainActor.assumeIsolated {
      guard session != nil, !seen.isEmpty else { return }
      if let known {
        tell?("code", seen.contains { Self.matches($0.text, known) })
      } else if let code = steady.take(seen) {
        let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        tell?("code", Self.token(of: code, salt: salt))
      }
    }
  }
}

/// Of all the codes in view the one that is held before the camera, and only once it was read the
/// same a few times in a row: a bent or blurred one may be taken for another.
struct SteadyCode {
  struct Seen {
    let text: String

    /// From nothing to one, both ways.
    let center: CGPoint

    fileprivate var distance: CGFloat { hypot(center.x - 0.5, center.y - 0.5) }
  }

  private static let enough = 3
  private var last: String?
  private var times = 0

  mutating func take(_ seen: [Seen]) -> String? {
    guard let text = seen.min(by: { $0.distance < $1.distance })?.text else { return nil }
    times = text == last ? times + 1 : 1
    last = text
    return times >= Self.enough ? text : nil
  }
}

extension AVCaptureDevice {
  /// Just enough to read by, for who has only just woken up.
  fileprivate func lightUp() -> Bool {
    guard hasTorch, isTorchAvailable, (try? lockForConfiguration()) != nil else { return false }
    defer { unlockForConfiguration() }
    return (try? setTorchModeOn(level: 0.2)) != nil
  }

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
