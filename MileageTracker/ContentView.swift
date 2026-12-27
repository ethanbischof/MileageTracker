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

private struct TodayView: View {
    let tracker: Tracker
    @State private var today = Date.now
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
                DaySections(day: today)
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

private struct HistoryView: View {
    @Query(HistoryView.allStops) private var stops: [Stop]

    /// Leaves out the route shapes, which would be a lot to load for every day.
    private static var allStops: FetchDescriptor<Stop> {
        var descriptor = FetchDescriptor<Stop>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.propertiesToFetch = [\.date, \.meters]
        return descriptor
    }

    var body: some View {
        let calendar = Calendar.current
        let days = Dictionary(grouping: stops) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0) { $0 + $1.meters } }
        let months = Dictionary(grouping: days.keys) { calendar.dateInterval(of: .month, for: $0)!.start }

        NavigationStack {
            List {
                ForEach(months.keys.sorted(by: >), id: \.self) { month in
                    Section {
                        ForEach(months[month]!.sorted(by: >), id: \.self) { day in
                            NavigationLink(value: day) {
                                LabeledContent {
                                    Text(DayLog.distance(days[day]!)).monospacedDigit()
                                } label: {
                                    Text(day, format: .dateTime.weekday(.wide).month().day())
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(month, format: .dateTime.month(.wide).year())
                            Spacer()
                            Text(DayLog.distance(months[month]!.reduce(0) { $0 + days[$1]! }))
                        }
                    }
                }
            }
            .overlay {
                if stops.isEmpty {
                    ContentUnavailableView("No Drives", systemImage: "car",
                                           description: Text("Days you track will appear here."))
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: Date.self) { day in
                List { DaySections(day: day) }
                    .navigationTitle(Text(day, format: .dateTime.month().day().year()))
            }
        }
    }
}

private struct DaySections: View {
    private let day: Date
    @Query private var stops: [Stop]

    init(day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        self.day = day
        _stops = Query(filter: #Predicate<Stop> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    var body: some View {
        let log = DayLog(day: day, entries: stops.map(\.entry))
        let pending = stops.count(where: { $0.leg == .pending })

        Section {
            LabeledContent {
                Text(DayLog.distance(log.meters)).monospacedDigit()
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
