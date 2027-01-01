import EventKit
import Flutter
import UIKit

/// Makes the calendar that duties go into, and has the phone remind of appointments, over
/// `com.dutyit.app/calendars`.
enum DuitCalendars {
  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/calendars", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        let arguments = call.arguments as? [String: Any]
        do {
          if call.method == "create", let name = arguments?["name"] as? String {
            result(try create(name))
          } else if call.method == "remind", let event = arguments?["event"] as? String,
            let minutes = arguments?["minutes"] as? Int
          {
            result(try remind(of: event, before: minutes))
          } else {
            result(FlutterMethodNotImplemented)
          }
        } catch {
          result(FlutterError(code: "OPERATION_FAILED", message: "\(error)", details: nil))
        }
      }
  }

  /// Returns whether the event is there.
  private static func remind(of id: String, before minutes: Int) throws -> Bool {
    let store = EKEventStore()
    guard let event = store.event(withIdentifier: id) else { return false }
    event.addAlarm(EKAlarm(relativeOffset: TimeInterval(-minutes * 60)))
    try store.save(event, span: .thisEvent, commit: true)
    return true
  }

  private static let color = CGColor(srgbRed: 0xC6 / 255, green: 0x3C / 255, blue: 0x33 / 255, alpha: 1)

  /// Returns its identifier. Some accounts take no new calendars, so it tries the next one then.
  private static func create(_ name: String) throws -> String {
    var failure: Error = EKError(.noCalendar)
    for place in places() {
      // One that did not work out would be saved along with the next.
      let store = EKEventStore()
      guard let source = store.source(withIdentifier: place) else { continue }
      let calendar = EKCalendar(for: .event, eventStore: store)
      calendar.title = name
      calendar.cgColor = color
      calendar.source = source
      do {
        try store.saveCalendar(calendar, commit: true)
        return calendar.calendarIdentifier
      } catch {
        failure = error
      }
    }
    throw failure
  }

  /// Where it can go, the best place first. With iCloud's calendars on, the Calendar app hides those
  /// that are only on the phone. An account from work is no place for one's roster.
  private static func places() -> [String] {
    let sources = EKEventStore().sources
    let accounts = sources.filter { $0.sourceType == .calDAV }
    let iCloud = accounts.filter { $0.title == "iCloud" }
    let phone = sources.filter { $0.sourceType == .local }
    return (iCloud + phone + accounts.filter { $0.title != "iCloud" }).map(\.sourceIdentifier)
  }
}
