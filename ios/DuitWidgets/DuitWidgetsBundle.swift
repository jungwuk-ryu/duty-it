import SwiftUI
import WidgetKit

@main
struct DuitWidgetsBundle: WidgetBundle {
  var body: some Widget {
    // The order they are offered in.
    DuitDutyWidget()
    DuitDutyWeekWidget()
    DuitDDayWidget()
    DuitScheduleWidget()
    DuitNewJobsWidget()
    DuitTogetherWidget()
    if #available(iOS 18.0, *) { DuitAssistantControl() }
  }
}
