import AppIntents
import FirebaseAuth
import Flutter
import UIKit

// MARK: - Launch

/// Siri's part of the app's launch.
enum DuitSiri {
  @MainActor
  static func start() {
    guard #available(iOS 17.0, *) else { return }
    DuitAccountWatcher.shared.start()
    if #available(iOS 18.0, *) {
      // Spotlight follows the bookmarks; a few times a day is enough.
      NotificationCenter.default.addObserver(
        forName: UIScene.didActivateNotification, object: nil, queue: .main
      ) { _ in
        Task { await DuitSpotlight.shared.refresh() }
      }
    }
  }
}

/// Follows the Firebase account the app signs in with, so that nothing read
/// for one account is shown for another.
@available(iOS 17.0, *)
@MainActor
final class DuitAccountWatcher {
  static let shared = DuitAccountWatcher()

  private var handle: AuthStateDidChangeListenerHandle?
  private var hasAccount = false
  private var uid: String?

  func start() {
    guard handle == nil, AppDelegate.prepareFirebase() else { return }
    // Firebase calls this on the main thread: once now, then on each change.
    handle = Auth.auth().addStateDidChangeListener { _, user in
      let uid = user?.uid
      MainActor.assumeIsolated {
        DuitAccountWatcher.shared.accountChanged(to: uid)
      }
    }
  }

  private func accountChanged(to newUID: String?) {
    if hasAccount, uid == newUID { return }
    let isLaunch = !hasAccount
    hasAccount = true
    uid = newUID
    guard !isLaunch else {
      // The account may have signed out while the app was not running.
      // Scene activation brings the bookmarks in afterwards.
      if #available(iOS 18.0, *) { Task { await DuitSpotlight.shared.dropOtherAccount() } }
      return
    }
    // From here on, what was loaded for the account before is not shown.
    DuitAccount.accountChanged()
    Task {
      await DuitServer.shared.signOut()
      await DuitEntityStore.shared.clear()
      // Siri suggests pages from what was opened: the other account's.
      let donations = IntentDonationManager.shared
      _ = try? await donations.deleteDonations(matching: .intentType(OpenEventIntent.self))
      _ = try? await donations.deleteDonations(matching: .intentType(OpenJobPostingIntent.self))
      if #available(iOS 18.0, *) { await DuitSpotlight.shared.accountChanged() }
    }
  }
}

// MARK: - Flutter

/// Talks with the Flutter app over `com.dutyit.app/siri`.
///
/// Siri can ask for a page before Flutter can show it, as on a cold start.
/// The latest such request waits until the Dart side says it listens; the
/// Dart side then waits for the main screen, as it does for app links.
@MainActor
final class DuitSiriBridge {
  static let shared = DuitSiriBridge()

  enum Destination {
    case event(Int)
    case jobPosting(Int)
    /// An `AppSection` raw value.
    case section(String)
    /// The chat.
    case assistant
    /// A `ContentKind` raw value, or nil for the tab that is open, and the
    /// words to search for.
    case search(String?, String)

    var call: (method: String, arguments: [String: Any]) {
      switch self {
      case .event(let id): return ("openEvent", ["id": id])
      case .jobPosting(let id): return ("openJobPosting", ["id": id])
      case .section(let section): return ("openSection", ["section": section])
      case .assistant: return ("openAssistant", [:])
      case .search(let target, let query):
        var arguments: [String: Any] = ["query": query]
        arguments["target"] = target
        return ("search", arguments)
      }
    }
  }

  private var channel: FlutterMethodChannel?
  private var engine: ObjectIdentifier?
  private var isListening = false
  private var pendingDestination: Destination?

  private weak var screen: UIViewController?
  private var screenActivity: NSUserActivity?
  private var screenItem: (kind: String, id: Int)?

  func attach(to controller: FlutterViewController) {
    let engine = ObjectIdentifier(controller.engine)
    if engine != self.engine {
      // A new Dart isolate has to say that it listens again.
      self.engine = engine
      isListening = false
    }
    screen = controller
    let channel = FlutterMethodChannel(
      name: "com.dutyit.app/siri", binaryMessenger: controller.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      MainActor.assumeIsolated {
        DuitSiriBridge.shared.handle(call, result: result)
      }
    }
    self.channel = channel
    // The button on the lock screen may have started the app.
    DuitAssistantDoor.answer { DuitSiriBridge.shared.open(.assistant) }
  }

  /// Shows a page in the app, now or once the app can show it.
  func open(_ destination: Destination) {
    guard let channel, isListening else {
      pendingDestination = destination
      return
    }
    let call = destination.call
    channel.invokeMethod(call.method, arguments: call.arguments)
  }

  /// Tells a running app about a change. An app that is not running yet
  /// loads it fresh when it starts.
  func notify(_ method: String, _ arguments: Any? = nil) {
    guard let channel, isListening else { return }
    channel.invokeMethod(method, arguments: arguments)
  }

  func calendarRegistrationsChanged() {
    notify("calendarRegistrationsChanged")
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "listen":
      isListening = true
      result(nil)
      if let destination = pendingDestination {
        pendingDestination = nil
        open(destination)
      }
    case "setScreen":
      showScreen(arguments)
      result(nil)
    case "clearScreen":
      clearScreen(kind: arguments["kind"] as? String, id: DuitJSON.int(arguments["id"]))
      result(nil)
    case "bookmarkChanged":
      if #available(iOS 17.0, *), let kind = arguments["kind"] as? String,
        let id = DuitJSON.int(arguments["id"]),
        let isBookmarked = DuitJSON.bool(arguments["isBookmarked"])
      {
        Task { await DuitSiriSync.appChangedBookmark(kind: kind, id: id, isBookmarked: isBookmarked) }
      }
      result(nil)
    case "calendarRegistrations":
      result(DuitCalendarRegistrations.pending())
    case "forgetCalendarRegistrations":
      let handed = arguments["registrations"] as? [String: String] ?? [:]
      DuitCalendarRegistrations.forget(handed)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: On-screen content

  /// The event or posting whose page is open, so that Siri knows what
  /// "this" is, Handoff can continue it, and Siri learns what is opened.
  private func showScreen(_ arguments: [String: Any]) {
    guard let kind = arguments["kind"] as? String, kind == "event" || kind == "job",
      let id = DuitJSON.int(arguments["id"])
    else { return }
    screenItem = (kind, id)
    let url = kind == "event" ? DuitEnvironment.eventShareURL(id) : DuitJSON.httpURL(arguments["url"])

    let activity = NSUserActivity(
      activityType: url == nil ? "com.dutyit.app.viewing" : NSUserActivityTypeBrowsingWeb)
    activity.title = DuitJSON.string(arguments["title"])
    activity.webpageURL = url
    activity.isEligibleForHandoff = url != nil
    activity.isEligibleForSearch = false
    activity.isEligibleForPublicIndexing = false
    activity.isEligibleForPrediction = false
    if #available(iOS 18.2, *) {
      activity.appEntityIdentifier = entityIdentifier(kind: kind, id: id)
    }
    screenActivity?.invalidate()
    screenActivity = activity
    screen?.userActivity = activity
    activity.becomeCurrent()
    if #available(iOS 18.4, *) {
      screen?.view.appEntityIdentifier = entityIdentifier(kind: kind, id: id)
    }
    if #available(iOS 17.0, *) {
      let record = arguments["record"]
      // The app sends a page again when it loads more or comes back on top.
      let opened = DuitJSON.bool(arguments["opened"]) ?? false
      Task { await DuitSiriSync.appShowed(kind: kind, id: id, record: record, opened: opened) }
    }
  }

  private func clearScreen(kind: String?, id: Int?) {
    // A page closing under a newer one leaves the newer one's content.
    guard let item = screenItem, item.kind == kind, item.id == id else { return }
    screenItem = nil
    screenActivity?.invalidate()
    screenActivity = nil
    screen?.userActivity = nil
    if #available(iOS 18.4, *) {
      screen?.view.appEntityIdentifier = nil
    }
  }

  @available(iOS 18.2, *)
  private func entityIdentifier(kind: String, id: Int) -> EntityIdentifier {
    kind == "event"
      ? EntityIdentifier(for: EventEntity.self, identifier: id)
      : EntityIdentifier(for: JobPostingEntity.self, identifier: id)
  }
}

// MARK: - Sync

/// Keeps Siri's copies, Spotlight and a running app in step with changes
/// made on either side.
@available(iOS 17.0, *)
enum DuitSiriSync {
  /// Siri changed a bookmark.
  static func eventBookmarkChanged(_ event: DuitEvent) async {
    await DuitEntityStore.shared.remember([event])
    if #available(iOS 18.0, *) { await DuitSpotlight.shared.eventChanged(event) }
    await DuitSiriBridge.shared.notify(
      "bookmarkChanged", ["kind": "event", "id": event.id, "isBookmarked": event.isBookmarked])
  }

  static func jobBookmarkChanged(_ posting: DuitJobPosting) async {
    await DuitEntityStore.shared.remember([posting])
    if #available(iOS 18.0, *) { await DuitSpotlight.shared.jobPostingChanged(posting) }
    await DuitSiriBridge.shared.notify(
      "bookmarkChanged", ["kind": "job", "id": posting.id, "isBookmarked": posting.isBookmarked])
  }

  /// The app changed a bookmark.
  static func appChangedBookmark(kind: String, id: Int, isBookmarked: Bool) async {
    let store = DuitEntityStore.shared
    switch kind {
    case "event":
      await store.setEventBookmark(id: id, isBookmarked: isBookmarked)
      if #available(iOS 18.0, *) {
        await DuitSpotlight.shared.eventBookmarkChanged(id: id, isBookmarked: isBookmarked)
      }
    case "job":
      await store.setJobBookmark(id: id, isBookmarked: isBookmarked)
      if #available(iOS 18.0, *) {
        await DuitSpotlight.shared.jobPostingBookmarkChanged(id: id, isBookmarked: isBookmarked)
      }
    default:
      break
    }
  }

  /// The app shows a page: Siri keeps its copy and, when the user just
  /// opened it, learns that, to suggest it again.
  static func appShowed(kind: String, id: Int, record: Any?, opened: Bool) async {
    let donations = IntentDonationManager.shared
    switch kind {
    case "event":
      guard let event = DuitEvent(json: record), event.id == id else { return }
      await DuitEntityStore.shared.remember([event])
      guard opened else { return }
      _ = try? await donations.donate(intent: OpenEventIntent(target: EventEntity(event)))
    case "job":
      guard let posting = DuitJobPosting(json: record), posting.id == id else { return }
      await DuitEntityStore.shared.remember([posting])
      guard opened else { return }
      _ = try? await donations.donate(intent: OpenJobPostingIntent(target: JobPostingEntity(posting)))
    default:
      break
    }
  }
}
