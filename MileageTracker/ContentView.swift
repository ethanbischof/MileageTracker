import SwiftData
import SwiftUI

struct ContentView: View {
    let tracker: Tracker
    @State private var day = Date.now
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(get: { tracker.isOn }, set: tracker.setOn)) {
                        Label("Track Mileage", systemImage: "location.fill")
                    }
                } footer: {
                    if tracker.isOn {
                        Text("On since \(tracker.startedAt, format: .dateTime.hour().minute()).")
                    } else {
                        Text("Turn on when you start driving. Tracking continues in the background.")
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
                DaySections(day: $day)
            }
            .navigationTitle("Mileage")
        }
        .onChange(of: scenePhase) { oldPhase, _ in
            // Come back to today when the app is reopened.
            if oldPhase == .background { day = .now }
        }
    }

    private var needsPermission: Bool {
        tracker.authorization != .notDetermined
            && !(tracker.authorization == .authorizedAlways && tracker.isPrecise)
    }
}

private struct DaySections: View {
    @Binding private var day: Date
    @Query private var stops: [Stop]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    init(day: Binding<Date>) {
        let start = Calendar.current.startOfDay(for: day.wrappedValue)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        _day = day
        _stops = Query(filter: #Predicate<Stop> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    var body: some View {
        let log = DayLog(day: day, entries: stops.map(\.entry))
        let pending = stops.count(where: { $0.leg == .pending })

        Section {
            DatePicker(selection: $day, in: ...Date.now, displayedComponents: .date) {
                Label("Date", systemImage: "calendar")
            }
            LabeledContent {
                Text("\(log.miles, format: .number.precision(.fractionLength(1))) mi")
                    .monospacedDigit()
            } label: {
                Label("Distance", systemImage: "car.fill")
            }
            if let first = stops.first, let last = stops.last {
                LabeledContent {
                    Text("\(first.date, format: .dateTime.hour().minute()) – \(last.date, format: .dateTime.hour().minute())")
                } label: {
                    Label("Time", systemImage: "clock")
                }
            }
        } header: {
            Text("Summary")
        } footer: {
            if pending > 0 {
                Text("Finding road routes: \(pending) left. Distance is an estimate until then.")
            }
        }
        .task(id: scenePhase) {
            // Keep going while the app is open; Apple limits how fast routes can be requested.
            while scenePhase == .active, !Task.isCancelled {
                await Router.fillRoutes(in: context)
                Tracker.shared.updateWidget()
                try? await Task.sleep(for: .seconds(30))
            }
        }

        Section("Export") {
            ShareLink(item: PDFExport(log: log), preview: SharePreview(log.fileName + ".pdf")) {
                Label("PDF with Map", systemImage: "map")
            }
            ShareLink(item: CSVExport(log: log), preview: SharePreview(log.fileName + ".csv")) {
                Label("CSV Spreadsheet", systemImage: "tablecells")
            }
        }
        .disabled(stops.isEmpty)
    }
}

private extension Stop {
    var entry: DayLog.Entry {
        DayLog.Entry(
            date: date, latitude: latitude, longitude: longitude, meters: meters, method: legRaw,
            path: path.isEmpty ? [fromLatitude, fromLongitude, latitude, longitude] : path
        )
    }
}
