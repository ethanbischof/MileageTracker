import CoreLocation
import Observation
import SwiftData
import UIKit
import WidgetKit

/// Saves one accurate GPS fix every few minutes while moving.
///
/// iOS suspends background apps, so a plain timer would not fire. Instead,
/// location updates stay on at a coarse, low-power setting, which keeps the app
/// alive, and accuracy is raised briefly each time a fix is due.
@MainActor
@Observable
final class Tracker: NSObject, CLLocationManagerDelegate {
    static let shared = Tracker()

    private static let interval: TimeInterval = 3 * 60
    private static let minimumMove: CLLocationDistance = 150
    private static let goodAccuracy: CLLocationAccuracy = 30
    private static let fixTimeout: TimeInterval = 30
    private static let idleAccuracy = kCLLocationAccuracyHundredMeters

    let container: ModelContainer
    private(set) var isOn = TrackingStatus.saved.isOn
    private(set) var startedAt = TrackingStatus.saved.startedAt
    private(set) var authorization: CLAuthorizationStatus
    private(set) var isPrecise: Bool

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var last: CLLocation?
    @ObservationIgnored private var fixStarted: Date?
    @ObservationIgnored private var bestFix: CLLocation?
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
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true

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
        let recent = [bestFix, manager.location].compactMap { $0 }
            .filter { isUsable($0) && $0.horizontalAccuracy <= 100 }
            .max { $0.timestamp < $1.timestamp }
        if let recent, hasMoved(to: recent) { save(recent) }

        isOn = false
        endFix()
        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
    }

    private func startUpdates() {
        endFix()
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

    private func handle(_ location: CLLocation) {
        guard isOn, isUsable(location) else { return }

        guard let fixStarted else {
            let due = last.map { location.timestamp.timeIntervalSince($0.timestamp) >= Self.interval } ?? true
            if due, hasMoved(to: location) {
                self.fixStarted = .now
                manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            }
            return
        }

        // Prefer the newer reading on a tie, since the car is probably moving.
        if location.horizontalAccuracy <= (bestFix?.horizontalAccuracy ?? .infinity) {
            bestFix = location
        }
        guard let bestFix else { return }
        let timedOut = Date.now.timeIntervalSince(fixStarted) > Self.fixTimeout
        if bestFix.horizontalAccuracy <= Self.goodAccuracy || timedOut {
            if hasMoved(to: bestFix) { save(bestFix) }
            endFix()
        }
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

    private func endFix() {
        fixStarted = nil
        bestFix = nil
        manager.desiredAccuracy = Self.idleAccuracy
    }

    private func save(_ location: CLLocation) {
        container.mainContext.insert(Stop(location, from: last))
        try? container.mainContext.save()
        last = location
        updateWidget()
    }

    // MARK: CLLocationManagerDelegate (called on the main thread)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            for location in locations { handle(location) }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // Temporary failures such as tunnels; Core Location keeps trying.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            authorization = self.manager.authorizationStatus
            isPrecise = self.manager.accuracyAuthorization == .fullAccuracy
            if isOn { startUpdates() }
            updateWidget()
        }
    }
}
