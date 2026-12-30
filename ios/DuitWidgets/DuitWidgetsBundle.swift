import SwiftUI
import WidgetKit

@main
struct DuitWidgetsBundle: WidgetBundle {
  var body: some Widget {
    DuitScheduleWidget()
    DuitNewJobsWidget()
    DuitDutyWidget()
    DuitTogetherWidget()
  }
}
