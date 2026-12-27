import SwiftData
import SwiftUI

struct HistoryView: View {
    @Query(HistoryView.allWaypoints) private var waypoints: [Waypoint]

    /// Leaves out the route shapes, which would be a lot to load for every day.
    static var allWaypoints: FetchDescriptor<Waypoint> {
        var descriptor = FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.propertiesToFetch = [\.date, \.meters, \.isTrimmed, \.isLegTrimmed]
        return descriptor
    }

    var body: some View {
        let calendar = Calendar.current
        let days = waypoints.metersByDay
        let months = Dictionary(grouping: days.keys) { calendar.dateInterval(of: .month, for: $0)!.start }

        NavigationStack {
            List {
                ForEach(months.keys.sorted(by: >), id: \.self) { month in
                    Section {
                        NavigationLink(value: Period.month(month)) {
                            LabeledContent {
                                Text(DayLog.distance(months[month]!.reduce(0) { $0 + days[$1]! })).monospacedDigit()
                            } label: {
                                Text("Month Summary")
                            }
                        }
                        ForEach(months[month]!.sorted(by: >), id: \.self) { day in
                            DayLink(day: day, meters: days[day]!)
                        }
                    } header: {
                        Text(month, format: .dateTime.month(.wide).year())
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
            .navigationDestination(for: Period.self) { period in
                MonthView(month: period.interval.start)
            }
            .navigationDestination(for: Date.self) { day in
                List { DaySections(day: day, showsMap: true) }
                    .navigationTitle(Text(day, format: .dateTime.month().day().year()))
            }
        }
    }
}
