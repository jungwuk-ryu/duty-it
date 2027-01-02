import CoreMotion
import Flutter
import UIKit

/// Tells how the phone is held, over `com.dutyit.app/tilt`, for as long as something on the screen
/// rolls with it.
///
/// It has a motion manager to itself: an alarm that goes off over the app listens to its own, and
/// neither may end what the other began.
@MainActor
final class DuitTilt: NSObject, @preconcurrency FlutterStreamHandler {
  private static let shared = DuitTilt()

  private let motion = CMMotionManager()
  private var last = CGVector.zero

  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterEventChannel(name: "com.dutyit.app/tilt", binaryMessenger: messenger)
      .setStreamHandler(shared)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink)
    -> FlutterError?
  {
    guard motion.isAccelerometerAvailable else { return nil }
    last = CGVector(dx: 9, dy: 9)
    motion.accelerometerUpdateInterval = 1 / 30
    motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
      guard let pull = data?.acceleration else { return }
      MainActor.assumeIsolated {
        guard let self else { return }
        let now = Self.onScreen(pull, turned: Self.orientation)
        // Less than this no one would see, and the app need not wake up for it.
        guard hypot(now.dx - self.last.dx, now.dy - self.last.dy) > 0.02 else { return }
        self.last = now
        let both = [Double(now.dx), Double(now.dy)]
        events(both.withUnsafeBytes { FlutterStandardTypedData(float64: Data($0)) })
      }
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    motion.stopAccelerometerUpdates()
    return nil
  }

  private static var orientation: UIInterfaceOrientation {
    UIApplication.shared.connectedScenes
      .compactMap { ($0 as? UIWindowScene)?.interfaceOrientation }
      .first ?? .portrait
  }

  /// To the right and down what is on the screen. The sensor tells to the right and up the phone,
  /// however that is turned.
  nonisolated static func onScreen(_ pull: CMAcceleration, turned: UIInterfaceOrientation) -> CGVector {
    switch turned {
    case .landscapeRight: CGVector(dx: -pull.y, dy: -pull.x)
    case .landscapeLeft: CGVector(dx: pull.y, dy: pull.x)
    case .portraitUpsideDown: CGVector(dx: -pull.x, dy: pull.y)
    default: CGVector(dx: pull.x, dy: -pull.y)
    }
  }
}
