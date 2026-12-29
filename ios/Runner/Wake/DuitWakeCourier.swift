import Flutter
import firebase_auth
import firebase_core
import package_info_plus
import path_provider_foundation

/// Has this phone ring by what was changed on another device while the app is not to be seen. The
/// app does so itself where it is in memory. Otherwise it runs without any page, as Android has it
/// do in `WakeCourier.kt`.
@MainActor
enum DuitWakeCourier {
  /// The system gives half a minute.
  private static let longest: TimeInterval = 25
  /// How long the app may take to get ready.
  private static let patience: TimeInterval = 8
  private static var isOnItsWay = false
  private static var onBack: (() -> Void)?

  static func send() async {
    guard ringsHere else { return }
    let start = Date()
    // The system may start the app itself, out of sight, and that takes a moment. So does the push
    // before this one.
    while isOnItsWay || (DuitWake.isAppThere && !DuitWake.isAppReady),
      -start.timeIntervalSinceNow < patience
    {
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    let end = start.addingTimeInterval(longest)
    if !DuitWake.isAppReady { await goAlone(until: end) }
    if DuitWake.isAppReady { await wait(until: end) { DuitWake.ask("sync", onDone: $0) } }
  }

  private static func goAlone(until end: Date) async {
    guard !isOnItsWay else { return }
    isOnItsWay = true
    let engine = FlutterEngine(name: "wakeCourier", project: nil, allowHeadlessExecution: true)
    await wait(until: end) { done in
      onBack = done
      engine.run(
        withEntrypoint: "wakeCourier", libraryURI: nil, initialRoute: nil, entrypointArgs: ["sync"])
      register(with: engine)
    }
    onBack = nil
    engine.destroyContext()
    isOnItsWay = false
  }

  /// It is done, or the app is there now and does all of that by itself.
  static func comeBack() { onBack?() }

  /// Not all of the plugins: some take what the system tells for their own, and the page of the app
  /// that comes later would hear nothing any more.
  private static func register(with engine: FlutterEngine) {
    let plugins: [any FlutterPlugin.Type] = [
      FLTFirebaseCorePlugin.self, FLTFirebaseAuthPlugin.self, FPPPackageInfoPlusPlugin.self,
      PathProviderPlugin.self,
    ]
    for plugin in plugins {
      if let registrar = engine.registrar(forPlugin: "\(plugin)") { plugin.register(with: registrar) }
    }
    DuitDevice.attach(to: engine.binaryMessenger)
    DuitWidgetBridge.attach(to: engine.binaryMessenger)
    DuitWake.listen(on: engine.binaryMessenger)
  }

  /// Whether somebody turned the alarms on for this very phone, as the app keeps it.
  private static var ringsHere: Bool {
    let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("dutySpace.gs")
    guard let data = try? Data(contentsOf: file),
      let kept = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return false }
    return (kept["local/alarms"] as? [String: Any])?["isOn"] as? Bool == true
  }

  private static func wait(until end: Date, for work: (@escaping () -> Void) -> Void) async {
    await withCheckedContinuation { continuation in
      var isDone = false
      let done = {
        if isDone { return }
        isDone = true
        continuation.resume()
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + max(0, end.timeIntervalSinceNow), execute: done)
      work(done)
    }
  }
}
