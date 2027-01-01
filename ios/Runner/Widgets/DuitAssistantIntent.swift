import AppIntents

/// Opens the chat with the assistant, from the button on the lock screen.
///
/// The widget extension has it for the button, and the app runs it.
@available(iOS 17.0, *)
struct OpenAssistantIntent: AppIntent {
  static let title: LocalizedStringResource = "AI 콩이 열기"
  static let description: IntentDescription? = IntentDescription("콩이와의 대화를 엽니다.")
  static let openAppWhenRun = true

  @MainActor
  func perform() async throws -> some IntentResult {
    DuitAssistantDoor.knock()
    return .result()
  }
}

/// Between the button and the app, which alone can open the chat.
@MainActor
enum DuitAssistantDoor {
  private static var isKnocked = false
  private static var open: (() -> Void)?

  static func knock() {
    if let open { open() } else { isKnocked = true }
  }

  /// The app says how it opens the chat, perhaps after it was asked to.
  static func answer(with open: @escaping () -> Void) {
    self.open = open
    guard isKnocked else { return }
    isKnocked = false
    open()
  }
}
