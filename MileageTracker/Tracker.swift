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
    private(set) var isOn = TrackingStatus.saved.isOn
    private(set) var startedAt = TrackingStatus.saved.startedAt
    private(set) var authorization: CLAuthorizationStatus
    private(set) var isPrecise: Bool

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private nonisolated(unsafe) let fixManager = CLLocationManager()
    @ObservationIgnored private var last: CLLocation?
    @ObservationIgnored private var fixStarted: Date?
    @ObservationIgnored private var widgetRefreshed = Date.distantPast

    private override init() {
        do {
            container = try ModelContainer(for: Stop.self)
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

        if isOn {
            var latest = FetchDescriptor<Stop>(sortBy: [SortDescriptor(\.date, order: .reverse)])
            latest.fetchLimit = 1
            let stop = try? container.mainContext.fetch(latest).first
            // Only continue the same drive: the last stop may predate this session.
            if let stop, stop.date >= startedAt { last = stop.location }
            startUpdates()
        }
    }

    func setOn(_ on: Bool) {
        guard on != isOn else { return }
        on ? start() : stop()
        updateWidget()
    }

    private func start() {
        startedAt = .now
        isOn = true
        last = nil
        if authorization == .notDetermined { manager.requestAlwaysAuthorization() }
        startUpdates()
    }

    private func stop() {
        // Capture where the last drive ended, even if the next fix wasn't due yet.
        if let location = manager.location { saveIfMoved(location) }

        isOn = false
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
        let stops = (try? container.mainContext.fetch(
            FetchDescriptor<Stop>(predicate: #Predicate { $0.date >= today }))) ?? []
        let old = TrackingStatus.saved
        let new = TrackingStatus(isOn: isOn, startedAt: startedAt,
                                 canStartInBackground: authorization == .authorizedAlways,
                                 milesDate: today, miles: stops.reduce(0) { $0 + $1.meters } / 1609.344)
        guard new != old else { return }
        TrackingStatus.saved = new

        // iOS limits widget refreshes per day, so new miles alone only refresh it
        // every 15 minutes while the app is in the background.
        let urgent = new.isOn != old.isOn || new.canStartInBackground != old.canStartInBackground
            || UIApplication.shared.applicationState == .active
        if urgent || Date.now.timeIntervalSince(widgetRefreshed) > 15 * 60 {
            widgetRefreshed = .now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Fixes

    private func requestFixIfDue(at location: CLLocation) {
        guard isOn, isUsable(location), hasMoved(to: location) else { return }
        if let last, location.timestamp.timeIntervalSince(last.timestamp) < Self.interval { return }
        // One request at a time, but don't wait forever for a lost answer.
        if let fixStarted, Date.now.timeIntervalSince(fixStarted) < 60 { return }
        fixStarted = .now
        fixManager.requestLocation()
    }

    private func finishFix(_ location: CLLocation?) {
        guard isOn, fixStarted != nil else { return }
        fixStarted = nil
        // Without an accurate fix, such as in a garage, the coarse location will do.
        if let location = location ?? manager.location { saveIfMoved(location) }
    }

    private func saveIfMoved(_ location: CLLocation) {
        guard isUsable(location), hasMoved(to: location) else { return }
        container.mainContext.insert(Stop(location, from: last))
        try? container.mainContext.save()
        last = location
        updateWidget()
    }

    private func isUsable(_ location: CLLocation) -> Bool {
        // Ignores invalid, cached and very rough readings.
        location.horizontalAccuracy >= 0
            && location.horizontalAccuracy <= 500
            && location.timestamp >= startedAt
            && location.timestamp.timeIntervalSinceNow > -60
    }

    private func hasMoved(to location: CLLocation) -> Bool {
        guard let last else { return true }
        return location.timestamp > last.timestamp
            && location.distance(from: last) > max(Self.minimumMove, location.horizontalAccuracy)
    }

    // MARK: CLLocationManagerDelegate (called on the main thread)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let isFix = manager === fixManager
        MainActor.assumeIsolated {
            isFix ? finishFix(location) : requestFixIfDue(at: location)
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
            if isOn { startUpdates() }
            updateWidget()
        }
    }
}
