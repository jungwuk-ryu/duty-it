import Flutter
import UIKit
import Firebase

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if Self.prepareFirebase() { DuitSiri.start() }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    // While the app is open, it hears of that by itself.
    guard application.applicationState == .background, let work = DuitWake.work(for: userInfo)
    else {
      return super.application(
        application, didReceiveRemoteNotification: userInfo,
        fetchCompletionHandler: completionHandler)
    }
    Task {
      await work()
      completionHandler(.newData)
    }
  }

  static func prepareFirebase() -> Bool {
    // An App Intent may already have started Firebase. Configuring twice
    // raises an NSException before Flutter can display its retry screen.
    if FirebaseApp.app() != nil { return true }
    // With no bundled plist, leave initialization to Flutter's explicit
    // options. The native account watcher needs a configured app.
    guard let options = FirebaseOptions.defaultOptions() else { return false }
    FirebaseApp.configure(options: options)
    return true
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    DuitWidgetBridge.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitDevice.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitPictures.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitFiles.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitCalendars.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitLock.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitSafe.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitContacts.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitPlus.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitTilt.attach(to: engineBridge.applicationRegistrar.messenger())
    DuitCodeReader.attach(to: engineBridge.applicationRegistrar)
    DuitWake.attach(to: engineBridge.applicationRegistrar)
  }
}

/// Exposes system layout geometry without replacing any Flutter UI.
@objc(DuitFlutterViewController)
class DuitFlutterViewController: FlutterViewController, FlutterStreamHandler {
  private var layoutChannel: FlutterEventChannel?
  private var layoutSink: FlutterEventSink?
  private var lastLayout: NSDictionary?
  private var layoutProbe: DuitLayoutProbe?
  private var pipChannel: FlutterMethodChannel?

  override func viewDidLoad() {
    super.viewDidLoad()
    layoutChannel = FlutterEventChannel(
      name: "com.dutyit.app/layout", binaryMessenger: binaryMessenger)
    layoutChannel?.setStreamHandler(self)
    pipChannel = FlutterMethodChannel(
      name: "com.dutyit.app/pip", binaryMessenger: binaryMessenger)
    pipChannel?.setMethodCallHandler { [weak self] call, result in
      guard call.method == "keepClear" else { return result(FlutterMethodNotImplemented) }
      let bar = call.arguments as? [String: Double]
      self?.keepClear(barHeight: CGFloat(bar?["height"] ?? 0))
      result(nil)
    }
    DuitSiriBridge.shared.attach(to: self)
    NotificationCenter.default.addObserver(
      self, selector: #selector(accessibilityAppearanceChanged),
      name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
    if #available(iOS 27.1, *) {
      let probe = DuitLayoutProbe()
      probe.isUserInteractionEnabled = false
      probe.translatesAutoresizingMaskIntoConstraints = false
      probe.onGeometryChange = { [weak self] in self?.sendLayout() }
      view.addSubview(probe)
      NSLayoutConstraint.activate([
        probe.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        probe.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        probe.topAnchor.constraint(equalTo: view.topAnchor),
        probe.bottomAnchor.constraint(equalTo: view.bottomAnchor)
      ])
      layoutProbe = probe
      registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) {
        (controller: DuitFlutterViewController, _: UITraitCollection) in
        controller.sendLayout()
      }
    }
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    sendLayout()
  }

  override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    sendLayout()
  }

  override func viewLayoutMarginsDidChange() {
    super.viewLayoutMarginsDidChange()
    sendLayout()
  }

  override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
    if #available(iOS 27.1, *), isDuo {
      return .allButUpsideDown
    }
    return super.supportedInterfaceOrientations
  }

  @available(iOS 27.1, *)
  private var isDuo: Bool {
    traitCollection.verticalBarEdge != .unspecified ||
      !view.reservedRegions(kind: .division, options: .includeInactive).isEmpty
  }

  /// Keeps videos that other apps play in picture in picture off the bar at the bottom. The system
  /// moves them clear of the safe area, which UIKit's own bars are part of and Flutter's are not.
  private func keepClear(barHeight: CGFloat) {
    additionalSafeAreaInsets.bottom = barHeight
  }

  private func sendLayout() {
    guard let sink = layoutSink, isViewLoaded else { return }
    var payload: [String: Any] = [
      "isDuo": false, "divisions": [],
      "reduceTransparency": UIAccessibility.isReduceTransparencyEnabled
    ]
    let margins = view.layoutMargins
    // Flutter lays its pages out by the safe area without its own bar in it.
    payload["layoutMargins"] = [
      "top": margins.top, "left": margins.left,
      "bottom": margins.bottom - additionalSafeAreaInsets.bottom, "right": margins.right
    ]
    payload["bottomInset"] = view.window?.safeAreaInsets.bottom
    if #available(iOS 27.1, *) {
      let geometryView = layoutProbe ?? view!
      payload["isDuo"] = traitCollection.verticalBarEdge != .unspecified ||
        !geometryView.reservedRegions(kind: .division, options: .includeInactive).isEmpty
      // Hardware edge stays fixed in right-to-left locales too.
      switch traitCollection.verticalBarEdge {
      case .leading: payload["verticalBarEdge"] = "left"
      case .trailing: payload["verticalBarEdge"] = "right"
      default: break
      }
      payload["divisions"] = geometryView.reservedRegions(kind: .division)
        .filter { $0.isActive }
        .map { region in
          ["x": region.frame.minX, "y": region.frame.minY,
           "width": region.frame.width, "height": region.frame.height]
        }
      var obstructions = geometryView.reservedRegions(kind: .occlusion)
        .filter { $0.isActive }.map { $0.frame }
      if let scene = view.window?.windowScene,
         let statusBar = scene.statusBarManager?.statusBarFrame,
         !statusBar.isEmpty {
        let statusFrame = geometryView.convert(statusBar, from: scene.coordinateSpace)
        obstructions.append(statusFrame)
      }
      payload["obstructions"] = obstructions.map { frame in
        ["x": frame.minX, "y": frame.minY,
         "width": frame.width, "height": frame.height]
      }
    }
    let snapshot = payload as NSDictionary
    guard snapshot != lastLayout else { return }
    lastLayout = snapshot
    sink(payload)
  }

  @objc private func accessibilityAppearanceChanged() { sendLayout() }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    layoutSink = events
    lastLayout = nil
    layoutProbe?.setNeedsUpdateConstraints()
    sendLayout()
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    layoutSink = nil
    lastLayout = nil
    return nil
  }
}

/// Querying in updateConstraints lets UIKit track fold-only geometry changes.
private class DuitLayoutProbe: UIView {
  var onGeometryChange: (() -> Void)?
  override func updateConstraints() {
    onGeometryChange?()
    super.updateConstraints()
  }
}
