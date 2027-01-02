@preconcurrency import AVFoundation
import Flutter

/// Reads the QR code of a friend over `com.dutyit.app/code_reader`, and shows what the camera sees
/// under the same name.
@MainActor
final class DuitCodeReader: NSObject {
  private static let shared = DuitCodeReader()
  private static let name = "com.dutyit.app/code_reader"

  private var channel: FlutterMethodChannel?
  private var session: AVCaptureSession?

  static func attach(to registrar: FlutterBaseRegistrar) {
    registrar.register(DuitCameraFactory { shared.session }, withId: name)
    let channel = FlutterMethodChannel(name: name, binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "start": Task { @MainActor in result(await shared.start()) }
      case "stop":
        shared.stop()
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
    shared.channel = channel
  }

  /// Says how it went: `reading`, `refused`, `missing` where there is no camera, or `stopped` when
  /// that came first.
  private func start() async -> String {
    stop()
    let output = AVCaptureMetadataOutput()
    guard let (session, device) = await DuitCamera.session(.back, output: output) else {
      return DuitCamera.isRefused ? "refused" : "missing"
    }
    // Two may have been asked for while the person was asked for leave.
    stop()
    self.session = session
    output.setMetadataObjectsDelegate(self, queue: .main)
    output.metadataObjectTypes = output.availableMetadataObjectTypes.filter { $0 == .qr }
    await DuitCamera.start(session)
    guard self.session === session else {
      DuitCamera.stop(session)
      return "stopped"
    }
    DuitCamera.lookClose(device)
    return "reading"
  }

  private func stop() {
    guard let session else { return }
    self.session = nil
    DuitCamera.stop(session)
  }
}

extension DuitCodeReader: AVCaptureMetadataOutputObjectsDelegate {
  nonisolated func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    let codes = objects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
    MainActor.assumeIsolated {
      guard session != nil, let code = codes.first else { return }
      channel?.invokeMethod("found", arguments: code)
    }
  }
}
