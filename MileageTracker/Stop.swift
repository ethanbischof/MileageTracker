import CoreLocation
import SwiftData

/// One saved GPS fix, plus the drive that led to it from the previous fix.
@Model
final class Stop {
    enum Leg: String, Codable {
        case start      // tracking was just switched on; nothing to measure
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

    init(_ location: CLLocation, from previous: CLLocation?) {
        date = location.timestamp
        latitude = location.coordinate.latitude
        longitude = location.coordinate.longitude
        let from = previous ?? location
        fromDate = from.timestamp
        fromLatitude = from.coordinate.latitude
        fromLongitude = from.coordinate.longitude
        legRaw = (previous == nil ? Leg.start : .pending).rawValue
        meters = previous.map { location.distance(from: $0) } ?? 0
        path = []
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
        CLLocation(coordinate: coordinate, altitude: 0, horizontalAccuracy: 0,
                   verticalAccuracy: -1, timestamp: date)
    }
}
