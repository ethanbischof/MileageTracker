import SwiftData
import SwiftUI

struct ContentView: View {
    let tracker: Tracker
    @Environment(\.modelContext) private var context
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
            // Keep going while the app is open; Apple limits how fast routes can be requested.
            while scenePhase == .active, !Task.isCancelled {
                await Router.fillRoutes(in: context)
                tracker.updateWidget()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}
