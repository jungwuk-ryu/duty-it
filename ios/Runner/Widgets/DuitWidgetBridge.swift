import Flutter
import Foundation
import WidgetKit

/// Takes what the Flutter app leaves for its home-screen widgets over
/// `com.dutyit.app/widgets`.
enum DuitWidgetBridge {
  private nonisolated(unsafe) static var channel: FlutterMethodChannel?

  static func attach(to messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.dutyit.app/widgets", binaryMessenger: messenger)
    channel.setMethodCallHandler(handle)
    self.channel = channel
  }

  private static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "save":
      guard let text = arguments["text"] as? String,
        let file = (arguments["file"] as? String).flatMap(DuitWidgetStore.File.init(rawValue:)),
        [.schedule, .settings, .duty, .underDuty, .paper, .together, .dDay].contains(file)
      else { return result(FlutterMethodNotImplemented) }
      save(Data(text.utf8), file, result: result)
    case "jobsSeen":
      guard let at = DuitTime.parse(arguments["at"]) else { return result(nil) }
      let facilities = (arguments["facilities"] as? String ?? "").split(separator: ",")
        .compactMap { DuitFacility(rawValue: String($0)) }
      let seen = DuitJobsSeen(
        regions: DuitRegions.parse(arguments["regions"] as? String ?? ""),
        facilities: Set(facilities), at: at)
      do {
        try DuitWidgetStore.shared.noteSeen(seen)
        reload(DuitWidgetKind.newJobs)
        result(nil)
      } catch {
        result(failure(error))
      }
    case "installed":
      installed(result)
    case "canPin":
      result(false)  // iOS lets only people add widgets.
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func save(
    _ data: Data, _ file: DuitWidgetStore.File, result: @escaping FlutterResult
  ) {
    do {
      try DuitWidgetStore.shared.write(data, file)
      switch file {
      case .duty:
        reload(DuitWidgetKind.duty)
        reload(DuitWidgetKind.dutyWeek)
      case .underDuty, .paper: reload(DuitWidgetKind.duty)
      case .together: reload(DuitWidgetKind.together)
      case .dDay: reload(DuitWidgetKind.dDay)
      case .settings:
        reload(DuitWidgetKind.schedule)
        reload(DuitWidgetKind.newJobs)
        reload(DuitWidgetKind.duty)
        reload(DuitWidgetKind.together)
        reload(DuitWidgetKind.dDay)
      default: reload(DuitWidgetKind.schedule)
      }
      result(nil)
    } catch {
      result(failure(error))
    }
  }

  private static func failure(_ error: Error) -> FlutterError {
    FlutterError(code: "storage", message: error.localizedDescription, details: nil)
  }

  private static func reload(_ kind: String) {
    guard #available(iOS 17.0, *) else { return }
    WidgetCenter.shared.reloadTimelines(ofKind: kind)
  }

  /// The widgets in use; nothing at all where the system is too old for them.
  private static func installed(_ result: @escaping FlutterResult) {
    guard #available(iOS 17.0, *) else { return result(nil) }
    WidgetCenter.shared.getCurrentConfigurations { found in
      let widgets = (try? found.get())?.compactMap { info -> [String: String]? in
        let kind: String
        switch info.kind {
        case DuitWidgetKind.schedule: kind = "schedule"
        case DuitWidgetKind.newJobs: kind = "new_jobs"
        case DuitWidgetKind.duty: kind = "duty"
        // For the app it is one more size of the roster.
        case DuitWidgetKind.dutyWeek: return ["kind": "duty", "size": "week"]
        case DuitWidgetKind.together: kind = "together"
        case DuitWidgetKind.dDay: kind = "d_day"
        default: return nil
        }
        switch info.family {
        case .systemSmall: return ["kind": kind, "size": "small"]
        case .systemMedium: return ["kind": kind, "size": "medium"]
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
          return ["kind": kind, "size": "lock"]
        default: return ["kind": kind, "size": "large"]
        }
      }
      DispatchQueue.main.async { result(widgets) }
    }
  }
}
