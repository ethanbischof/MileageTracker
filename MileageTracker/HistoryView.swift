import SwiftData
import SwiftUI

struct HistoryView: View {
    @Query(HistoryView.allWaypoints) private var waypoints: [Waypoint]

    /// Leaves out the route shapes, which would be a lot to load for every day.
    private static var allWaypoints: FetchDescriptor<Waypoint> {
        var descriptor = FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.propertiesToFetch = [\.date, \.meters, \.isTrimmed, \.isLegTrimmed]
        return descriptor
    }

    var body: some View {
        let calendar = Calendar.current
        let days = Dictionary(grouping: waypoints) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0) { $0 + $1.countedMeters } }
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
                if waypoints.isEmpty {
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
