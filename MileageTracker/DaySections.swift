import SwiftData
import SwiftUI

struct DaySections: View {
    private let day: Date
    @Query private var waypoints: [Waypoint]
    @Environment(\.scenePhase) private var scenePhase

    init(day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        self.day = day
        _waypoints = Query(filter: #Predicate<Waypoint> { $0.date >= start && $0.date < end }, sort: \.date)
    }

    var body: some View {
        let log = DayLog(day: day, waypoints: waypoints)
        let pending = waypoints.count(where: { $0.leg == .pending && $0.countsLeg })

        Section {
            LabeledContent {
                Text(DayLog.distance(log.meters)).monospacedDigit()
            } label: {
                Label("Distance", systemImage: "car.fill")
            }
            .task(id: "\(scenePhase) \(log.stops.count) \(log.entries.count)") {
                while scenePhase == .active, !Task.isCancelled {
                    let next = waypoints.dropFirst().map(Optional.some) + [nil]
                    let stops = zip(waypoints, next).filter { !$0.isTrimmed && $0.isStop(before: $1) }.map(\.0)
                    await Router.fillAddresses(for: stops)
                    try? await Task.sleep(for: .seconds(30))
                }
            }
            if let first = log.entries.first, let last = log.entries.last {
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

        if !log.stops.isEmpty {
            Section("Stops") {
                ForEach(Array(log.stops.enumerated()), id: \.offset) { _, stop in
                    Label {
                        VStack(alignment: .leading) {
                            Text(stop.address.isEmpty ? "Finding Address…" : stop.address)
                            Text(stop.times).font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "mappin.and.ellipse")
                    }
                }
            }
        }

        if waypoints.count > 1 {
            TrimSection(day: day, waypoints: waypoints)
        }

        if !waypoints.isEmpty {
            Section("Export") {
                ShareLink(item: PDFExport(log: log), preview: SharePreview(log.fileName + ".pdf")) {
                    Label("PDF with Map", systemImage: "map")
                }
                ShareLink(item: CSVExport(log: log), preview: SharePreview(log.fileName + ".csv")) {
                    Label("CSV Spreadsheet", systemImage: "tablecells")
                }
            }
        }
    }
}
