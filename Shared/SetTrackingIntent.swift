import AppIntents

/// Starts, pauses or stops tracking from the widget or the Shortcuts app.
///
/// `LiveActivityIntent` makes iOS run this inside the app rather than the
/// widget, which is where location tracking has to happen.
struct SetTrackingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Set Mileage Tracking"

    @Parameter(title: "State") var state: TrackingState

    init() {}
    init(_ state: TrackingState) { self.state = state }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        Tracker.shared.set(state)
        #endif
        return .result()
    }
}
