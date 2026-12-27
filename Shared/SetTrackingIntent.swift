import AppIntents

/// Starts or stops tracking from the widget or the Shortcuts app.
///
/// `LiveActivityIntent` makes iOS run this inside the app rather than the
/// widget, which is where location tracking has to happen.
struct SetTrackingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Set Mileage Tracking"

    @Parameter(title: "On") var on: Bool

    init() {}
    init(on: Bool) { self.on = on }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        Tracker.shared.setOn(on)
        #endif
        return .result()
    }
}
