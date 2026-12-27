import SwiftData
import SwiftUI

@main
struct MileageTrackerApp: App {
    // Created at launch, not when the screen appears, so tracking also resumes
    // when iOS relaunches the app in the background.
    private let tracker = Tracker.shared

    var body: some Scene {
        WindowGroup {
            ContentView(tracker: tracker)
        }
        .modelContainer(tracker.container)
    }
}
