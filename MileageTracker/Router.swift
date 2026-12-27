import Contacts
import MapKit
import SwiftData

/// Looks up driving routes and addresses with Apple Maps. Runs only while the
/// app is open, so tracking itself needs no network.
@MainActor
enum Router {
    private static let topSpeed = 45.0 // m/s, about 100 mph

    static func fillRoutes(in context: ModelContext) async {
        let pending = Waypoint.Leg.pending.rawValue
        let query = FetchDescriptor<Waypoint>(predicate: #Predicate { $0.legRaw == pending },
                                          sortBy: [SortDescriptor(\.date, order: .reverse)])
        for waypoint in (try? context.fetch(query)) ?? [] {
            if Task.isCancelled { return }

            let request = MKDirections.Request()
            request.source = MKMapItem(location: CLLocation(latitude: waypoint.fromLatitude, longitude: waypoint.fromLongitude), address: nil)
            request.destination = MKMapItem(location: waypoint.location, address: nil)
            request.transportType = .automobile

            do {
                let route = try await MKDirections(request: request).calculate().routes.first
                let seconds = waypoint.date.timeIntervalSince(waypoint.fromDate)
                // A fix that lands on the wrong side of a highway can produce a long
                // detour that nobody could have driven in the time available.
                if let route, route.distance <= seconds * topSpeed {
                    waypoint.meters = max(route.distance, waypoint.meters)
                    waypoint.path = route.polyline.latLons
                    waypoint.leg = .road
                } else {
                    waypoint.leg = .straight
                }
            } catch let error as MKError where error.code == .directionsNotFound {
                waypoint.leg = .straight
            } catch {
                return // offline or rate-limited: stays pending, retried later
            }
            try? context.save()
        }
    }

    static func fillAddresses(for stops: [Waypoint]) async {
        for stop in stops where stop.address == nil {
            if Task.isCancelled { return }
            do {
                let placemark = try await CLGeocoder().reverseGeocodeLocation(stop.location).first
                stop.address = placemark?.shortAddress ?? stop.coordinateText
            } catch let error as CLError where error.code == .geocodeFoundNoResult {
                stop.address = stop.coordinateText
            } catch {
                return // offline or rate-limited: retried later
            }
        }
    }
}

private extension CLPlacemark {
    var shortAddress: String? {
        let parts = [postalAddress?.street ?? name, locality, administrativeArea]
            .compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

private extension Waypoint {
    var coordinateText: String { String(format: "%.5f, %.5f", latitude, longitude) }
}

private extension MKPolyline {
    var latLons: [Double] {
        var coordinates = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: pointCount)
        getCoordinates(&coordinates, range: NSRange(location: 0, length: pointCount))
        return coordinates.flatMap { [$0.latitude, $0.longitude] }
    }
}
