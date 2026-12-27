import SwiftUI

struct TodayView: View {
    let tracker: Tracker
    @State private var today = Date.now
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(get: { tracker.state != .off }, set: { tracker.set($0 ? .on : .off) })) {
                        Label("Track Mileage", systemImage: "location.fill")
                    }
                    switch tracker.state {
                    case .off:
                        EmptyView()
                    case .on:
                        Button("Pause Tracking", systemImage: "pause.fill") { tracker.set(.paused) }
                    case .paused:
                        Button("Resume Tracking", systemImage: "play.fill") { tracker.set(.on) }
                    }
                } footer: {
                    switch tracker.state {
                    case .off:
                        Text("Turn on when you start driving. Tracking continues in the background.")
                    case .on:
                        Text("On since \(tracker.startedAt, format: .dateTime.hour().minute()).")
                    case .paused:
                        Text("Paused. Miles aren’t being counted.")
                    }
                }
                if needsPermission {
                    Section {
                        Link(destination: URL(string: UIApplication.openSettingsURLString)!) {
                            Label("Open Location Settings", systemImage: "gear")
                        }
                    } footer: {
                        Text("For reliable tracking, set Location to Always and turn on Precise Location.")
                    }
                }
                DaySections(day: today)
                Section {
                    Link(destination: URL(string: "mailto:ethan@ethan-it.com?subject=Mileage%20Help")!) {
                        Label("Contact Support", systemImage: "envelope")
                    }
                }
            }
            .navigationTitle("Today")
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { today = .now }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            today = .now
        }
    }

    private var needsPermission: Bool {
        tracker.authorization != .notDetermined
            && !(tracker.authorization == .authorizedAlways && tracker.isPrecise)
    }
}
