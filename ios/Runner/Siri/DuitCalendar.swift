import EventKit
import UIKit

/// Saves events to the device calendar the way the app's event menu does,
/// so that the app's calendar recognizes them as its own.
@available(iOS 17.0, *)
enum DuitCalendar {
  enum Access {
    case granted
    /// Not asked yet, or only allowed to add: the app needs to read too.
    case askable
    case denied
  }

  static var access: Access {
    switch EKEventStore.authorizationStatus(for: .event) {
    case .fullAccess: return .granted
    case .notDetermined, .writeOnly: return .askable
    default: return .denied
    }
  }

  /// Shows the system question. It needs the app in the foreground.
  static func requestFullAccess() async throws -> Bool {
    try await EKEventStore().requestFullAccessToEvents()
  }

  struct Saved {
    let calendarTitle: String
    let alreadyAdded: Bool
  }

  static func add(_ event: DuitEvent) throws -> Saved {
    guard let start = event.startAt else { throw DuitSiriError.eventHasNoSchedule }
    // As the app's draft: an end not after the start makes it an hour long.
    let end = event.endAt.flatMap { $0 > start ? $0 : nil } ?? start.addingTimeInterval(60 * 60)
    let store = EKEventStore()
    if let existing = existingCopy(of: event, start: start, end: end, in: store) {
      return Saved(calendarTitle: existing.calendar?.title ?? "기기", alreadyAdded: true)
    }

    let item = EKEvent(eventStore: store)
    item.calendar = try calendar(in: store)
    item.title = event.title
    item.startDate = start
    item.endDate = end
    item.timeZone = DuitTime.seoul
    item.notes = notes(for: event)
    item.url = event.shareURL
    item.availability = .busy
    do {
      try store.save(item, span: .thisEvent, commit: true)
    } catch {
      throw DuitSiriError.calendarUnavailable
    }
    if let identifier = item.eventIdentifier {
      DuitCalendarRegistrations.add(eventID: event.id, calendarEventID: identifier)
    }
    return Saved(calendarTitle: item.calendar.title, alreadyAdded: false)
  }

  /// The app's own words, which also mark the copy as this event's.
  static func notes(for event: DuitEvent) -> String {
    let host = event.hostName.isEmpty ? "?" : event.hostName
    return "주최: \(host)\n행사 상세: \(event.shareURL.absoluteString)"
  }

  /// A copy saved before, by Siri or by the app, found by the event's link.
  private static func existingCopy(
    of event: DuitEvent, start: Date, end: Date, in store: EKEventStore
  ) -> EKEvent? {
    if let identifier = DuitCalendarRegistrations.calendarEventID(for: event.id),
      let saved = store.event(withIdentifier: identifier)
    {
      return saved
    }
    let marker = "/visitEvent/\(event.id)?"
    let day: TimeInterval = 24 * 60 * 60
    let window = store.predicateForEvents(
      withStart: start.addingTimeInterval(-day), end: end.addingTimeInterval(day), calendars: nil)
    return store.events(matching: window).first { item in
      item.notes?.contains(marker) == true || item.url?.absoluteString.contains(marker) == true
    }
  }

  /// The default calendar, as the app's picker offers first; else any that
  /// takes new events; else the app's own, as the app makes it.
  private static func calendar(in store: EKEventStore) throws -> EKCalendar {
    if let calendar = store.defaultCalendarForNewEvents, calendar.allowsContentModifications {
      return calendar
    }
    let writable = store.calendars(for: .event).filter(\.allowsContentModifications)
    if let calendar = writable.first(where: { $0.title == "듀잇" }) ?? writable.first {
      return calendar
    }
    guard
      let source = store.sources.first(where: { $0.sourceType == .local })
        ?? store.defaultCalendarForNewEvents?.source
    else { throw DuitSiriError.calendarUnavailable }
    let calendar = EKCalendar(for: .event, eventStore: store)
    calendar.title = "듀잇"
    calendar.cgColor = UIColor(red: 0xC6 / 255, green: 0x3C / 255, blue: 0x33 / 255, alpha: 1).cgColor
    calendar.source = source
    do {
      try store.saveCalendar(calendar, commit: true)
    } catch {
      throw DuitSiriError.calendarUnavailable
    }
    return calendar
  }
}

/// Events Siri saved, until the app takes them into its own list of saved
/// events (the `calendarServiceRegisteredEvents` box).
enum DuitCalendarRegistrations {
  private static let key = "duit.siri.calendarRegistrations"
  private static let lock = NSLock()

  static func add(eventID: Int, calendarEventID: String) {
    lock.lock()
    defer { lock.unlock() }
    var registrations = stored()
    registrations[String(eventID)] = calendarEventID
    UserDefaults.standard.set(registrations, forKey: key)
  }

  static func calendarEventID(for eventID: Int) -> String? {
    lock.lock()
    defer { lock.unlock() }
    return stored()[String(eventID)]
  }

  /// The registrations the app has not taken in yet, keyed by event ID.
  static func pending() -> [String: String] {
    lock.lock()
    defer { lock.unlock() }
    return stored()
  }

  /// The app has taken these in. One saved again since stays.
  static func forget(_ handed: [String: String]) {
    lock.lock()
    defer { lock.unlock() }
    var registrations = stored()
    for (eventID, calendarEventID) in handed where registrations[eventID] == calendarEventID {
      registrations[eventID] = nil
    }
    if registrations.isEmpty {
      UserDefaults.standard.removeObject(forKey: key)
    } else {
      UserDefaults.standard.set(registrations, forKey: key)
    }
  }

  private static func stored() -> [String: String] {
    UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
  }
}
