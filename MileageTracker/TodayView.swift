import SwiftUI

struct TodayView: View {
    let tracker: Tracker
    @State private var today = Date.now
    @State private var showsLocationAlert = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(get: { tracker.state != .off }, set: { $0 ? turnOn() : tracker.set(.off) })) {
                        Label("Track Mileage", systemImage: "location.fill")
                    }
                    switch tracker.state {
                    case .off:
                        EmptyView()
                    case .on:
                        Button("Pause Tracking", systemImage: "pause.fill") { tracker.set(.paused) }
                    case .paused:
                        Button("Resume Tracking", systemImage: "play.fill", action: turnOn)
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
                        if tracker.isDenied {
                            Text("Mileage needs access to your location to record drives.")
                        } else {
                            Text("For reliable tracking, set Location to Always and turn on Precise Location.")
                        }
                    }
                }
                DaySections(day: today, liveMeters: tracker.liveMeters)
                Section {
                    RateLink()
                }
                Section {
                    Link(destination: URL(string: "mailto:ethan@ethan-it.com?subject=Mileage%20Help")!) {
                        Label("Contact Support", systemImage: "envelope")
                    }
                    ShareFileButton(title: "Share Diagnostic Log", systemImage: "doc.text") {
                        try DiagnosticLog.export()
                    }
                    Link(destination: URL(string: "https://ethanbischof.github.io/MileageTracker/privacy.html")!) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                } footer: {
                    Text("The diagnostic log has times, distances and errors, but no locations or addresses.")
                }
            }
            .navigationTitle("Today")
            .alert("Location Access Is Off", isPresented: $showsLocationAlert) {
                Button("Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("To track mileage, allow Mileage to use your location in Settings.")
            }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { today = .now }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            today = .now
        }
    }

    private func turnOn() {
        tracker.set(.on)
        showsLocationAlert = tracker.isDenied
    }

    private var needsPermission: Bool {
        tracker.authorization != .notDetermined
            && !(tracker.authorization == .authorizedAlways && tracker.isPrecise)
    }
}
