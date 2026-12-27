import MapKit
import SwiftData

/// Replaces straight-line legs with Apple Maps driving routes. Runs only while
/// the app is open, so tracking itself needs no network.
@MainActor
enum Router {
    private static let topSpeed = 45.0 // m/s, about 100 mph

    static func fillRoutes(in context: ModelContext) async {
        let pending = Stop.Leg.pending.rawValue
        let query = FetchDescriptor<Stop>(predicate: #Predicate { $0.legRaw == pending },
                                          sortBy: [SortDescriptor(\.date, order: .reverse)])
        for stop in (try? context.fetch(query)) ?? [] {
            if Task.isCancelled { return }

            let request = MKDirections.Request()
            request.source = MKMapItem(placemark: MKPlacemark(coordinate: stop.fromCoordinate))
            request.destination = MKMapItem(placemark: MKPlacemark(coordinate: stop.coordinate))
            request.transportType = .automobile

            do {
                let route = try await MKDirections(request: request).calculate().routes.first
                let seconds = stop.date.timeIntervalSince(stop.fromDate)
                // A fix that lands on the wrong side of a highway can produce a long
                // detour that nobody could have driven in the time available.
                if let route, route.distance <= seconds * topSpeed {
                    stop.meters = max(route.distance, stop.meters)
                    stop.path = route.polyline.latLons
                    stop.leg = .road
                } else {
                    stop.leg = .straight
                }
            } catch let error as MKError where error.code == .directionsNotFound {
                stop.leg = .straight
            } catch {
                return // offline or rate-limited: stays pending, retried later
            }
            try? context.save()
        }
    }
}

private extension MKPolyline {
    var latLons: [Double] {
        var coordinates = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: pointCount)
        getCoordinates(&coordinates, range: NSRange(location: 0, length: pointCount))
        return coordinates.flatMap { [$0.latitude, $0.longitude] }
    }
}
