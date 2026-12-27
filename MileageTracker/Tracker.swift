import CoreLocation
import Observation
import SwiftData
import UIKit
import WidgetKit

/// Saves one accurate GPS fix every few minutes while moving.
///
/// iOS suspends background apps, so a plain timer would not fire. Instead,
/// one location manager stays on at a coarse, low-power setting, which keeps the
/// app alive, and a second one requests a single accurate fix when one is due.
/// (Changing the accuracy of a running manager can silently stop its updates.)
@MainActor
@Observable
final class Tracker: NSObject, CLLocationManagerDelegate {
    static let shared = Tracker()

    private static let interval: TimeInterval = 3 * 60
    private static let minimumMove: CLLocationDistance = 150

    let container: ModelContainer
    private(set) var state = TrackingStatus.saved.state
    private(set) var startedAt = TrackingStatus.saved.startedAt
    private(set) var authorization: CLAuthorizationStatus
    private(set) var isPrecise: Bool

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private nonisolated(unsafe) let fixManager = CLLocationManager()
    @ObservationIgnored private var resumedAt = TrackingStatus.saved.resumedAt
    /// The latest saved fix since tracking was started or resumed.
    @ObservationIgnored private var last: Waypoint?
    /// Where the car last came to rest, or its latest position if it's moving.
    @ObservationIgnored private var anchor: CLLocation?
    @ObservationIgnored private var hasRestFix = false
    @ObservationIgnored private var fixStarted: Date?
    @ObservationIgnored private var widgetRefreshed = Date.distantPast

    private override init() {
        do {
            container = try ModelContainer(for: Waypoint.self)
        } catch {
            fatalError("Could not open the mileage database: \(error)")
        }
        authorization = manager.authorizationStatus
        isPrecise = manager.accuracyAuthorization == .fullAccuracy
        super.init()

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true

        fixManager.delegate = self
        fixManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        fixManager.allowsBackgroundLocationUpdates = true

        if state == .on {
            var latest = FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date, order: .reverse)])
            latest.fetchLimit = 1
            // Only continue the same drive: the latest fix may be from before it.
            last = (try? container.mainContext.fetch(latest))?.first { $0.date >= resumedAt }
            startUpdates()
        }
    }

    /// Location is off for this app or the whole iPhone, so only Settings can turn it on.
    var isDenied: Bool { authorization == .denied || authorization == .restricted }

    func set(_ newState: TrackingState) {
        guard newState != state, !(state == .off && newState == .paused) else { return }
        if newState == .on, isDenied { return }
        if state == .on { finishDrive() }
        if state == .off { startedAt = .now }
        state = newState
        if state == .on {
            resumedAt = .now
            if authorization == .notDetermined { manager.requestAlwaysAuthorization() }
            startUpdates()
        }
        updateWidget()
    }

    private func finishDrive() {
        // Capture where the drive ended, even if the next fix wasn't due yet.
        if let location = manager.location { saveIfMoved(location) }
        last?.isEnd = true
        try? container.mainContext.save()
        last = nil
        anchor = nil

        fixStarted = nil
        fixManager.stopUpdatingLocation()
        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
    }

    private func startUpdates() {
        fixStarted = nil
        manager.startUpdatingLocation()
        // Lets iOS relaunch the app if it was closed to free up memory.
        manager.startMonitoringSignificantLocationChanges()
    }

    // MARK: Widget

    /// Saves the current status for the widget and refreshes it if needed.
    func updateWidget() {
        let today = Calendar.current.startOfDay(for: .now)
        let waypoints = (try? container.mainContext.fetch(
            FetchDescriptor<Waypoint>(predicate: #Predicate { $0.date >= today }))) ?? []
        let old = TrackingStatus.saved
        let new = TrackingStatus(state: state, startedAt: startedAt, resumedAt: resumedAt,
                                 canStartInBackground: authorization == .authorizedAlways,
                                 milesDate: today, miles: waypoints.reduce(0) { $0 + $1.countedMeters } / 1609.344)
        guard new != old else { return }
        TrackingStatus.saved = new

        // iOS limits widget refreshes per day, so new miles alone only refresh it
        // every 15 minutes while the app is in the background.
        let urgent = new.state != old.state || new.canStartInBackground != old.canStartInBackground
            || UIApplication.shared.applicationState == .active
        if urgent || Date.now.timeIntervalSince(widgetRefreshed) > 15 * 60 {
            widgetRefreshed = .now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Fixes

    private func handle(_ location: CLLocation) {
        guard state == .on, isUsable(location) else { return }
        if !isNear(location, anchor, within: Self.minimumMove) {
            anchor = location
            hasRestFix = false
        }

        // Get an accurate fix once the car has come to rest, to pin down the stop.
        if let anchor, !hasRestFix, location.timestamp.timeIntervalSince(anchor.timestamp) >= 90 {
            hasRestFix = true
            requestFix()
            return
        }

        if let last {
            // Once parked, ask for a clearer move so GPS jitter doesn't end the stop.
            let elapsed = location.timestamp.timeIntervalSince(last.date)
            let isResting = last.departure == nil && elapsed > Self.interval
            if isNear(location, last.location, within: isResting ? 250 : Self.minimumMove) { return }
            if last.departure == nil { last.departure = location.timestamp }
            if elapsed < Self.interval { return }
        }
        requestFix()
    }

    private func requestFix() {
        // One request at a time, but don't wait forever for a lost answer.
        if let fixStarted, Date.now.timeIntervalSince(fixStarted) < 60 { return }
        fixStarted = .now
        fixManager.requestLocation()
    }

    private func finishFix(_ location: CLLocation?) {
        guard state == .on, fixStarted != nil else { return }
        fixStarted = nil
        // Without an accurate fix, such as in a garage, the coarse location will do.
        if let location = location ?? manager.location { saveIfMoved(location) }
    }

    private func saveIfMoved(_ location: CLLocation) {
        guard isUsable(location) else { return }
        let arrival = isNear(location, anchor, within: Self.minimumMove) ? anchor!.timestamp : location.timestamp
        if let last {
            if location.timestamp <= last.date || isNear(location, last.location, within: 50) { return }
            if last.departure == nil { last.departure = max(arrival, last.date) }
        }
        let waypoint = Waypoint(location, arrival: arrival, from: last)
        container.mainContext.insert(waypoint)
        try? container.mainContext.save()
        last = waypoint
        updateWidget()
    }

    private func isUsable(_ location: CLLocation) -> Bool {
        // Ignores invalid, cached and very rough readings.
        location.horizontalAccuracy >= 0
            && location.horizontalAccuracy <= 500
            && location.timestamp >= resumedAt
            && location.timestamp.timeIntervalSinceNow > -60
    }

    private func isNear(_ location: CLLocation, _ other: CLLocation?, within radius: CLLocationDistance) -> Bool {
        guard let other else { return false }
        return location.distance(from: other) <= max(radius, location.horizontalAccuracy)
    }

    // MARK: CLLocationManagerDelegate (called on the main thread)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let isFix = manager === fixManager
        MainActor.assumeIsolated {
            isFix ? finishFix(location) : handle(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // The continuous manager keeps trying by itself after temporary failures.
        let isFix = manager === fixManager
        MainActor.assumeIsolated {
            if isFix { finishFix(nil) }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager !== fixManager else { return }
        MainActor.assumeIsolated {
            authorization = self.manager.authorizationStatus
            isPrecise = self.manager.accuracyAuthorization == .fullAccuracy
            if state == .on {
                // Don't claim to be tracking without access, such as after Don't Allow.
                if isDenied || authorization == .notDetermined { set(.off) } else { startUpdates() }
            }
            updateWidget()
        }
    }
}
