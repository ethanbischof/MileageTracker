import MapKit
import SwiftData

/// Looks up driving routes and addresses with Apple Maps. Tracking itself needs
/// no network: whatever can't be looked up is retried later.
@MainActor
enum Router {
    private static let topSpeed = 45.0 // m/s, about 100 mph

    /// The road route between two fixes, or nil if there is no believable one.
    static func route(from origin: CLLocation, to destination: CLLocation, seconds: TimeInterval) async throws -> MKRoute? {
        let request = MKDirections.Request()
        request.source = MKMapItem(location: origin, address: nil)
        request.destination = MKMapItem(location: destination, address: nil)
        request.transportType = .automobile
        let route = try await MKDirections(request: request).calculate().routes.first
        // A fix that lands on the wrong side of a highway can produce a long
        // detour that nobody could have driven in the time available.
        return route.flatMap { $0.distance <= seconds * topSpeed ? $0 : nil }
    }

    static func fillRoutes(in context: ModelContext) async {
        let pending = Waypoint.Leg.pending.rawValue
        let query = FetchDescriptor<Waypoint>(predicate: #Predicate { $0.legRaw == pending },
                                          sortBy: [SortDescriptor(\.date, order: .reverse)])
        for waypoint in (try? context.fetch(query)) ?? [] where waypoint.countsLeg {
            if Task.isCancelled { return }

            let origin = CLLocation(latitude: waypoint.fromLatitude, longitude: waypoint.fromLongitude)
            do {
                if let route = try await route(from: origin, to: waypoint.location,
                                               seconds: waypoint.date.timeIntervalSince(waypoint.fromDate)) {
                    waypoint.meters = max(route.distance, waypoint.meters)
                    waypoint.path = route.polyline.latLons
                    waypoint.leg = .road
                } else {
                    waypoint.leg = .straight
                }
            } catch let error as MKError where error.code == .directionsNotFound {
                waypoint.leg = .straight
            } catch {
                log("route", error)
                return // offline or rate-limited: stays pending, retried later
            }
            try? context.save()
        }
    }

    private static func log(_ lookup: String, _ error: Error) {
        guard !Task.isCancelled else { return }
        DiagnosticLog.add("\(lookup) lookup failed: \((error as NSError).domain) \((error as NSError).code)")
    }

    static func fillAddresses(for stops: [Waypoint]) async {
        for stop in stops where stop.address == nil {
            if Task.isCancelled { return }
            do {
                let place = try await MKReverseGeocodingRequest(location: stop.location)?.mapItems.first
                stop.address = place?.streetCityState ?? stop.coordinateText
            } catch let error as MKError where error.code == .placemarkNotFound {
                stop.address = stop.coordinateText
            } catch {
                log("address", error)
                return // offline or rate-limited: retried later
            }
        }
    }
}

private extension MKMapItem {
    /// "street, city, state", or nil if there is no city, such as at sea.
    /// MapKit only offers "street, city" and "city, state", so join the two.
    var streetCityState: String? {
        guard let cityState = addressRepresentations?.cityWithContext(.short), !cityState.isEmpty else { return nil }
        var parts = (address?.shortAddress ?? "").components(separatedBy: ", ")
        let city = parts.removeLast().trimmingCharacters(in: .whitespaces)
        guard let cityRange = cityState.range(of: city, options: .backwards) else { return cityState }
        let state = cityState[cityRange.upperBound...].trimmingCharacters(in: [",", " "])

        // Without a street, MapKit can put the city or a bare ZIP code there.
        var street = parts.joined(separator: ", ")
        if street == city || !", \(address?.fullAddress ?? "")".contains(", \(street), ") { street = "" }
        return [street, city, state].filter { !$0.isEmpty }.joined(separator: ", ")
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
