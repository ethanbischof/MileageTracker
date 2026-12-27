import Foundation

/// What the app and the widget both need to know, kept in their shared App Group.
struct TrackingStatus: Codable, Equatable {
    var isOn = false
    var startedAt = Date.distantPast
    /// Whether tracking can start without opening the app.
    var canStartInBackground = false
    var milesDate = Date.distantPast
    var miles = 0.0

    func miles(on date: Date) -> Double {
        Calendar.current.isDate(milesDate, inSameDayAs: date) ? miles : 0
    }

    private static let defaults = UserDefaults(suiteName: "group.com.ethanbischof.MileageTracker")!

    static var saved: TrackingStatus {
        get {
            defaults.data(forKey: "status")
                .flatMap { try? JSONDecoder().decode(TrackingStatus.self, from: $0) } ?? TrackingStatus()
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "status") }
    }
}
