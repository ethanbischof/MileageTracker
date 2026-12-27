import MapKit
import SwiftUI

/// A map of a day's drives, with its stops when there is room for them.
struct RouteMap: View {
    let legs: [Waypoint]
    let first: Waypoint?
    let last: Waypoint?
    var stops: [Waypoint] = []
    var isInteractive = false

    var body: some View {
        Map(interactionModes: isInteractive ? .all : []) {
            ForEach(legs) { waypoint in
                MapPolyline(coordinates: waypoint.line).stroke(.blue, lineWidth: 4)
            }
            ForEach(stops) { stop in
                if stop !== first, stop !== last {
                    Marker(stop.arrival.formatted(date: .omitted, time: .shortened),
                           systemImage: "mappin", coordinate: stop.coordinate).tint(.orange)
                }
            }
            if let first, let last {
                Marker("Start", systemImage: "flag.fill", coordinate: first.coordinate).tint(.green)
                Marker("End", systemImage: "flag.checkered", coordinate: last.coordinate).tint(.red)
            }
        }
    }
}

extension RouteMap {
    /// Takes all of a day's waypoints in order, and leaves out the trimmed ones.
    init(day waypoints: [Waypoint], isInteractive: Bool = false) {
        let kept = waypoints.filter { !$0.isTrimmed }
        self.init(legs: kept.filter { $0.countsLeg && $0.leg != .start }, first: kept.first, last: kept.last,
                  stops: waypoints.stops, isInteractive: isInteractive)
    }
}

/// A preview of the day's route that opens a full map.
struct RouteMapSection: View {
    let title: String
    let waypoints: [Waypoint]
    @State private var showsMap = false

    var body: some View {
        Section {
            Button {
                showsMap = true
            } label: {
                RouteMap(day: waypoints)
                    .frame(height: 220)
                    .allowsHitTesting(false)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .listRowInsets(EdgeInsets())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Route Map")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { showsMap = true }
        }
        .sheet(isPresented: $showsMap) {
            NavigationStack {
                RouteMap(day: waypoints, isInteractive: true)
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsMap = false }
                        }
                    }
            }
        }
    }
}

private extension Waypoint {
    var line: [CLLocationCoordinate2D] {
        guard !path.isEmpty else { return [fromCoordinate, coordinate] }
        return stride(from: 0, to: path.count - 1, by: 2).map {
            CLLocationCoordinate2D(latitude: path[$0], longitude: path[$0 + 1])
        }
    }
}
