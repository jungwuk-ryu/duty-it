import AlarmKit
import AppIntents
import SwiftUI

/// Gives what is still to ring to the system, which rings on the minute whether the app runs or
/// not, and sees to the buttons of an alarm on the lock screen.
@available(iOS 26.0, *)
actor WakeClock {
  static let shared = WakeClock()

  private let shelf = WakeShelf.shared
  private var isFollowing = false
  private var isBehind = false

  /// The times the system has in its hands.
  var timesSet: [Int] {
    let there = Set(((try? AlarmManager.shared.alarms) ?? []).map(\.id))
    return shelf.book.rings(after: Date().millis).filter { there.contains($0.id) }.map(\.at)
  }

  /// Sets what is not set yet, and takes back what is not to ring any more. Another call while it is
  /// at it has it start over: the book may have changed in the meantime.
  func follow() async {
    isBehind = true
    if isFollowing { return }
    isFollowing = true
    defer { isFollowing = false }
    while isBehind {
      isBehind = false
      await setAll()
    }
  }

  private func setAll() async {
    let manager = AlarmManager.shared
    let book = shelf.book
    let rings = book.rings(after: Date().millis)
    let wanted = Set(rings.map(\.id))
    var there = Set<UUID>()
    for alarm in (try? manager.alarms) ?? [] {
      if wanted.contains(alarm.id) {
        there.insert(alarm.id)
      } else if alarm.state != .alerting {
        try? manager.cancel(id: alarm.id)
      } else if book.ring(alarm.id).map({ book.isAnswered($0.alarm) }) ?? true {
        // One that rings is for the person to stop, unless it was answered elsewhere.
        try? manager.stop(id: alarm.id)
      }
    }
    guard manager.authorizationState == .authorized else { return }
    for ring in rings where !there.contains(ring.id) {
      if isBehind { return }
      while true {
        do {
          _ = try await manager.schedule(id: ring.id, configuration: configuration(of: ring))
          there.insert(ring.id)
        } catch AlarmManager.AlarmError.maximumLimitReached {
          // What comes first goes first: the furthest off makes room, and has its turn when the app
          // is opened again.
          guard let last = rings.last(where: { there.contains($0.id) }), last.at > ring.at,
            (try? manager.cancel(id: last.id)) != nil
          else { return }
          there.remove(last.id)
          continue
        } catch {
          // The others may well go in.
        }
        break
      }
    }
  }

  private func configuration(
    of ring: WakeRing
  ) -> AlarmManager.AlarmConfiguration<WakeMetadata> {
    let id = ring.id.uuidString
    let second: (button: AlarmButton, intent: any LiveActivityIntent)?
    if let task = ring.alarm.task {
      // With a task the way to turn it off leads through the app.
      second = (button(task, "arrow.up.forward.app.fill"), WakeOpenIntent(ring: id))
    } else {
      second = ring.snooze.map { (button($0, "zzz"), WakeSnoozeIntent(ring: id)) }
    }
    let title = LocalizedStringResource(
      stringLiteral: [ring.alarm.title, ring.alarm.text].filter { !$0.isEmpty }
        .joined(separator: " · "))
    let alert =
      if #available(iOS 26.1, *) {
        AlarmPresentation.Alert(
          title: title, secondaryButton: second?.button,
          secondaryButtonBehavior: second.map { _ in .custom })
      } else {
        AlarmPresentation.Alert(
          title: title, stopButton: button("멈춤", "stop.fill"), secondaryButton: second?.button,
          secondaryButtonBehavior: second.map { _ in .custom })
      }
    return .alarm(
      schedule: .fixed(Date(timeIntervalSince1970: Double(ring.at) / 1000)),
      attributes: AlarmAttributes(
        presentation: AlarmPresentation(alert: alert), metadata: WakeMetadata(),
        tintColor: Color(red: 0xC6 / 255, green: 0x3C / 255, blue: 0x33 / 255)),
      stopIntent: WakeStopIntent(ring: id), secondaryIntent: second?.intent)
  }

  private func button(_ label: String, _ icon: String) -> AlarmButton {
    AlarmButton(
      text: LocalizedStringResource(stringLiteral: label), textColor: .white, systemImageName: icon)
  }

  // MARK: What the person does

  /// The system stopped the sound. That is all it takes, unless there is something to do first: then
  /// it rings again in a while.
  func stopped(_ id: UUID) async {
    guard let ring = shelf.book.ring(id) else { return }
    if ring.alarm.task == nil {
      await off(ring.alarm)
    } else {
      shelf.change { $0.rang(ring.alarm, at: ring.alarm.rings[0]) }
    }
    await DuitWake.changed()
  }

  /// Stops this one ring. The next comes by itself.
  func snooze(_ id: UUID) async {
    if let ring = shelf.book.ring(id) {
      shelf.change { $0.rang(ring.alarm, at: ring.alarm.rings[0]) }
    }
    try? AlarmManager.shared.stop(id: id)
    await DuitWake.changed()
  }

  /// They are up: nothing of this alarm rings any more. The question is there to ask once more in a
  /// while. Nobody tells the account what `isKnown` to it.
  func off(_ alarm: WakeAlarm, question: WakeAlarm? = nil, isKnown: Bool = false) async {
    let now = Date().millis
    let book = shelf.change { book in
      book.rang(alarm, at: alarm.rings[0])
      book.off(alarm, at: now, isKnown: isKnown)
      if let question { book.add(question, at: now) }
    }
    await follow()
    guard book.reports, let record = book.records.last(where: { $0.key == alarm.key }) else { return }
    await tell(record)
  }

  /// Has the alarm of a push ring once more, unless they are up.
  func ring(_ nudge: WakeNudge) async {
    let book = shelf.book
    guard let alarm = nudge.alarm(in: book) else { return }
    guard !book.isAnswered(alarm) else {
      // That has not got through to whoever asks.
      if book.reports, let record = book.records.last(where: { $0.key == alarm.key }) {
        await tell(record)
      }
      return
    }
    // The system takes none for a time that is past by the time it gets it.
    let soon = Date().millis + 3_000
    shelf.change { $0.again(alarm, nudge.words, at: soon) }
    await follow()
    await DuitWake.changed()
  }

  /// They got up on another of their devices, maybe for what rings here: once up is up everywhere.
  func hear() async {
    guard shelf.book.reports,
      let body = try? await DuitServer.shared.json("GET", "/v1/wake/alarms", access: .required)
    else { return }
    for alarm in shelf.book.turnedOff(by: WakeAnswer.all(in: body)) {
      await off(alarm, isKnown: true)
    }
    await DuitWake.changed()
  }

  /// The people who wait for it would otherwise call someone who is on the way to work. What does not
  /// get through, the app sends when it is opened.
  private func tell(_ record: WakeRecord) async {
    guard !record.isSent, let answer = record.answer,
      let body = try? JSONSerialization.data(withJSONObject: answer),
      (try? await DuitServer.shared.json("POST", "/v1/wake/awake", body: body, access: .required))
        != nil
    else { return }
    shelf.change { $0.sent(record.key, at: record.at) }
  }
}

@available(iOS 26.0, *)
struct WakeMetadata: AlarmMetadata {}

/// '멈춤', which the system puts on every alarm.
@available(iOS 26.0, *)
struct WakeStopIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "알람 멈추기"
  static let isDiscoverable = false

  @Parameter(title: "알람") var ring: String

  init() {}

  init(ring: String) { self.ring = ring }

  func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: ring) { await WakeClock.shared.stopped(id) }
    return .result()
  }
}

@available(iOS 26.0, *)
struct WakeSnoozeIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "알람 미루기"
  static let isDiscoverable = false

  @Parameter(title: "알람") var ring: String

  init() {}

  init(ring: String) { self.ring = ring }

  func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: ring) {
      await DuitWake.snooze(id)
      await WakeClock.shared.snooze(id)
    }
    return .result()
  }
}

/// Opens the page where the alarm is turned off.
@available(iOS 26.0, *)
struct WakeOpenIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "알람 끄러 가기"
  static let isDiscoverable = false
  static let openAppWhenRun = true

  @Parameter(title: "알람") var ring: String

  init() {}

  init(ring: String) { self.ring = ring }

  func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: ring) {
      await DuitWake.hush(id)
      await WakeClock.shared.snooze(id)
    }
    return .result()
  }
}
