import SwiftData
import SwiftUI

struct ExportView: View {
    private enum Length { case day, month }

    @Query(HistoryView.allWaypoints) private var waypoints: [Waypoint]
    @State private var length = Length.day
    /// Nil until picked, so that they follow the current day and latest month.
    @State private var pickedDay: Date?
    @State private var pickedMonth: Date?

    var body: some View {
        let months = Set(waypoints.map { Period.month($0.date).interval.start }).sorted(by: >)
        let day = pickedDay ?? .now
        let month = months.first { $0 == pickedMonth } ?? months.first

        NavigationStack {
            List {
                Section {
                    Picker("Period", selection: $length) {
                        Text("Day").tag(Length.day)
                        Text("Month").tag(Length.month)
                    }
                    .pickerStyle(.segmented)

                    switch length {
                    case .day:
                        DatePicker("Day", selection: Binding(get: { day }, set: { pickedDay = $0 }),
                                   in: ...Date.now, displayedComponents: .date)
                            .datePickerStyle(.compact)
                    case .month:
                        if let month {
                            Picker("Month", selection: Binding(get: { month }, set: { pickedMonth = $0 })) {
                                ForEach(months, id: \.self) { month in
                                    Text(month, format: .dateTime.month(.wide).year()).tag(month)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }
                }
                ExportSections(period: length == .day ? .day(day) : .month(month ?? .now))
            }
            .navigationTitle("Export")
        }
    }
}

private struct ExportSections: View {
    private let period: Period
    @Query private var waypoints: [Waypoint]
    @Environment(\.modelContext) private var context

    init(period: Period) {
        self.period = period
        _waypoints = Query(Waypoint.during(period))
    }

    var body: some View {
        let stops = waypoints.stops

        Section {
            LabeledContent {
                Text(DayLog.distance(waypoints.reduce(0) { $0 + $1.countedMeters })).monospacedDigit()
            } label: {
                Label("Distance", systemImage: "car.fill")
            }
            .findsAddresses(for: stops)
        } footer: {
            if waypoints.isEmpty {
                Text("There are no drives to export for \(period.title).")
            }
        }

        if !waypoints.isEmpty {
            let source = ExportSource(period: period, container: context.container)
            Section {
                ShareLink(item: PDFExport(source: source), preview: SharePreview(period.fileName + ".pdf")) {
                    Label("PDF with Map", systemImage: "map")
                }
                ShareLink(item: CSVExport(source: source), preview: SharePreview(period.fileName + ".csv")) {
                    Label("CSV Spreadsheet", systemImage: "tablecells")
                }
            } footer: {
                let routes = waypoints.count(where: { $0.leg == .pending && $0.countsLeg })
                let addresses = stops.count(where: { $0.address == nil })
                VStack(alignment: .leading) {
                    if routes > 0 {
                        Text("Finding road routes: \(routes) left. Distance is an estimate until then.")
                    }
                    if addresses > 0 {
                        Text("Finding addresses: \(addresses) left. Exports leave them blank until then.")
                    }
                }
            }
        }
    }
}
