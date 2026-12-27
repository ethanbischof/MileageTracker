import SwiftData
import SwiftUI

/// The day's drives between stops, each with its own cost.
struct TripsSection: View {
    let log: DayLog
    let waypoints: [Waypoint]
    @AppStorage(MileageRate.key) private var customCents: Double?

    var body: some View {
        let rate = MileageRate(customCents: customCents)
        let trips = log.trips
        if !trips.isEmpty {
            Section("Trips") {
                ForEach(trips) { trip in
                    NavigationLink {
                        TripView(trip: trip, legs: waypoints.filter { $0.countsLeg && trip.contains($0.date) })
                    } label: {
                        LabeledContent {
                            Text(MileageRate.text(dollars: rate.cost(of: trip))).monospacedDigit()
                        } label: {
                            Text(trip.times)
                            Text("\(DayLog.distance(trip.meters)) at \(MileageRate(customCents: trip.customCents ?? customCents).text)")
                        }
                    }
                }
            }
        }
    }
}

private struct TripView: View {
    let trip: DayLog.Trip
    let legs: [Waypoint]
    @Environment(\.modelContext) private var context
    @AppStorage(MileageRate.key) private var customCents: Double?

    var body: some View {
        let defaultCents = MileageRate(customCents: customCents).cents
        let tripCents = legs.last?.customCents
        RateForm(
            title: "Trip",
            toggle: "Use Default Rate",
            footer: "The default is the Rate per Mile set in Today or Export. For a trip that shouldn’t have a cost, enter 0.",
            defaultCents: defaultCents,
            customCents: Binding(get: { tripCents }, set: { cents in
                for leg in legs { leg.customCents = cents }
                try? context.save()
            })
        ) {
            Section {
                if let from = trip.from?.address, !from.isEmpty { LabeledContent("From", value: from) }
                if let to = trip.to?.address, !to.isEmpty { LabeledContent("To", value: to) }
                LabeledContent("Time", value: trip.times)
                LabeledContent("Distance", value: DayLog.distance(trip.meters))
                LabeledContent("Cost", value: MileageRate.text(
                    dollars: MileageRate(customCents: tripCents ?? customCents).cost(meters: trip.meters)))
            }
        }
    }
}
