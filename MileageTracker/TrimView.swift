import SwiftData
import SwiftUI

struct TrimSection: View {
    let day: Date
    let waypoints: [Waypoint]
    @State private var isTrimming = false

    var body: some View {
        // While tracking, the route's end is still moving.
        let isRecording = Tracker.shared.state == .on && Calendar.current.isDateInToday(day)
        Section {
            Button("Trim Route", systemImage: "scissors") { isTrimming = true }
                .disabled(isRecording)
                .sheet(isPresented: $isTrimming) { TrimView(waypoints: waypoints) }
        } footer: {
            if isRecording { Text("To trim today’s route, pause or turn off tracking.") }
        }
    }
}

private struct TrimView: View {
    // Kept as state, so waypoints saved while this is open are left alone.
    @State private var trim: RouteTrim
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    init(waypoints: [Waypoint]) {
        _trim = State(initialValue: RouteTrim(waypoints: waypoints))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    RouteMap(legs: trim.countedLegs, first: trim.kept.first, last: trim.kept.last)
                        .frame(height: 260)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    picker("Start", selection: $trim.start, choices: trim.choices.filter { $0.date < trim.end })
                    picker("End", selection: $trim.end, choices: trim.choices.filter { $0.date > trim.start })
                    LabeledContent("Distance") {
                        Text(DayLog.distance(trim.meters)).monospacedDigit()
                    }
                } footer: {
                    Text("Anything before the start or after the end is left out of your mileage and exports. You can restore it later.")
                }
                if trim.canRestore {
                    Section {
                        Button("Restore Full Route") { trim.restore() }
                    }
                }
            }
            .navigationTitle("Trim Route")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                }
            }
        }
    }

    private func picker(_ title: LocalizedStringKey, selection: Binding<Date>, choices: [Waypoint]) -> some View {
        Picker(title, selection: selection) {
            ForEach(choices) { waypoint in
                let time = Text(waypoint.date, format: .dateTime.hour().minute())
                Group {
                    if let address = waypoint.address { Text("\(time)\n\(address)") } else { time }
                }
                .tag(waypoint.date)
            }
        }
        .pickerStyle(.navigationLink)
    }

    private func save() {
        let last = trim.waypoints.last?.date ?? .distantFuture
        var query = FetchDescriptor<Waypoint>(predicate: #Predicate { $0.date > last }, sortBy: [SortDescriptor(\.date)])
        query.fetchLimit = 1
        trim.apply(next: try? context.fetch(query).first)
        try? context.save()
        Tracker.shared.updateWidget()
        dismiss()
    }
}
