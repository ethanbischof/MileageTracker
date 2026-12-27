import SwiftData
import SwiftUI

struct ContentView: View {
    let tracker: Tracker
    @State private var day = Date.now
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 32) {
            DatePicker("Day", selection: $day, in: ...Date.now, displayedComponents: .date)
            Spacer()
            DaySummary(day: day)
            Spacer()

            Button(action: tracker.toggle) {
                Label(tracker.isOn ? "Turn Off" : "Turn On", systemImage: "power")
                    .font(.title.bold())
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
            .buttonStyle(.borderedProminent)
            .tint(tracker.isOn ? .red : .green)

            permissionNote
        }
        .padding()
        .onChange(of: scenePhase) { oldPhase, _ in
            // Come back to today when the app is reopened.
            if oldPhase == .background { day = .now }
        }
    }

    @ViewBuilder private var permissionNote: some View {
        switch tracker.authorization {
        case .notDetermined:
            EmptyView()
        case .authorizedAlways where tracker.isPrecise:
            EmptyView()
        default:
            VStack {
                Text("For reliable all-day tracking, set Location to Always and turn on Precise Location.")
                    .multilineTextAlignment(.center)
                Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
            }
            .font(.footnote)
        }
    }
}

private struct DaySummary: View {
    private let day: Date
    @Query private var stops: [Stop]
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    init(day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        self.day = start
        _stops = Query(filter: #Predicate<Stop> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    var body: some View {
        let log = DayLog(day: day, entries: stops.map(\.entry))
        let pending = stops.count(where: { $0.leg == .pending })

        VStack(spacing: 24) {
            VStack {
                Text(log.miles, format: .number.precision(.fractionLength(1)))
                    .font(.system(size: 80, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text("miles").foregroundStyle(.secondary)
            }
            Text(pending == 0 ? " " : "Finding road routes: \(pending) left")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack {
                ShareLink("CSV", item: CSVExport(log: log), preview: SharePreview(log.fileName + ".csv"))
                ShareLink("PDF", item: PDFExport(log: log), preview: SharePreview(log.fileName + ".pdf"))
            }
            .buttonStyle(.bordered)
            .disabled(stops.isEmpty)
        }
        .task(id: scenePhase) {
            // Keep going while the app is open; Apple limits how fast routes can be requested.
            while scenePhase == .active, !Task.isCancelled {
                await Router.fillRoutes(in: context)
                try? await Task.sleep(for: .seconds(30))
            }
        }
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
