import SwiftData
import SwiftUI

struct ContentView: View {
    let tracker: Tracker
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            TodayView(tracker: tracker)
                .tabItem { Label("Today", systemImage: "car.fill") }
            HistoryView()
                .tabItem { Label("History", systemImage: "calendar") }
            ExportView()
                .tabItem { Label("Export", systemImage: "square.and.arrow.up") }
        }
        .task(id: scenePhase) {
            if scenePhase == .active { tracker.appDidOpen() }
            // Keep going while the app is open; Apple limits how fast routes can be requested.
            while scenePhase == .active, !Task.isCancelled {
                tracker.fillRoutes()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}
