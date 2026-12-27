import CoreLocation
import SwiftData

/// One saved GPS fix, plus the drive that led to it from the previous fix.
@Model
final class Waypoint {
    enum Leg: String, Codable {
        case start      // tracking was just started or resumed; nothing to measure
        case pending    // straight-line distance until a road route is fetched
        case road       // measured along Apple Maps' suggested route
        case straight   // no believable route; straight-line distance kept
    }

    var date: Date
    var latitude: Double
    var longitude: Double

    var fromDate: Date
    var fromLatitude: Double
    var fromLongitude: Double
    var legRaw: String
    var meters: Double
    /// Route shape as [lat, lon, lat, lon, ...]; empty unless `leg` is `.road`.
    var path: [Double]

    /// When the car got here, which can be a few minutes before the fix was saved.
    var arrival: Date
    /// When the car moved on, or nil if it hasn't yet.
    var departure: Date?
    /// Tracking was paused or turned off here.
    var isEnd = false
    var address: String?

    /// The user's own rate for the trip this drive is part of, in cents per mile.
    var customCents: Double?

    /// The user trimmed this waypoint off the route. It is kept so it can be restored.
    var isTrimmed = false
    /// The previous waypoint is trimmed, so the drive from there doesn't count either.
    var isLegTrimmed = false

    init(_ location: CLLocation, arrival: Date, from previous: Waypoint?) {
        date = location.timestamp
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        self.arrival = arrival
        fromDate = previous?.date ?? location.timestamp
        fromLatitude = previous?.latitude ?? location.coordinate.latitude
        fromLongitude = previous?.longitude ?? location.coordinate.longitude
        legRaw = (previous == nil ? Leg.start : .pending).rawValue
        meters = previous.map { location.distance(from: $0.location) } ?? 0
        path = []
        isLegTrimmed = previous?.isTrimmed ?? false
        // A trip keeps its rate until the next stop.
        if let previous, !previous.isStop(before: nil, now: location.timestamp) { customCents = previous.customCents }
    }

    var countsLeg: Bool { !isTrimmed && !isLegTrimmed }
    /// The miles to add up: `meters`, unless this leg is trimmed.
    var countedMeters: Double { countsLeg ? meters : 0 }
    var startsRoute: Bool { leg == .start || isLegTrimmed }

    func endsRoute(before next: Waypoint?) -> Bool {
        isEnd || next?.isTrimmed == true
    }

    var leg: Leg {
        get { Leg(rawValue: legRaw) ?? .straight }
        set { legRaw = newValue.rawValue }
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var fromCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: fromLatitude, longitude: fromLongitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    /// Where tracking started or ended, or where the car stayed for a few minutes.
    func isStop(before next: Waypoint?, now: Date = .now) -> Bool {
        if startsRoute || endsRoute(before: next) { return true }
        return (departure ?? next?.date ?? now).timeIntervalSince(arrival) >= 3 * 60
    }
}
