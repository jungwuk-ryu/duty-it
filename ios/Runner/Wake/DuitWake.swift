import AVFoundation
import AlarmKit
import Flutter
import UIKit

/// Lets the Flutter side hand in its alarms, see to it that they can ring, and answer the one that
/// does, over `com.dutyit.app/wake`. Before iOS 26 no app may ring like the phone's own clock.
@MainActor
enum DuitWake {
  private static var channel: FlutterMethodChannel?
  /// Whether the app is in memory, seen or not.
  static var isAppThere: Bool { channel != nil }
  /// Whether it has got as far as to do what it is asked for.
  private(set) static var isAppReady = false
  private static var tone: AVAudioPlayer?
  /// The ring whose sound was given up for doing what turns it off.
  private static var hushed: UUID?
  /// The one after which somebody asked for some minutes more.
  private static var snoozed: UUID?

  static func attach(to registrar: FlutterBaseRegistrar) {
    DuitWakeCourier.comeBack()
    registrar.register(
      DuitCameraFactory { WakeSenses.shared.session }, withId: "com.dutyit.app/wake_camera")
    let channel = listen(on: registrar.messenger()) {
      isAppReady = true
      DuitWakeCourier.comeBack()
    }
    self.channel = channel
    WakeSenses.shared.tell = { kind, value in
      channel.invokeMethod("sense", arguments: ["kind": kind, "value": value])
    }
    if #available(iOS 26.0, *) {
      Task {
        for await alarms in AlarmManager.shared.alarmUpdates {
          for alarm in alarms where alarm.state == .alerting {
            guard let ring = WakeShelf.shared.book.ring(alarm.id) else { continue }
            WakeShelf.shared.change { $0.rang(ring.alarm, at: ring.alarm.rings[0]) }
          }
          changed()
        }
      }
    }
  }

  @discardableResult
  static func listen(
    on messenger: FlutterBinaryMessenger, onReady: (() -> Void)? = nil
  ) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: "com.dutyit.app/wake", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      if call.method == "ready" {
        onReady?()
        return result(nil)
      }
      Task { @MainActor in result(await answer(call)) }
    }
    return channel
  }

  private static func answer(_ call: FlutterMethodCall) async -> Any? {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "state": return await state()
    case "records": return text(WakeShelf.shared.book.records)
    case "ringing": return ringing()
    case "sent":
      if let key = arguments?["key"] as? String, let at = arguments?["at"] as? Int {
        WakeShelf.shared.change { $0.sent(key, at: at) }
      }
      return nil
    case "sense":
      return await WakeSenses.shared.start(
        arguments?["kind"] as? String, known: arguments?["known"] as? String)
    case "settings":
      guard let page = URL(string: UIApplication.openSettingsURLString) else { return false }
      return await UIApplication.shared.open(page)
    case "done":
      DuitWakeCourier.comeBack()
      return nil
    default:
      guard #available(iOS 26.0, *) else { return FlutterMethodNotImplemented }
      return await ring(call, arguments)
    }
  }

  @available(iOS 26.0, *)
  private static func ring(_ call: FlutterMethodCall, _ arguments: [String: Any]?) async -> Any? {
    let shelf = WakeShelf.shared
    switch call.method {
    case "ask":
      return (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    case "set":
      let alarms: [WakeAlarm] = read(arguments?["alarms"]) ?? []
      shelf.change { $0.handIn(alarms, reports: arguments?["reports"] as? Bool ?? false) }
      await WakeClock.shared.follow()
      return await WakeClock.shared.timesSet
    case "add":
      if let extra: WakeAlarm = read(call.arguments) {
        shelf.change { $0.add(extra, at: Date().millis) }
        await WakeClock.shared.follow()
      }
      return nil
    case "again":
      // They came by the words of whoever wakes them, so that the page is enough: with the chime of
      // our own, and without the system's alarm on top of it.
      let now = Date().millis
      guard let alarm: WakeAlarm = read(arguments?["alarm"]), let words = arguments?["words"] as? String,
        !shelf.book.isAnswered(alarm)
      else { return nil }
      let book = shelf.change {
        $0.again($0.alarm(alarm.key).flatMap { $0.isSame(as: alarm) ? $0 : nil } ?? alarm, words, at: now)
      }
      if let ring = book.ringing(at: now), ring.alarm.key == alarm.key { hush(ring.id) }
      await WakeClock.shared.follow()
      changed()
      return nil
    case "hush":
      if let ring = shelf.book.ringing(at: Date().millis) {
        hush(ring.id)
        await WakeClock.shared.snooze(ring.id)
      }
      return nil
    case "snooze":
      if let ring = shelf.book.ringing(at: Date().millis) {
        snooze(ring.id)
        await WakeClock.shared.snooze(ring.id)
      }
      return nil
    case "off":
      quiet()
      if let key = arguments?["key"] as? String, let alarm = shelf.book.alarm(key) {
        guard arguments?["isHeard"] as? Bool != false else {
          shelf.change { $0.forget(key) }
          await WakeClock.shared.follow()
          return nil
        }
        let question: WakeAlarm? = read(arguments?["question"])
        let isKnown = arguments?["isKnown"] as? Bool ?? false
        // Telling the account may take a while. The page goes on.
        Task { await WakeClock.shared.off(alarm, question: question, isKnown: isKnown) }
      }
      return nil
    default:
      return FlutterMethodNotImplemented
    }
  }

  // MARK: State

  /// All the phone tells about whether an alarm can be heard.
  private static func state() async -> [String: Any?] {
    UIDevice.current.isBatteryMonitoringEnabled = true
    let charge = UIDevice.current.batteryLevel
    var state: [String: Any?] = [
      "canRing": false,
      "isTablet": UIDevice.current.userInterfaceIdiom == .pad,
      "battery": charge < 0 ? nil : Int((charge * 100).rounded()),
      "isCharging": [.charging, .full].contains(UIDevice.current.batteryState),
      "senses": WakeSenses.shared.kinds,
      "asksForCamera": AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined,
      "set": [Int](),
    ]
    if #available(iOS 26.0, *) {
      state["canRing"] = true
      state["isAllowed"] =
        switch AlarmManager.shared.authorizationState {
        case .authorized: true
        case .denied: false
        default: nil
        }
      state["set"] = await WakeClock.shared.timesSet
    }
    return state
  }

  private static func ringing() -> String? {
    guard #available(iOS 26.0, *), let ring = WakeShelf.shared.book.ringing(at: Date().millis) else {
      quiet()
      return nil
    }
    let isSounding = ((try? AlarmManager.shared.alarms) ?? []).contains {
      $0.id == ring.id && $0.state == .alerting
    }
    let phase =
      isSounding
      ? "SOUNDING" : hushed == ring.id ? "HUSHED" : snoozed == ring.id ? "SNOOZED" : "WAITING"
    return text(Ringing(alarm: ring.alarm, index: ring.index, phase: phase))
  }

  private struct Ringing: Encodable {
    let alarm: WakeAlarm
    let index: Int
    let phase: String
  }

  /// What a push has the phone do while the app is not open. Nil where that is nothing.
  static func work(for push: [AnyHashable: Any]) -> (() async -> Void)? {
    guard #available(iOS 26.0, *) else { return nil }
    if let nudge = WakeNudge(push) { return { await WakeClock.shared.ring(nudge) } }
    return switch push["type"] as? String {
    case "awake": { await WakeClock.shared.hear() }
    case "sync": { await DuitWakeCourier.send() }
    default: nil
    }
  }

  /// Has the app look what the account knows.
  static func ask(_ what: String, onDone: @escaping () -> Void) {
    guard let channel else { return onDone() }
    channel.invokeMethod(what, arguments: nil) { _ in onDone() }
  }

  /// Has the app look again at what rings, where it is open.
  static func changed() { channel?.invokeMethod("changed", arguments: nil) }

  // MARK: Sound

  /// The system's alarm cannot be turned down, only off. A chime of our own, hardly to be heard, goes
  /// on so that nobody falls asleep over what there is to do. The display stays on with it: nobody
  /// touches it on a walk through the room, and a locked phone counts no steps.
  static func hush(_ ring: UUID) {
    hushed = ring
    UIApplication.shared.isIdleTimerDisabled = true
    guard tone == nil, let player = try? AVAudioPlayer(data: WakeChime.file) else { return }
    try? AVAudioSession.sharedInstance().setCategory(.playback, options: .duckOthers)
    try? AVAudioSession.sharedInstance().setActive(true)
    player.numberOfLoops = -1
    player.volume = 0.1
    player.play()
    tone = player
  }

  static func snooze(_ ring: UUID) {
    quiet()
    snoozed = ring
  }

  private static func quiet() {
    if hushed != nil { UIApplication.shared.isIdleTimerDisabled = false }
    hushed = nil
    guard let tone else { return }
    tone.stop()
    self.tone = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  // MARK: Words

  private static func read<Value: Decodable>(_ text: Any?) -> Value? {
    (text as? String).flatMap { try? JSONDecoder().decode(Value.self, from: Data($0.utf8)) }
  }

  private static func text(_ value: some Encodable) -> String? {
    (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
  }
}

/// Four soft notes that go up.
enum WakeChime {
  private static let rate = 22_050

  static let file: Data = {
    var sum = [Double](repeating: 0, count: Int(1.9 * Double(rate)))
    for (index, step) in [0.0, 7, 4, 12].enumerated() {
      let pitch = 523.25 * pow(2, step / 12)
      let from = Int((0.02 + Double(index) * 0.2) * Double(rate))
      for at in 0..<min(rate, sum.count - from) {
        let time = Double(at) / Double(rate)
        let swell = min(1, time / 0.015) * exp(-5 * time)
        // A triangle: rounder than a square, and still heard through a pillow.
        sum[from + at] += swell * 2 / .pi * asin(sin(2 * .pi * pitch * time))
      }
    }
    let loudest = sum.lazy.map(abs).max() ?? 1
    let samples = sum.map { Int16($0 / loudest * 0.95 * Double(Int16.max)) }
    var file = Data()
    func add<Number: FixedWidthInteger>(_ number: Number) {
      withUnsafeBytes(of: number.littleEndian) { file.append(contentsOf: $0) }
    }
    file.append(contentsOf: "RIFF".utf8)
    add(UInt32(36 + samples.count * 2))
    file.append(contentsOf: "WAVEfmt ".utf8)
    add(UInt32(16))
    add(UInt16(1))
    add(UInt16(1))
    add(UInt32(rate))
    add(UInt32(rate * 2))
    add(UInt16(2))
    add(UInt16(16))
    file.append(contentsOf: "data".utf8)
    add(UInt32(samples.count * 2))
    samples.forEach(add)
    return file
  }()
}
