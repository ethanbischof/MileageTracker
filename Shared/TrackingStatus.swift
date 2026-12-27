import AppIntents
import Foundation

enum TrackingState: String, Codable, AppEnum {
    case off, on, paused

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tracking State"
    static let caseDisplayRepresentations: [TrackingState: DisplayRepresentation] = [
        .off: "Off", .on: "On", .paused: "Paused",
    ]
}

/// What the app and the widget both need to know, kept in their shared App Group.
struct TrackingStatus: Codable, Equatable {
    var state = TrackingState.off
    var startedAt = Date.distantPast
    /// Later than `startedAt` if tracking was paused in between.
    var resumedAt = Date.distantPast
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
