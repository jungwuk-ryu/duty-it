import AppIntents
import SwiftUI
import WidgetKit

/// A button for the foot of the lock screen, the Control Center or the Action
/// button. There is room for the symbol alone on the lock screen.
@available(iOS 18.0, *)
struct DuitAssistantControl: ControlWidget {
  var body: some ControlWidgetConfiguration {
    StaticControlConfiguration(kind: DuitWidgetKind.assistant) {
      ControlWidgetButton(action: OpenAssistantIntent()) {
        Label("AI 콩이", image: "AssistantFace")
      }
    }
    .displayName("AI 콩이")
    .description("눌러서 바로 물어봐요.")
  }
}
